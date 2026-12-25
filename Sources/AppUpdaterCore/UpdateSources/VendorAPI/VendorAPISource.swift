import Foundation

/// Channel policy for a vendor's public release feed.
public enum VendorReleaseChannel: String, Sendable, Hashable {
    case stable
    case nightly
    case auto
}

/// One built-in vendor API target: a public GitHub Releases repository mapped
/// to an app identity. Serverless by design — no crowd data, no proprietary
/// Updatest Network data, no scraping.
public struct VendorAPITarget: Sendable, Hashable {
    public let bundleIdentifiers: [String]
    public let namePrefixes: [String]
    public let owner: String
    public let repo: String
    public let channel: VendorReleaseChannel
    public let assetExtensions: [String]

    public init(
        bundleIdentifiers: [String],
        namePrefixes: [String],
        owner: String,
        repo: String,
        channel: VendorReleaseChannel,
        assetExtensions: [String] = ["dmg", "zip"]
    ) {
        self.bundleIdentifiers = bundleIdentifiers
        self.namePrefixes = namePrefixes
        self.owner = owner
        self.repo = repo
        self.channel = channel
        self.assetExtensions = assetExtensions
    }

    public func matches(_ app: InstalledApp) -> Bool {
        if bundleIdentifiers.contains(where: { $0.caseInsensitiveCompare(app.bundleIdentifier) == .orderedSame }) {
            return true
        }
        let name = app.name.lowercased()
        return namePrefixes.contains { name.hasPrefix($0.lowercased()) }
    }
}

public enum VendorAPITargets {
    /// Built-in public-release adapters for vendor-API parity apps whose
    /// vendor publishes the APP itself as public GitHub Releases (Ghostty,
    /// T3 Code). ego lite is deliberately absent: its GitHub releases are the
    /// separately-versioned ego-browser Skill package, not the macOS app, and
    /// its Keystone endpoint is a custom JSON API with no public schema — the
    /// cask source remains its honest source.
    public static let builtIn: [VendorAPITarget] = [
        VendorAPITarget(
            bundleIdentifiers: ["com.mitchellh.ghostty"],
            namePrefixes: ["Ghostty"],
            owner: "ghostty-org",
            repo: "ghostty",
            channel: .stable),
        VendorAPITarget(
            bundleIdentifiers: ["com.t3code.app", "com.t3code.nightly", "com.pingdotgg.t3code"],
            namePrefixes: ["T3 Code"],
            owner: "pingdotgg",
            repo: "t3code",
            channel: .auto),
    ]
}

/// Vendor API adapter source (T19). Queries the public GitHub Releases list
/// for known vendor repositories, selects the channel-appropriate newest
/// release, and returns an honest claim. It never copies Updatest Network
/// crowd data and never scrapes vendor websites.
public struct VendorAPISource: UpdateSource {
    public static var kind: SourceKind { .vendor }

    private static let userAgent = "AppUpdater/0.1 (macOS)"
    private static let accept = "application/vnd.github+json"

    public let session: URLSession
    public let targets: [VendorAPITarget]

    public init(
        session: URLSession = .shared,
        targets: [VendorAPITarget] = VendorAPITargets.builtIn
    ) {
        self.session = session
        self.targets = targets
    }

    public func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        guard let target = targets.first(where: { $0.matches(app) }) else { return nil }
        let urlString = "https://api.github.com/repos/\(target.owner)/\(target.repo)/releases?per_page=30"
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Self.accept, forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request, delegate: HTTPSOnlyRedirectDelegate())
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse, userInfo: [
                NSLocalizedDescriptionKey: "Vendor API HTTP \(http.statusCode) for \(target.owner)/\(target.repo)",
            ])
        }
        let releases = try JSONDecoder().decode([VendorRelease].self, from: data)
        let installedNightly = app.shortVersion?.lowercased().contains("nightly") ?? false
        let wantedNightly: Bool
        switch target.channel {
        case .stable: wantedNightly = false
        case .nightly: wantedNightly = true
        case .auto: wantedNightly = installedNightly
        }

        let admissible = releases.filter { release in
            guard !release.draft,
                  let version = Self.version(from: release.tagName),
                  AppVersion(version).isParseable else { return false }
            let isNightly = release.prerelease || version.lowercased().contains("nightly")
            return wantedNightly ? isNightly : !isNightly
        }
        guard let best = admissible.max(by: { lhs, rhs in
            let left = AppVersion(Self.version(from: lhs.tagName) ?? lhs.tagName)
            let right = AppVersion(Self.version(from: rhs.tagName) ?? rhs.tagName)
            return left.compare(to: right) == .less
        }), let version = Self.version(from: best.tagName) else {
            return nil
        }

        let asset = Self.pickAsset(from: best.assets, extensions: target.assetExtensions)
        let build = Self.buildNumber(from: best.body)
        let detail = "Vendor API (public GitHub Releases): \(target.owner)/\(target.repo)"
            + " — channel \(wantedNightly ? "nightly" : "stable")"
            + (asset == nil ? "; no macOS asset in release" : "")
        return UpdateInfo(
            source: .vendor,
            newestShortVersion: version,
            newestBundleVersion: build,
            newestBuild: build,
            downloadURL: asset?.url,
            sha256Hex: nil,
            minimumSystemVersion: nil,
            releaseDate: Self.parseDate(best.publishedAt),
            releaseNotes: best.body,
            confidence: .medium,
            sourceDetail: detail)
    }

    static func version(from tag: String) -> String? {
        var value = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("v") || value.hasPrefix("V") { value.removeFirst() }
        return value.isEmpty ? nil : value
    }

    static func buildNumber(from body: String?) -> String? {
        guard let body else { return nil }
        let pattern = #"(?i)\bbuild[:\s]+(\d{3,})"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)),
              let range = Range(match.range(at: 1), in: body) else { return nil }
        return String(body[range])
    }

    static func parseDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: raw) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: raw)
    }

    private static func pickAsset(from assets: [VendorAsset], extensions: [String]) -> (name: String, url: URL)? {
        let eligible = assets.compactMap { asset -> (name: String, url: URL, ext: String)? in
            guard let url = URL(string: asset.browserDownloadUrl),
                  url.scheme?.lowercased() == "https" else { return nil }
            let ext = url.pathExtension.lowercased()
            guard extensions.contains(ext) else { return nil }
            return (asset.name, url, ext)
        }
        for ext in extensions {
            let tier = eligible.filter { $0.ext == ext }
            guard !tier.isEmpty else { continue }
            let preferred = tier.first {
                let lower = $0.name.lowercased()
                return lower.contains("arm64") || lower.contains("aarch64")
            }
            let chosen = preferred ?? tier[0]
            return (chosen.name, chosen.url)
        }
        return nil
    }
}

private struct VendorRelease: Decodable {
    let tagName: String
    let body: String?
    let draft: Bool
    let prerelease: Bool
    let publishedAt: String?
    let assets: [VendorAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case body, draft, prerelease
        case publishedAt = "published_at"
        case assets
    }
}

private struct VendorAsset: Decodable {
    let name: String
    let browserDownloadUrl: String

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadUrl = "browser_download_url"
    }
}
