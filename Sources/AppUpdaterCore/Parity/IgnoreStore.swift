import Foundation
import os

/// Kinds of user-controlled ignore/skip records (Updatest parity).
public enum IgnoreKind: String, Codable, CaseIterable, Sendable {
    case appTemporary
    case appPermanent
    case versionSkip
    case versionSkipTemporary
    case adoption
    case adoptionTemporary
    case api
    case apiTemporary
    case setapp
    case setappTemporary
    case testFlight
    case testFlightTemporary
    case pinned
    case pinnedTemporary
    case formula
    case formulaTemporary
    case system
    case systemTemporary
    case package
    case packageTemporary

    public var title: String {
        switch self {
        case .appTemporary: return "App ignored temporarily"
        case .appPermanent: return "App ignored"
        case .versionSkip: return "Version skipped"
        case .versionSkipTemporary: return "Version skipped temporarily"
        case .adoption: return "Homebrew adoption ignored"
        case .adoptionTemporary: return "Homebrew adoption ignored temporarily"
        case .api: return "Community/API updates ignored"
        case .apiTemporary: return "Community/API updates ignored temporarily"
        case .setapp: return "Setapp ignored"
        case .setappTemporary: return "Setapp ignored temporarily"
        case .testFlight: return "TestFlight ignored"
        case .testFlightTemporary: return "TestFlight ignored temporarily"
        case .pinned: return "Pinned in Homebrew"
        case .pinnedTemporary: return "Pinned in Homebrew temporarily"
        case .formula: return "Formula ignored"
        case .formulaTemporary: return "Formula ignored temporarily"
        case .system: return "System item ignored"
        case .systemTemporary: return "System item ignored temporarily"
        case .package: return "Package ignored"
        case .packageTemporary: return "Package ignored temporarily"
        }
    }

    /// The permanent domain kind a temporary variant belongs to.
    public var baseKind: IgnoreKind {
        switch self {
        case .adoptionTemporary: return .adoption
        case .apiTemporary: return .api
        case .setappTemporary: return .setapp
        case .testFlightTemporary: return .testFlight
        case .pinnedTemporary: return .pinned
        default: return self
        }
    }

    public var isTemporary: Bool {
        switch self {
        case .appTemporary, .versionSkipTemporary, .formulaTemporary,
             .systemTemporary, .packageTemporary, .adoptionTemporary,
             .apiTemporary, .setappTemporary, .testFlightTemporary, .pinnedTemporary:
            return true
        default:
            return false
        }
    }
}

/// One persisted ignore/skip record. target is a bundle identifier for app
/// kinds, a formula/cask token for package kinds, or a softwareupdate label
/// for system kinds. expiresAt == nil means permanent.
public struct IgnoreEntry: Codable, Hashable, Sendable, Identifiable {
    public var kind: IgnoreKind
    public var target: String
    public var version: String?
    public var createdAt: Date
    public var expiresAt: Date?

    public var id: String {
        kind.rawValue + "|" + target + "|" + (version ?? "")
    }

    public init(
        kind: IgnoreKind,
        target: String,
        version: String? = nil,
        createdAt: Date = Date(),
        expiresAt: Date? = nil
    ) {
        self.kind = kind
        self.target = target
        self.version = version
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }

    public func isExpired(at now: Date = Date()) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt <= now
    }
}

/// Persisted ignore/skip store (ignored.json). Atomic writes, lock-serialized
/// reads/writes, and honest errors (never silently deletes a corrupt file).
public final class IgnoreStore: @unchecked Sendable {
    public static let fileName = "ignored.json"
    private static let log = Logger(subsystem: "io.appupdater.AppUpdater", category: "ignore-store")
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

    private struct Envelope: Codable {
        var schemaVersion: Int
        var entries: [IgnoreEntry]
    }

    public let directory: URL
    private let lock = NSLock()
    public var fileURL: URL { directory.appendingPathComponent(Self.fileName) }

    public init(directory: URL) {
        self.directory = directory
    }

    public func load() throws -> [IgnoreEntry] {
        lock.lock(); defer { lock.unlock() }
        return try loadLocked()
    }

