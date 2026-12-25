// GithubSource candidate building: provider-or-harvest → dedupe → cap 2.

import Foundation

extension GithubSource {
    // MARK: Candidate building

    /// Candidate list for one check: provider-or-harvest → dedupe → cap 2.
    /// Order is preserved end to end so request logs stay deterministic.
    static func candidates(for app: InstalledApp, provider: (@Sendable (InstalledApp) async -> [RepoRef]?)?) async -> [RepoRef] {
        let provided: [RepoRef]
        if let provider, let result = await provider(app) {
            provided = result
        } else {
            provided = defaultHarvest(for: app)
        }
        var seen = Set<RepoRef>()
        var unique: [RepoRef] = []
        for ref in provided where seen.insert(ref).inserted {
            unique.append(ref)
            if unique.count == 2 { break } // max 2 candidates per check (brief)
        }
        return unique
    }

    /// Default harvest: the app's own Sparkle feed first, then bounded
    /// bundle evidence (Info.plist + executable strings) for apps that link
    /// their GitHub repository without a Sparkle feed (Tern, magpie).
    static func defaultHarvest(for app: InstalledApp) -> [RepoRef] {
        var refs = repoRefs(fromSparkleFeed: app.sparkleFeedURL)
        refs.append(contentsOf: repoRefs(
            fromBundlePath: app.path,
            appName: app.name,
            bundleIdentifier: app.bundleIdentifier))
        return refs
    }

    /// Bounded read-only scan of the app bundle for GitHub repository URLs.
    /// Scans Info.plist + the main executable up to 512 MB using a byte-level
    /// search (large Go/Rust binaries embed release URLs far past 64 MB).
    /// Scores candidates by vendor/app-name affinity and caps the result at 2.
    static func repoRefs(fromBundlePath path: String, appName: String, bundleIdentifier: String) -> [RepoRef] {
        let bundleURL = URL(fileURLWithPath: path, isDirectory: true)
        var datas: [(data: Data, truncated: Bool)] = []
        let plistURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        if let data = try? Data(contentsOf: plistURL) {
            datas.append((data, false))
        }
        let executableName = (InfoProbe.infoDictionary(appBundleURL: bundleURL)["CFBundleExecutable"] as? String)
            ?? bundleURL.deletingPathExtension().lastPathComponent
        let executableURL = bundleURL
            .appendingPathComponent("Contents/MacOS")
            .appendingPathComponent(executableName)
        let resolvedBundle = bundleURL.resolvingSymlinksInPath().path
        let resolvedExecutable = executableURL.resolvingSymlinksInPath().path
        if resolvedExecutable.hasPrefix(resolvedBundle + "/"),
           let data = try? Data(contentsOf: executableURL, options: .mappedIfSafe) {
            let cap = 512 * 1024 * 1024
            let truncated = data.count > cap
            datas.append((truncated ? Data(data.prefix(cap)) : data, truncated))
        }
        let vendorTokens = CaskMatching.tokens(from: bundleIdentifier)
        let appTokens = CaskMatching.tokens(from: appName)
        var scored: [(ref: RepoRef, score: Int)] = []
        var seen = Set<RepoRef>()
        for (data, truncated) in datas {
            for ref in githubRefs(in: data, truncated: truncated) where seen.insert(ref).inserted {
                let ownerTokens = CaskMatching.tokens(from: ref.owner)
                let repoTokens = CaskMatching.tokens(from: ref.repo)
                var score = 0
                if CaskMatching.tokenMatch(ownerTokens, vendorTokens) { score += 3 }
                if CaskMatching.tokenMatch(ownerTokens, appTokens) || CaskMatching.tokenMatch(repoTokens, appTokens) {
                    score += 2
                }
                if repoTokens.contains(where: { appTokens.contains($0) }) { score += 2 }
                if ref.repo.lowercased().hasSuffix("-releases") { score += 2 }
                scored.append((ref, score))
            }
        }
        return scored
            .filter { $0.score > 0 }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                let lhsReleases = lhs.ref.repo.lowercased().hasSuffix("-releases")
                let rhsReleases = rhs.ref.repo.lowercased().hasSuffix("-releases")
                if lhsReleases != rhsReleases { return lhsReleases }
                return lhs.ref.repo.count < rhs.ref.repo.count
            }
            .prefix(2)
            .map(\.ref)
    }

    /// Extracts `github.com/<owner>/<repo>` references from raw bytes. A
    /// byte-level search avoids decoding multi-hundred-MB binaries to String.
    static func githubRefs(in data: Data, truncated: Bool = false) -> [RepoRef] {
        let needle = Data("github.com/".utf8)
        var refs: [RepoRef] = []
        var searchStart = data.startIndex
        while searchStart < data.endIndex,
              let range = data.range(of: needle, options: [], in: searchStart..<data.endIndex) {
            let previous = range.lowerBound > data.startIndex ? data[data.index(before: range.lowerBound)] : 0
            let previousIsSlugByte = (previous >= 48 && previous <= 57)
                || (previous >= 65 && previous <= 90)
                || (previous >= 97 && previous <= 122)
                || previous == 45 || previous == 46 || previous == 95
            if !previousIsSlugByte {
                let tailEnd = data.index(range.lowerBound, offsetBy: 256, limitedBy: data.endIndex) ?? data.endIndex
                let tail = String(decoding: data[range.lowerBound..<tailEnd], as: UTF8.self)
                if let match = githubURLRegex.firstMatch(
                    in: tail, range: NSRange(tail.startIndex..., in: tail)),
                   match.numberOfRanges >= 3,
                   let ownerRange = Range(match.range(at: 1), in: tail),
                   let repoRange = Range(match.range(at: 2), in: tail) {
                    let owner = String(tail[ownerRange])
                    var repo = String(tail[repoRange])
                    let repoReachesTruncatedEnd = truncated && tailEnd == data.endIndex
                        && repoRange.upperBound == tail.endIndex
                    if !repoReachesTruncatedEnd {
                        if repo.lowercased().hasSuffix(".git") { repo.removeLast(4) }
                        if let ref = RepoRef.validated(owner: owner, repo: repo) {
                            refs.append(ref)
                        }
                    }
                }
            }
            searchStart = range.upperBound
        }
        return refs
    }

    private static let githubURLRegex: NSRegularExpression = {
        // swiftlint:disable:next force_try
        try! NSRegularExpression(
            pattern: "^github\\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)",
            options: [.caseInsensitive])
    }()

    /// Default provider harvest: derive candidates from the app's own
    /// Sparkle feed ONLY (zero extra network). Bounded to https feeds whose
    /// host is exactly "github.com", "githubusercontent.com" or
    /// "raw.githubusercontent.com"; other githubusercontent subdomains and
    /// every other host stay unmatched (v1 honesty: narrower beats wilder).
    /// One feed string carries at most one repo today; the per-check cap of
    /// 2 candidates still bounds the loop independently.
    static func repoRefs(fromSparkleFeed raw: String?) -> [RepoRef] {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let url = URL(string: raw),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              host == "github.com" || host == "githubusercontent.com" || host == "raw.githubusercontent.com"
        else { return [] }

        let components = url.pathComponents // ["/", owner, repo, …]
        guard components.count >= 3 else { return [] }
        var repo = components[2]
        if repo.lowercased().hasSuffix(".git") { repo.removeLast(4) } // strip ".git"
        guard let ref = RepoRef.validated(owner: components[1], repo: repo) else { return [] }
        return [ref]
    }
}
