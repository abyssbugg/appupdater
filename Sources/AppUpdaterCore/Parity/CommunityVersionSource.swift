import Foundation

/// One anonymous version report in a community feed.
public struct CommunityVersionReport: Codable, Hashable, Sendable {
    public var bundleIdentifier: String
    public var latestVersion: String
    public var build: String?
    public var releaseNotes: String?
    public var releaseNotesURL: URL?
    public var downloadURL: URL?
    public var publishedDate: Date?
    public var minimumSystemVersion: String?
    public var maximumSystemVersion: String?
    public var requiresAppleSilicon: Bool?
    public var isPrerelease: Bool?
    public var confidence: UpdateConfidence?
    public var deviceCount: Int?
    public var percentage: Double?

    public init(
        bundleIdentifier: String,
        latestVersion: String,
        build: String? = nil,
        releaseNotes: String? = nil,
        releaseNotesURL: URL? = nil,
        downloadURL: URL? = nil,
        publishedDate: Date? = nil,
        minimumSystemVersion: String? = nil,
        maximumSystemVersion: String? = nil,
        requiresAppleSilicon: Bool? = nil,
        isPrerelease: Bool? = nil,
        confidence: UpdateConfidence? = nil,
        deviceCount: Int? = nil,
        percentage: Double? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.latestVersion = latestVersion
        self.build = build
        self.releaseNotes = releaseNotes
        self.releaseNotesURL = releaseNotesURL
        self.downloadURL = downloadURL
        self.publishedDate = publishedDate
        self.minimumSystemVersion = minimumSystemVersion
        self.maximumSystemVersion = maximumSystemVersion
        self.requiresAppleSilicon = requiresAppleSilicon
        self.isPrerelease = isPrerelease
        self.confidence = confidence
        self.deviceCount = deviceCount
        self.percentage = percentage
    }
}

/// Public JSON feed shape for serverless community version reports.
public struct CommunityVersionFeed: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var generatedAt: Date?
    public var apps: [CommunityVersionReport]

    public init(schemaVersion: Int = 1, generatedAt: Date? = nil, apps: [CommunityVersionReport] = []) {
        self.schemaVersion = schemaVersion
        self.generatedAt = generatedAt
        self.apps = apps
    }
}

public enum CommunityVersionError: LocalizedError, Sendable {
    case insecureURL
    case invalidResponse
    case httpStatus(Int)
    case unsupportedSchema(Int)

    public var errorDescription: String? {
        switch self {
        case .insecureURL: return "community feed URL must use HTTPS"
        case .invalidResponse: return "community feed returned an invalid response"
        case .httpStatus(let code): return "community feed returned HTTP " + String(code)
        case .unsupportedSchema(let version): return "community feed schemaVersion " + String(version) + " is not supported"
        }
    }
}

/// Optional serverless community version source. It reads a user-configured
/// public JSON feed (no proprietary Updatest Network data, no owner server).
public struct CommunityVersionSource: UpdateSource {
    public static var kind: SourceKind { .community }

    public let feedURL: URL
    public let session: URLSession
    public let cache: CommunityVersionCache?

    public init(feedURL: URL, session: URLSession = .shared, cache: CommunityVersionCache? = nil) {
        self.feedURL = feedURL
        self.session = session
        self.cache = cache
    }

    public func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        guard feedURL.scheme?.lowercased() == "https" else { throw CommunityVersionError.insecureURL }
        var request = URLRequest(url: feedURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("AppUpdater/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            if let cached = cache?.load() {
                return Self.claim(for: app, in: cached)
            }
            throw error
        }
        guard let http = response as? HTTPURLResponse else { throw CommunityVersionError.invalidResponse }
        guard http.url?.scheme?.lowercased() == "https" else { throw CommunityVersionError.insecureURL }
        guard http.statusCode == 200 else { throw CommunityVersionError.httpStatus(http.statusCode) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let feed = try decoder.decode(CommunityVersionFeed.self, from: data)
        guard feed.schemaVersion == 1 else { throw CommunityVersionError.unsupportedSchema(feed.schemaVersion) }
        cache?.save(feed)
        return Self.claim(for: app, in: feed)
    }