    public func save(_ entries: [IgnoreEntry]) throws {
        lock.lock(); defer { lock.unlock() }
        try saveLocked(entries)
    }

    @discardableResult
    public func add(_ entry: IgnoreEntry) throws -> [IgnoreEntry] {
        lock.lock(); defer { lock.unlock() }
        var entries = try loadLocked()
        entries.removeAll { $0.id == entry.id }
        entries.append(entry)
        entries.sort { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
        try saveLocked(entries)
        return entries
    }

    @discardableResult
    public func remove(id: String) throws -> [IgnoreEntry] {
        lock.lock(); defer { lock.unlock() }
        var entries = try loadLocked()
        entries.removeAll { $0.id == id }
        try saveLocked(entries)
        return entries
    }

    @discardableResult
    public func removeAll(kind: IgnoreKind) throws -> [IgnoreEntry] {
        lock.lock(); defer { lock.unlock() }
        var entries = try loadLocked()
        entries.removeAll { $0.kind == kind }
        try saveLocked(entries)
        return entries
    }

    @discardableResult
    public func removeAll(target: String) throws -> [IgnoreEntry] {
        lock.lock(); defer { lock.unlock() }
        var entries = try loadLocked()
        entries.removeAll { $0.target == target }
        try saveLocked(entries)
        return entries
    }

    /// Active (non-expired) entries at now.
    public func active(at now: Date = Date()) throws -> [IgnoreEntry] {
        try load().filter { !$0.isExpired(at: now) }
    }

    public func isIgnored(bundleID: String, at now: Date = Date()) throws -> Bool {
        try active(at: now).contains {
            ($0.kind == .appTemporary || $0.kind == .appPermanent) && $0.target == bundleID
        }
    }

    public func isSkipped(bundleID: String, version: String?, at now: Date = Date()) throws -> Bool {
        try active(at: now).contains { entry in
            guard entry.target == bundleID else { return false }
            switch entry.kind {
            case .versionSkip, .versionSkipTemporary:
                if let entryVersion = entry.version, let version {
                    return entryVersion == version
                }
                return true
            default:
                return false
            }
        }
    }

    public func isIgnored(kind: IgnoreKind, target: String, at now: Date = Date()) throws -> Bool {
        try active(at: now).contains {
            ($0.kind == kind || $0.kind.baseKind == kind.baseKind) && $0.target == target
        }
    }

    /// Duration choices used by the UI (nil = permanent).
    public static let durationChoices: [(label: String, seconds: TimeInterval?)] = [
        ("1 hour", 3600),
        ("1 day", 86_400),
        ("1 week", 604_800),
        ("1 month", 2_592_000),
        ("Permanently", nil),
    ]

    private func loadLocked() throws -> [IgnoreEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        do {
            let data = try Data(contentsOf: fileURL)
            let envelope = try Self.decoder.decode(Envelope.self, from: data)
            guard envelope.schemaVersion == 1 else {
                throw IgnoreStoreError(reason: "ignored.json has unsupported schemaVersion " + String(envelope.schemaVersion))
            }
            return envelope.entries
        } catch let error as IgnoreStoreError {
            throw error
        } catch {
            Self.log.error("ignored.json unreadable (\(String(describing: error), privacy: .public)) — file untouched")
            throw IgnoreStoreError(reason: "ignored.json could not be read: \(error). The file was not modified.")
        }
    }

    private func saveLocked(_ entries: [IgnoreEntry]) throws {
        let data = try Self.encoder.encode(Envelope(schemaVersion: 1, entries: entries))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let staging = directory.appendingPathComponent("." + Self.fileName + "-" + UUID().uuidString + ".tmp")
        defer { try? FileManager.default.removeItem(at: staging) }
        guard FileManager.default.createFile(atPath: staging.path, contents: data) else {
            throw IgnoreStoreError(reason: "could not stage ignored.json in " + directory.path)
        }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: staging)
        } else {
            try FileManager.default.moveItem(at: staging, to: fileURL)
        }
    }
}

public struct IgnoreStoreError: LocalizedError, Sendable {
    public let reason: String
    public var errorDescription: String? { reason }
    public init(reason: String) { self.reason = reason }
}
