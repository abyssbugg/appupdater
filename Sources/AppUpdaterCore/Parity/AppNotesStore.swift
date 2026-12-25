import Foundation

/// One per-app private note (license key, reminder, etc.).
public struct AppNote: Codable, Hashable, Sendable, Identifiable {
    public var bundleIdentifier: String
    public var text: String
    public var updatedAt: Date

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, text: String, updatedAt: Date = Date()) {
        self.bundleIdentifier = bundleIdentifier
        self.text = text
        self.updatedAt = updatedAt
    }
}

/// Persisted per-app notes (app_notes.json). Atomic writes; missing/corrupt
/// files load as empty (logged), never crash.
public final class AppNotesStore: @unchecked Sendable {
    public static let fileName = "app_notes.json"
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

    private struct Envelope: Codable {
        var schemaVersion: Int
        var notes: [AppNote]
    }

    public init(directory: URL) { self.directory = directory }
    public var fileURL: URL { directory.appendingPathComponent(Self.fileName) }

    public func load() -> [String: AppNote] {
        lock.lock(); defer { lock.unlock() }
        return loadLocked()
    }

    public func note(for bundleID: String) -> AppNote? {
        load()[bundleID]
    }

    @discardableResult
    public func setNote(bundleID: String, text: String) throws -> [String: AppNote] {
        lock.lock(); defer { lock.unlock() }
        var notes = loadLocked()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            notes.removeValue(forKey: bundleID)
        } else {
            notes[bundleID] = AppNote(bundleIdentifier: bundleID, text: text)
        }
        try saveLocked(notes)
        return notes
    }

    @discardableResult
    public func removeNote(bundleID: String) throws -> [String: AppNote] {
        try setNote(bundleID: bundleID, text: "")
    }

    private func loadLocked() -> [String: AppNote] {
        guard let data = try? Data(contentsOf: fileURL),
              let envelope = try? Self.decoder.decode(Envelope.self, from: data),
              envelope.schemaVersion == 1 else { return [:] }
        return Dictionary(uniqueKeysWithValues: envelope.notes.map { ($0.bundleIdentifier, $0) })
    }

    private func saveLocked(_ notes: [String: AppNote]) throws {
        let list = notes.values.sorted { $0.bundleIdentifier < $1.bundleIdentifier }
        let data = try Self.encoder.encode(Envelope(schemaVersion: 1, notes: list))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let staging = directory.appendingPathComponent("." + Self.fileName + "-" + UUID().uuidString + ".tmp")
        defer { try? FileManager.default.removeItem(at: staging) }
        guard FileManager.default.createFile(atPath: staging.path, contents: data) else {
            throw AppNotesError(reason: "could not stage app_notes.json in " + directory.path)
        }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: staging)
        } else {
            try FileManager.default.moveItem(at: staging, to: fileURL)
        }
    }
}

public struct AppNotesError: LocalizedError, Sendable {
    public let reason: String
    public var errorDescription: String? { reason }
    public init(reason: String) { self.reason = reason }
}
