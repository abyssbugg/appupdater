import Foundation

public enum ConsoleLogLevel: String, Codable, Hashable, Sendable {
    case debug
    case info
    case warn
    case error
}

/// One console log line.
public struct ConsoleLogEntry: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var timestamp: Date
    public var level: ConsoleLogLevel
    public var message: String

    public init(id: UUID = UUID(), timestamp: Date = Date(), level: ConsoleLogLevel, message: String) {
        self.id = id
        self.timestamp = timestamp
        self.level = level
        self.message = message
    }
}

/// In-memory ring buffer + optional log-file writer (Updatest console parity).
public final class ConsoleLogStore: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [ConsoleLogEntry] = []
    private var maxEntries: Int
    private var fileHandle: FileHandle?
    private var fileURL: URL?
    private let formatter: ISO8601DateFormatter

    public init(maxEntries: Int = 2000) {
        self.maxEntries = max(1, maxEntries)
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.formatter = f
    }

    public func setMaxEntries(_ value: Int) {
        lock.lock(); defer { lock.unlock() }
        maxEntries = max(1, value)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
    }

    public func append(_ message: String, level: ConsoleLogLevel = .info) {
        lock.lock(); defer { lock.unlock() }
        let entry = ConsoleLogEntry(level: level, message: message)
        entries.append(entry)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
        if let handle = fileHandle {
            let line = formatter.string(from: entry.timestamp) + " [" + entry.level.rawValue.uppercased() + "] " + entry.message + "\n"
            if let data = line.data(using: .utf8) {
                try? handle.write(contentsOf: data)
            }
        }
    }

    public func snapshot() -> [ConsoleLogEntry] {
        lock.lock(); defer { lock.unlock() }
        return entries
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        entries.removeAll()
    }

    public func text() -> String {
        snapshot().map { entry in
            formatter.string(from: entry.timestamp) + " [" + entry.level.rawValue.uppercased() + "] " + entry.message
        }.joined(separator: "\n")
    }

    public var isSaving: Bool {
        lock.lock(); defer { lock.unlock() }
        return fileHandle != nil
    }

    public var savingURL: URL? {
        lock.lock(); defer { lock.unlock() }
        return fileURL
    }

    public func startSaving(to url: URL) throws {
        lock.lock(); defer { lock.unlock() }
        stopSavingLocked()
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !fm.fileExists(atPath: url.path) {
            guard fm.createFile(atPath: url.path, contents: nil) else {
                throw ConsoleLogError(reason: "could not create log file at " + url.path)
            }
        }
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        fileHandle = handle
        fileURL = url
    }

    public func stopSaving() {
        lock.lock(); defer { lock.unlock() }
        stopSavingLocked()
    }

    private func stopSavingLocked() {
        try? fileHandle?.close()
        fileHandle = nil
        fileURL = nil
    }

    deinit {
        try? fileHandle?.close()
    }
}

public struct ConsoleLogError: LocalizedError, Sendable {
    public let reason: String
    public var errorDescription: String? { reason }
    public init(reason: String) { self.reason = reason }
}
