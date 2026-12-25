import Foundation
import os

/// Per-app Sparkle channel override (T17 channel override UI). An empty or
/// absent override means "use the app's own SUDefaultChannel declaration".
public struct ChannelOverride: Codable, Hashable, Sendable, Identifiable {
    public var bundleIdentifier: String
    public var channel: String
    public var updatedAt: Date

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, channel: String, updatedAt: Date = Date()) {
        self.bundleIdentifier = bundleIdentifier
        self.channel = channel
        self.updatedAt = updatedAt
    }
}

/// Persists per-app channel overrides to `channel_overrides.json`. Local
/// preference only; SparkleSource applies the override at check time.
public struct ChannelOverrideStore: Sendable {
    public let directory: URL
    public var fileURL: URL { directory.appendingPathComponent("channel_overrides.json") }

    private static let log = Logger(subsystem: "io.appupdater.AppUpdater", category: "channel-overrides")
    private static let maxChannelLength = 64
    private static let maxOverrides = 500

    public init(directory: URL) {
        self.directory = directory
    }

    public func load() async throws -> [ChannelOverride] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        do {
            let decoded = try Self.decoder.decode([ChannelOverride].self, from: data)
            return Self.sanitized(decoded)
        } catch {
            Self.log.error(
                "channel_overrides.json unparseable (\(String(describing: error), privacy: .public)) — treating as empty; next save replaces it"
            )
            return []
        }
    }

    public func save(_ overrides: [ChannelOverride]) async throws {
        _ = try persist(overrides)
    }

    /// Sets or clears one app's channel override. An empty/whitespace channel
    /// removes the override (back to the app's own declaration).
    @discardableResult
    public func setOverride(
        _ bundleIdentifier: String, channel: String, at date: Date = Date()
    ) async throws -> [ChannelOverride] {
        let clean = Self.normalized(channel)
        var overrides = try await load()
        overrides.removeAll { $0.bundleIdentifier == bundleIdentifier }
        if !clean.isEmpty {
            overrides.append(ChannelOverride(
                bundleIdentifier: bundleIdentifier, channel: clean, updatedAt: date))
        }
        return try persist(overrides)
    }

    @discardableResult
    public func removeOverride(_ bundleIdentifier: String) async throws -> [ChannelOverride] {
        var overrides = try await load()
        overrides.removeAll { $0.bundleIdentifier == bundleIdentifier }
        return try persist(overrides)
    }

    /// Dictionary projection consumed by SparkleSource.
    public func dictionary() async throws -> [String: String] {
        var result: [String: String] = [:]
        for override in try await load() {
            result[override.bundleIdentifier] = override.channel
        }
        return result
    }

    @discardableResult
    private func persist(_ overrides: [ChannelOverride]) throws -> [ChannelOverride] {
        let clean = Self.sanitized(overrides)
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
            throw RuleStoreWriteFailure(reason: "could not stage channel_overrides.json write in \(dir.path)")
        }
        do {
            let handle = try FileHandle(forWritingTo: staging)
            defer { try? handle.close() }
            try handle.write(contentsOf: data)
        } catch {
            throw RuleStoreWriteFailure(reason: "staging channel_overrides.json write failed: \(error)")
        }
        if FileManager.default.fileExists(atPath: target.path) {
            _ = try FileManager.default.replaceItemAt(target, withItemAt: staging)
        } else {
            try FileManager.default.moveItem(at: staging, to: target)
        }
    }

    static func normalized(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxChannelLength else { return trimmed }
        return String(trimmed.prefix(maxChannelLength))
    }

    static func sanitized(_ overrides: [ChannelOverride]) -> [ChannelOverride] {
        var byBundle: [String: ChannelOverride] = [:]
        for override in overrides {
            let clean = normalized(override.channel)
            guard !clean.isEmpty, !override.bundleIdentifier.isEmpty else { continue }
            var normalizedOverride = override
            normalizedOverride.channel = clean
            if let existing = byBundle[override.bundleIdentifier],
               existing.updatedAt >= normalizedOverride.updatedAt {
                continue
            }
            byBundle[override.bundleIdentifier] = normalizedOverride
        }
        var survivors = Array(byBundle.values)
        if survivors.count > maxOverrides {
            survivors.sort { $0.updatedAt > $1.updatedAt }
            survivors = Array(survivors.prefix(maxOverrides))
        }
        return survivors.sorted { $0.bundleIdentifier < $1.bundleIdentifier }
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
