import Foundation
import Compression

/// Fetches Apple's software-update catalog and extracts release notes from
/// the English `.dist` files (Updatest's SoftwareUpdateNotesService parity).
/// Best-effort: any network/parse failure returns no notes and never blocks
/// the System tab's update list.
public struct SoftwareUpdateNotesService: Sendable {
    public let session: URLSession
    public let catalogURL: URL?
    public let cache: SoftwareUpdateNotesCache?

    public init(
        session: URLSession = .shared,
        catalogURL: URL? = nil,
        cache: SoftwareUpdateNotesCache? = .shared
    ) {
        self.session = session
        self.catalogURL = catalogURL
        self.cache = cache
    }

    /// Returns release notes keyed by `SystemUpdateEntry.id`.
    public func notes(for entries: [SystemUpdateEntry]) async -> [String: String] {
        let candidates = entries.filter { $0.version != nil && $0.kind != .homebrew }
        guard !candidates.isEmpty else { return [:] }
        let url = catalogURL ?? Self.configuredCatalogURL() ?? Self.fallbackCatalogURL
        let cacheKey = url.absoluteString
        if let cached = await cache?.notes(for: cacheKey) {
            return Self.match(entries: candidates, dists: cached)
        }
        guard let catalogData = await fetch(url) else { return [:] }
        let dists = await dists(fromCatalog: catalogData)
        await cache?.store(dists, for: cacheKey)
        return Self.match(entries: candidates, dists: dists)
    }

    // MARK: Catalog

    static let fallbackCatalogURL: URL = {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "swscan.apple.com"
        components.path = "/content/catalogs/others/index-27seed-27-26-15-14-13-12-10.16-10.15-10.14-10.13-10.12-10.11-10.10-10.9-mountainlion-lion-snowleopard-leopard.merged-1.sucatalog.gz"
        return components.url ?? URL(fileURLWithPath: "/")
    }()

    static func configuredCatalogURL() -> URL? {
        let path = "/Library/Preferences/com.apple.SoftwareUpdate.plist"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let raw = plist["CatalogURL"] as? String,
              let url = URL(string: raw),
              url.scheme?.lowercased() == "https" else { return nil }
        return url
    }

    private func fetch(_ url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        request.setValue("AppUpdater/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.url?.scheme?.lowercased() == "https" else { return nil }
            return data
        } catch {
            return nil
        }
    }

    private func dists(fromCatalog data: Data) async -> [DistNote] {
        let raw: Data
        if data.starts(with: [0x1f, 0x8b]) {
            guard let inflated = Self.decompressGzip(data) else { return [] }
            raw = inflated
        } else {
            raw = data
        }
        guard let plist = try? PropertyListSerialization.propertyList(from: raw, format: nil) as? [String: Any],
              let products = plist["Products"] as? [String: Any] else { return [] }
        let candidates = Self.candidateDistURLs(from: products)
        var result: [DistNote] = []
        await withTaskGroup(of: DistNote?.self) { group in
            for url in candidates {
                group.addTask {
                    guard let data = await self.fetch(url),
                          let text = String(data: data, encoding: .utf8) else { return nil }
                    return Self.parseDist(text, url: url)
                }
            }
            for await note in group {
                if let note { result.append(note) }
            }
        }
        return result
    }

    static func candidateDistURLs(from products: [String: Any], limit: Int = 12) -> [URL] {
        var rows: [(date: String, url: URL)] = []
        for (_, value) in products {
            guard let product = value as? [String: Any],
                  let distributions = product["Distributions"] as? [String: Any],
                  let raw = distributions["English"] as? String,
                  let url = URL(string: raw),
                  url.scheme?.lowercased() == "https" else { continue }
            let date: String
            if let d = product["PostDate"] as? Date {
                date = ISO8601DateFormatter().string(from: d)
            } else {
                date = product["PostDate"] as? String ?? ""
            }
            rows.append((date, url))
        }
        rows.sort { $0.date > $1.date }
        return rows.prefix(limit).map(\.url)
    }

    // MARK: Dist parsing

    public struct DistNote: Sendable, Hashable {
        public var url: URL
        public var title: String?
        public var version: String?
        public var build: String?
        public var descriptionHTML: String?
    }

