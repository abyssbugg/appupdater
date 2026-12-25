import Foundation
import os

/// One user-assigned tag on an installed app (T20 advanced filters/tags).
public struct AppTag: Codable, Hashable, Sendable, Identifiable {
    public var bundleIdentifier: String
    public var tag: String
    public var createdAt: Date

    public var id: String { bundleIdentifier + "|" + tag.lowercased() }

    public init(bundleIdentifier: String, tag: String, createdAt: Date = Date()) {
        self.bundleIdentifier = bundleIdentifier
        self.tag = tag
        self.createdAt = createdAt
    }
}

/// Per-app tags persisted to `tags.json` beside rules.json. Tags are local
/// organization metadata only: they never affect update checks, installs or
/// rule decisions.
public struct TagStore: Sendable {
    public let directory: URL
    public var fileURL: URL { directory.appendingPathComponent("tags.json") }

    private static let log = Logger(subsystem: "io.appupdater.AppUpdater", category: "tags")
    private static let maxTagLength = 32
    private static let maxTagsPerBundle = 20
    private static let maxTotalTags = 500

    public init(directory: URL) {
        self.directory = directory
    }

    public func load() async throws -> [AppTag] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        do {
            let decoded = try Self.decoder.decode([AppTag].self, from: data)
            return Self.sanitized(decoded)
        } catch {
            Self.log.error(
                "tags.json unparseable (\(String(describing: error), privacy: .public)) — treating as empty; next save replaces it"
            )
            return []
        }
    }

    public func save(_ tags: [AppTag]) async throws {
        _ = try persist(tags)
    }

    @discardableResult
    public func setTag(
        _ bundleIdentifier: String, tag: String, at date: Date = Date()
    ) async throws -> [AppTag] {
        let cleanTag = Self.normalized(tag)
        guard !cleanTag.isEmpty else { return try await load() }
        var tags = try await load()
        if !tags.contains(where: {
            $0.bundleIdentifier == bundleIdentifier
                && $0.tag.lowercased() == cleanTag.lowercased()
        }) {
            tags.append(AppTag(bundleIdentifier: bundleIdentifier, tag: cleanTag, createdAt: date))
        }
        return try persist(tags)
    }

    @discardableResult
    public func removeTag(_ bundleIdentifier: String, tag: String) async throws -> [AppTag] {
        let cleanTag = Self.normalized(tag)
        var tags = try await load()
        tags.removeAll {
            $0.bundleIdentifier == bundleIdentifier
                && $0.tag.lowercased() == cleanTag.lowercased()
        }
        return try persist(tags)
    }

    @discardableResult
    public func removeAllTags(for bundleIdentifier: String) async throws -> [AppTag] {
        var tags = try await load()
        tags.removeAll { $0.bundleIdentifier == bundleIdentifier }
        return try persist(tags)
    }

    public func tags(for bundleIdentifier: String) async throws -> [String] {
        try await load()
            .filter { $0.bundleIdentifier == bundleIdentifier }
            .map(\.tag)
    }

    public func allTagNames() async throws -> [String] {
        let names = Set(try await load().map { $0.tag.lowercased() })
        return names.sorted()
    }

    @discardableResult
    private func persist(_ tags: [AppTag]) throws -> [AppTag] {
        let clean = Self.sanitized(tags)
        let data = try Self.encoder.encode(clean)
        try writeBytesAtomically(data, to: fileURL)
        return clean
    }

    private func writeBytesAtomically(_ data: Data, to target: URL) throws {
        let dir = target.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let staging = dir.appendingPathComponent(".\(target.lastPathComponent)-\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: staging) }
        guard FileManager.default.createFile(atPath: staging.path, contents: Data()) else {
            throw RuleStoreWriteFailure(reason: "could not stage tags.json write in \(dir.path)")
        }
        do {
            let handle = try FileHandle(forWritingTo: staging)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
        } catch {
            throw RuleStoreWriteFailure(reason: "staging tags.json write failed: \(error)")
        }
        if FileManager.default.fileExists(atPath: target.path) {
            _ = try FileManager.default.replaceItemAt(target, withItemAt: staging)
        } else {
            try FileManager.default.moveItem(at: staging, to: target)
        }
    }

    static func normalized(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxTagLength else { return trimmed }
        return String(trimmed.prefix(maxTagLength))
    }

    static func sanitized(_ tags: [AppTag]) -> [AppTag] {
        var byIdentity: [String: AppTag] = [:]
        for tag in tags {
            let clean = normalized(tag.tag)
            guard !clean.isEmpty, !tag.bundleIdentifier.isEmpty else { continue }
            var normalizedTag = tag
            normalizedTag.tag = clean
            let identity = tag.bundleIdentifier + "|" + clean.lowercased()
            if let existing = byIdentity[identity], existing.createdAt <= normalizedTag.createdAt {
                continue
            }
            byIdentity[identity] = normalizedTag
        }
        var survivors = Array(byIdentity.values)

        // Per-bundle cap: keep the newest decisions.
        let grouped = Dictionary(grouping: survivors, by: \.bundleIdentifier)
        var kept: [AppTag] = []
        for (_, group) in grouped {
            let sorted = group.sorted { $0.createdAt > $1.createdAt }
            kept.append(contentsOf: sorted.prefix(maxTagsPerBundle))
        }
        survivors = kept

        // Global cap: keep the newest decisions.
        if survivors.count > maxTotalTags {
            survivors.sort { $0.createdAt > $1.createdAt }
            survivors = Array(survivors.prefix(maxTotalTags))
        }
        return survivors.sorted {
            if $0.bundleIdentifier != $1.bundleIdentifier {
                return $0.bundleIdentifier < $1.bundleIdentifier
            }
            let left = $0.tag.lowercased()
            let right = $1.tag.lowercased()
            if left != right { return left < right }
            return $0.createdAt < $1.createdAt
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
