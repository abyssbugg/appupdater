import Foundation

/// Cached existence probe for embedded frameworks (Sparkle, Electron) used by
/// list/category rendering. The filesystem check is stable for an installed
/// bundle and was previously repeated for every row on every render.
public enum FrameworkProbe {
    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: Bool] = [:]

        func value(for key: String) -> Bool? {
            lock.lock(); defer { lock.unlock() }
            return values[key]
        }

        func store(_ value: Bool, for key: String) {
            lock.lock(); defer { lock.unlock() }
            values[key] = value
        }
    }

    private static let cache = Cache()

    public static func hasFramework(_ name: String, inAppPath path: String) -> Bool {
        let key = path + "/Contents/Frameworks/" + name
        if let cached = cache.value(for: key) { return cached }
        let exists = FileManager.default.fileExists(atPath: key)
        cache.store(exists, for: key)
        return exists
    }
}