    static func parseDist(_ text: String, url: URL) -> DistNote {
        let suTitle = firstCapture(#""SU_TITLE"\s*=\s*"([^"]*)""#, in: text)
        let suVers = firstCapture(#""SU_VERS"\s*=\s*"([^"]*)""#, in: text)
        let suDescription = firstCapture(#""SU_DESCRIPTION"\s*=\s*'((?:[^'\\]|\\.)*)'"#, in: text)?
            .replacingOccurrences(of: "\\'", with: "'")
            .replacingOccurrences(of: "\\\\", with: "\\")
        let title = suTitle ?? firstCapture(#"<title>([^<]*)</title>"#, in: text)
        let version = suVers
            ?? firstCapture(#"<key>VERSION</key>\s*<string>([^<]*)</string>"#, in: text)
        let build = firstCapture(#"<key>BUILD</key>\s*<string>([^<]*)</string>"#, in: text)
        return DistNote(
            url: url,
            title: title?.trimmingCharacters(in: .whitespacesAndNewlines),
            version: version?.trimmingCharacters(in: .whitespacesAndNewlines),
            build: build?.trimmingCharacters(in: .whitespacesAndNewlines),
            descriptionHTML: suDescription)
    }

    static func match(entries: [SystemUpdateEntry], dists: [DistNote]) -> [String: String] {
        var result: [String: String] = [:]
        for entry in entries {
            guard let note = dists.first(where: { matches(entry: entry, note: $0) }) else { continue }
            if let html = note.descriptionHTML, !html.isEmpty {
                let plain = plainText(fromHTML: html)
                if !plain.isEmpty { result[entry.id] = plain }
            }
        }
        return result
    }

    static func matches(entry: SystemUpdateEntry, note: DistNote) -> Bool {
        if let version = entry.version, !version.isEmpty {
            if note.version == version || note.build == version { return true }
        }
        if let title = note.title, !title.isEmpty {
            let lower = title.lowercased()
            let entryTitle = entry.title.lowercased()
            if lower == entryTitle || lower.contains(entryTitle) || entryTitle.contains(lower) {
                return true
            }
        }
        return false
    }

    static func plainText(fromHTML html: String) -> String {
        var text = html
        let entities: [(String, String)] = [
            ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"),
            ("&apos;", "'"), ("&nbsp;", " "), ("&amp;", "&"),
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        text = text.replacingOccurrences(of: #"<style[^>]*>[\s\S]*?</style>"#, with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<script[^>]*>[\s\S]*?</script>"#, with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<head[^>]*>[\s\S]*?</head>"#, with: "", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"</p\s*>"#, with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        let lines = text.split(separator: "\n").map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }.filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }

    static func firstCapture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    // MARK: Gzip

    static func decompressGzip(_ data: Data) -> Data? {
        let bytes = [UInt8](data)
        guard bytes.count > 18, bytes[0] == 0x1f, bytes[1] == 0x8b, bytes[2] == 0x08 else { return nil }
        var index = 10
        let flags = bytes[3]
        if flags & 0x04 != 0 {
            guard index + 2 <= bytes.count else { return nil }
            let xlen = Int(bytes[index]) | (Int(bytes[index + 1]) << 8)
            index += 2 + xlen
        }
        if flags & 0x08 != 0 {
            while index < bytes.count && bytes[index] != 0 { index += 1 }
            index += 1
        }
        if flags & 0x10 != 0 {
            while index < bytes.count && bytes[index] != 0 { index += 1 }
            index += 1
        }
        if flags & 0x02 != 0 { index += 2 }
        guard index < bytes.count - 8 else { return nil }
        let payload = Array(bytes[index..<(bytes.count - 8)])
        let capacity = max(payload.count * 20, 1 << 20)
        let destination = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        let source = UnsafeMutablePointer<UInt8>.allocate(capacity: payload.count)
        defer {
            destination.deallocate()
            source.deallocate()
        }
        source.initialize(from: payload, count: payload.count)
        let decoded = compression_decode_buffer(
            destination, capacity, source, payload.count, nil, COMPRESSION_ZLIB)
        guard decoded > 0 else { return nil }
        return Data(bytes: destination, count: decoded)
    }
}

/// Small TTL cache for catalog notes (6 hours).
public actor SoftwareUpdateNotesCache {
    public static let shared = SoftwareUpdateNotesCache()
    private var storage: [String: (date: Date, notes: [SoftwareUpdateNotesService.DistNote])] = [:]
    private let ttl: TimeInterval

    public init(ttl: TimeInterval = 6 * 3600) {
        self.ttl = ttl
    }

    func notes(for key: String) -> [SoftwareUpdateNotesService.DistNote]? {
        guard let entry = storage[key], Date().timeIntervalSince(entry.date) < ttl else { return nil }
        return entry.notes
    }

    func store(_ notes: [SoftwareUpdateNotesService.DistNote], for key: String) {
        storage[key] = (Date(), notes)
    }
}