    public static func claim(for app: InstalledApp, in feed: CommunityVersionFeed) -> UpdateInfo? {
        guard let report = feed.apps.first(where: {
            $0.bundleIdentifier.caseInsensitiveCompare(app.bundleIdentifier) == .orderedSame
        }) else { return nil }
        guard VersionOracle().isUpdateAvailable(
            installed: app.shortVersion,
            available: report.latestVersion) else { return nil }
        let confidence = report.confidence ?? .medium
        var detail = "Community version report"
        if let devices = report.deviceCount {
            detail += ": " + String(devices) + " participating Macs"
        }
        if let percentage = report.percentage {
            detail += " (" + String(format: "%.0f", percentage) + "%)"
        }
        return UpdateInfo(
            source: .community,
            newestShortVersion: report.latestVersion,
            newestBundleVersion: report.build,
            newestBuild: report.build,
            downloadURL: report.downloadURL,
            minimumSystemVersion: report.minimumSystemVersion,
            releaseDate: report.publishedDate,
            releaseNotes: report.releaseNotes,
            releaseNotesURL: report.releaseNotesURL,
            isPrerelease: report.isPrerelease,
            requiresAppleSilicon: report.requiresAppleSilicon,
            maximumSystemVersion: report.maximumSystemVersion,
            communityDeviceCount: report.deviceCount,
            communityPercentage: report.percentage,
            confidence: confidence,
            sourceDetail: detail)
    }
}

/// Disk cache for the last successfully fetched community feed.
public final class CommunityVersionCache: @unchecked Sendable {
    public static let fileName = "community_feed_cache.json"
    private let directory: URL
    private let lock = NSLock()
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    public init(directory: URL) { self.directory = directory }

    public var fileURL: URL { directory.appendingPathComponent(Self.fileName) }

    public func load() -> CommunityVersionFeed? {
        lock.lock(); defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? Self.decoder.decode(CommunityVersionFeed.self, from: data)
    }

    public func save(_ feed: CommunityVersionFeed) {
        lock.lock(); defer { lock.unlock() }
        guard let data = try? Self.encoder.encode(feed) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let staging = directory.appendingPathComponent("." + Self.fileName + "-" + UUID().uuidString + ".tmp")
        defer { try? FileManager.default.removeItem(at: staging) }
        guard FileManager.default.createFile(atPath: staging.path, contents: data) else { return }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            _ = try? FileManager.default.replaceItemAt(fileURL, withItemAt: staging)
        } else {
            try? FileManager.default.moveItem(at: staging, to: fileURL)
        }
    }
}

/// Anonymous version sharing payload. No license key, no email, no user id.
public struct CommunitySharePayload: Codable, Hashable, Sendable {
    public struct AppVersion: Codable, Hashable, Sendable {
        public var bundleIdentifier: String
        public var version: String
        public var build: String?
        public init(bundleIdentifier: String, version: String, build: String? = nil) {
            self.bundleIdentifier = bundleIdentifier
            self.version = version
            self.build = build
        }
    }

    public var schemaVersion: Int
    public var generatedAt: Date
    public var osVersion: String
    public var architecture: String
    public var apps: [AppVersion]

    public init(
        schemaVersion: Int = 1,
        generatedAt: Date = Date(),
        osVersion: String = ProcessInfo.processInfo.operatingSystemVersionString,
        architecture: String = "arm64",
        apps: [AppVersion]
    ) {
        self.schemaVersion = schemaVersion
        self.generatedAt = generatedAt
        self.osVersion = osVersion
        self.architecture = architecture
        self.apps = apps
    }
}

/// Explicit-consent anonymous sharing to a user-configured HTTPS endpoint.
public struct CommunityVersionSharer: Sendable {
    public let session: URLSession

    public init(session: URLSession = .shared) { self.session = session }

    public func share(payload: CommunitySharePayload, endpoint: URL) async throws -> Int {
        guard endpoint.scheme?.lowercased() == "https" else { throw CommunityVersionError.insecureURL }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("AppUpdater/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(payload)
        let (_, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CommunityVersionError.invalidResponse }
        guard http.url?.scheme?.lowercased() == "https" else { throw CommunityVersionError.insecureURL }
        guard (200..<300).contains(http.statusCode) else { throw CommunityVersionError.httpStatus(http.statusCode) }
        return http.statusCode
    }
}
