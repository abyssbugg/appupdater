import Foundation

/// One backup zip discovered in the backups store (T20 rollback UI).
public struct BackupRecord: Codable, Hashable, Sendable, Identifiable {
    public var bundleIdentifier: String
    public var appBundleName: String
    public var zipURL: URL
    public var originalPath: String?
    public var shortVersion: String?
    public var bundleVersion: String?
    public var createdAt: Date
    public var byteCount: Int64

    public var id: String { zipURL.path(percentEncoded: false) }

    public init(
        bundleIdentifier: String,
        appBundleName: String,
        zipURL: URL,
        originalPath: String? = nil,
        shortVersion: String? = nil,
        bundleVersion: String? = nil,
        createdAt: Date,
        byteCount: Int64
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.appBundleName = appBundleName
        self.zipURL = zipURL
        self.originalPath = originalPath
        self.shortVersion = shortVersion
        self.bundleVersion = bundleVersion
        self.createdAt = createdAt
        self.byteCount = byteCount
    }
}

/// Result of a real restore from a backup zip.
public struct RestoreReceipt: Codable, Hashable, Sendable {
    public var restoredAppPath: String
    public var bundleIdentifier: String
    public var shortVersion: String?
    public var bundleVersion: String?
    public var restoredAt: Date
    public var backupZipPath: String
    public var replacedExisting: Bool
    public var displacedCopyPath: String?

    public init(
        restoredAppPath: String,
        bundleIdentifier: String,
        shortVersion: String?,
        bundleVersion: String?,
        restoredAt: Date,
        backupZipPath: String,
        replacedExisting: Bool,
        displacedCopyPath: String? = nil
    ) {
        self.restoredAppPath = restoredAppPath
        self.bundleIdentifier = bundleIdentifier
        self.shortVersion = shortVersion
        self.bundleVersion = bundleVersion
        self.restoredAt = restoredAt
        self.backupZipPath = backupZipPath
        self.replacedExisting = replacedExisting
        self.displacedCopyPath = displacedCopyPath
    }
}

/// Honest restore failures (separate from the frozen InstallerError set).
public enum RestoreError: Error, CustomStringConvertible, Sendable {
    case invalidArchive(reason: String)
    case destinationUnavailable(path: String)
    case extractionFailed(reason: String)
    case verificationFailed(reason: String)
    case appRunning(bundleIdentifier: String)
    case destinationOccupied(path: String)
    case swapFailed(reason: String)

    public var description: String {
        switch self {
        case .invalidArchive(let reason): return "invalid backup archive: \(reason)"
        case .destinationUnavailable(let path): return "restore destination unavailable: \(path)"
        case .extractionFailed(let reason): return "backup extraction failed: \(reason)"
        case .verificationFailed(let reason): return "restored bundle verification failed: \(reason)"
        case .appRunning(let bundleIdentifier):
            return "\(bundleIdentifier) is running — quit it before restoring a backup"
        case .destinationOccupied(let path):
            return "destination already exists at \(path) — pass allowOverwrite to replace it"
        case .swapFailed(let reason): return "restore swap failed: \(reason)"
        }
    }
}

extension BackupManager {

    // MARK: - Listing

    /// Lists managed backup zips under `backupsRoot`, newest first. Reads the
    /// sidecar receipt written at backup time when present; otherwise falls
    /// back to reading the zip's Info.plist. Unreadable zips are still listed
    /// with nil metadata rather than hidden.
    public func listBackups(
        in backupsRoot: URL,
        bundleIdentifier: String? = nil
    ) throws -> [BackupRecord] {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: backupsRoot.path(percentEncoded: false), isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return []
        }
        let folders: [URL]
        if let bundleIdentifier {
            let folder = backupsRoot.appendingPathComponent(
                Self.sanitizedFolderName(forBundleIdentifier: bundleIdentifier))
            var folderIsDirectory: ObjCBool = false
            guard fm.fileExists(atPath: folder.path(percentEncoded: false), isDirectory: &folderIsDirectory),
                  folderIsDirectory.boolValue else { return [] }
            folders = [folder]
        } else {
            folders = try fm.contentsOfDirectory(at: backupsRoot, includingPropertiesForKeys: nil)
                .filter { url in
                    var dir: ObjCBool = false
                    return fm.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &dir)
                        && dir.boolValue
                }
        }

        var records: [BackupRecord] = []
        for folder in folders {
            let folderName = folder.lastPathComponent
            let entries = try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            for entry in entries {
                let fileName = entry.lastPathComponent
                guard let token = Self.managedTimestampToken(ofFileName: fileName) else { continue }
                var entryIsDirectory: ObjCBool = false
                guard fm.fileExists(atPath: entry.path(percentEncoded: false), isDirectory: &entryIsDirectory),
                      !entryIsDirectory.boolValue else { continue }
                let size = ((try? fm.attributesOfItem(atPath: entry.path(percentEncoded: false)))?[.size] as? NSNumber)?.int64Value ?? 0
                let createdAt = Self.date(fromTimestampToken: token) ?? Date(timeIntervalSince1970: 0)
                let bundleName = Self.bundleName(fromBackupFileName: fileName, token: token)
                if let sidecar = Self.readSidecar(for: entry) {
                    records.append(BackupRecord(
                        bundleIdentifier: sidecar.originalPath.isEmpty ? folderName : folderName,
                        appBundleName: bundleName,
                        zipURL: entry,
                        originalPath: sidecar.originalPath,
                        shortVersion: sidecar.originalShortVersion,
                        bundleVersion: sidecar.originalBundleVersion,
                        createdAt: sidecar.createdAt,
                        byteCount: size > 0 ? size : sidecar.byteCount))
                    continue
                }
                let plist = Self.readInfoPlistFromZip(entry, bundleName: bundleName)
                let id = InfoProbe.string(for: ["CFBundleIdentifier"], in: plist) ?? folderName
                records.append(BackupRecord(
                    bundleIdentifier: id,
                    appBundleName: bundleName,
                    zipURL: entry,
                    originalPath: nil,
                    shortVersion: InfoProbe.string(for: ["CFBundleShortVersionString"], in: plist),
                    bundleVersion: InfoProbe.string(for: ["CFBundleVersion"], in: plist),
                    createdAt: createdAt,
                    byteCount: size))
            }
        }
        records.sort {
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return $0.zipURL.path(percentEncoded: false) < $1.zipURL.path(percentEncoded: false)
        }
        return records
    }

    // MARK: - Restore

    /// Restores a backup zip into `destinationRoot` (the folder that should
    /// contain the `.app`). Extracts into a staging folder first, validates the
    /// bundle identity, refuses while the app is running (unless
    /// `allowRunning`), and refuses to overwrite an existing bundle unless
    /// `allowOverwrite` is true. The displaced copy is kept beside the
    /// destination with a `~~~appupdater-restore-old~~~` suffix when overwritten.
    public func restore(
        zipURL: URL,
        to destinationRoot: URL,
        expectedBundleName: String? = nil,
        allowRunning: Bool = false,
        allowOverwrite: Bool = false,
        now: Date = Date()
    ) async throws -> RestoreReceipt {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: zipURL.path(percentEncoded: false), isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            throw RestoreError.invalidArchive(reason: "backup zip not found: \(zipURL.path(percentEncoded: false))")
        }
        let size = ((try? fm.attributesOfItem(atPath: zipURL.path(percentEncoded: false)))?[.size] as? NSNumber)?.int64Value ?? 0
        guard size > 0 else {
            throw RestoreError.invalidArchive(reason: "backup zip is zero bytes: \(zipURL.path(percentEncoded: false))")
        }
        var rootIsDirectory: ObjCBool = false
        guard fm.fileExists(atPath: destinationRoot.path(percentEncoded: false), isDirectory: &rootIsDirectory),
              rootIsDirectory.boolValue else {
            throw RestoreError.destinationUnavailable(path: destinationRoot.path(percentEncoded: false))
        }

        let staging = destinationRoot.appendingPathComponent(
            ".appupdater-restore-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        let extraction = try Self.runProcess(
            executable: "/usr/bin/ditto",
            arguments: ["-x", "-k", zipURL.path(percentEncoded: false), staging.path(percentEncoded: false)])
        guard extraction.terminationStatus == 0 else {
            throw RestoreError.extractionFailed(
                reason: "ditto exited \(extraction.terminationStatus): \(extraction.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
        }

        let topLevel = try fm.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "app" }
        let stagedApp: URL
        if let expectedBundleName {
            guard let match = topLevel.first(where: { $0.lastPathComponent == expectedBundleName }) else {
                throw RestoreError.verificationFailed(
                    reason: "archive does not contain expected bundle \(expectedBundleName)")
            }
            stagedApp = match
        } else {
            guard topLevel.count == 1, let only = topLevel.first else {
                throw RestoreError.verificationFailed(
                    reason: "archive must contain exactly one .app bundle (found \(topLevel.count))")
            }
            stagedApp = only
        }
        var appIsDirectory: ObjCBool = false
        guard fm.fileExists(atPath: stagedApp.path(percentEncoded: false), isDirectory: &appIsDirectory),
              appIsDirectory.boolValue else {
            throw RestoreError.verificationFailed(reason: "extracted .app is not a directory")
        }
        let info = InfoProbe.infoDictionary(appBundleURL: stagedApp)
        guard let bundleID = InfoProbe.string(for: ["CFBundleIdentifier"], in: info),
              !bundleID.isEmpty else {
            throw RestoreError.verificationFailed(reason: "extracted bundle has no readable CFBundleIdentifier")
        }
        if !allowRunning {
            let running = await currentRunningRefs()
            if running.contains(where: { $0.bundleIdentifier == bundleID }) {
                throw RestoreError.appRunning(bundleIdentifier: bundleID)
            }
        }

        let destination = destinationRoot.appendingPathComponent(stagedApp.lastPathComponent)
        let existed = fm.fileExists(atPath: destination.path(percentEncoded: false))
        var displacedPath: String?
        if existed {
            guard allowOverwrite else {
                throw RestoreError.destinationOccupied(path: destination.path(percentEncoded: false))
            }
            let aside = Self.uniqueAsidePath(for: destination)
            do {
                try fm.moveItem(at: destination, to: aside)
            } catch {
                throw RestoreError.swapFailed(reason: "could not move existing bundle aside: \(error)")
            }
            do {
                try fm.moveItem(at: stagedApp, to: destination)
            } catch {
                try? fm.moveItem(at: aside, to: destination)
                throw RestoreError.swapFailed(reason: "could not move restored bundle into place: \(error)")
            }
            displacedPath = aside.path(percentEncoded: false)
        } else {
            do {
                try fm.moveItem(at: stagedApp, to: destination)
            } catch {
                throw RestoreError.swapFailed(reason: "could not move restored bundle into place: \(error)")
            }
        }

        let restoredInfo = InfoProbe.infoDictionary(appBundleURL: destination)
        guard let restoredID = InfoProbe.string(for: ["CFBundleIdentifier"], in: restoredInfo),
              restoredID == bundleID else {
            throw RestoreError.verificationFailed(
                reason: "post-restore bundle identifier mismatch at \(destination.path(percentEncoded: false))")
        }
        return RestoreReceipt(
            restoredAppPath: destination.path(percentEncoded: false),
            bundleIdentifier: bundleID,
            shortVersion: InfoProbe.string(for: ["CFBundleShortVersionString"], in: restoredInfo),
            bundleVersion: InfoProbe.string(for: ["CFBundleVersion"], in: restoredInfo),
            restoredAt: now,
            backupZipPath: zipURL.path(percentEncoded: false),
            replacedExisting: existed,
            displacedCopyPath: displacedPath)
    }

    /// Restores a listed backup record to its recorded original location.
    public func restore(
        record: BackupRecord,
        allowRunning: Bool = false,
        allowOverwrite: Bool = false,
        now: Date = Date()
    ) async throws -> RestoreReceipt {
        guard let originalPath = record.originalPath, !originalPath.isEmpty else {
            throw RestoreError.verificationFailed(
                reason: "backup record has no recorded original path — pass an explicit destination")
        }
        let destinationRoot = URL(fileURLWithPath: originalPath).deletingLastPathComponent()
        let bundleName = URL(fileURLWithPath: originalPath).lastPathComponent
        return try await restore(
            zipURL: record.zipURL,
            to: destinationRoot,
            expectedBundleName: bundleName,
            allowRunning: allowRunning,
            allowOverwrite: allowOverwrite,
            now: now)
    }

    /// Restores a BackupReceipt to its original path's parent folder.
    public func restore(
        receipt: BackupReceipt,
        allowRunning: Bool = false,
        allowOverwrite: Bool = false,
        now: Date = Date()
    ) async throws -> RestoreReceipt {
        let destinationRoot = URL(fileURLWithPath: receipt.originalPath).deletingLastPathComponent()
        let bundleName = URL(fileURLWithPath: receipt.originalPath).lastPathComponent
        return try await restore(
            zipURL: receipt.zipURL,
            to: destinationRoot,
            expectedBundleName: bundleName,
            allowRunning: allowRunning,
            allowOverwrite: allowOverwrite,
            now: now)
    }

    // MARK: - Helpers

    static func date(fromTimestampToken token: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HHmmss'Z'"
        return formatter.date(from: token)
    }

    static func bundleName(fromBackupFileName fileName: String, token: String) -> String {
        var stem = fileName
        if stem.hasSuffix(".zip") { stem.removeLast(4) }
        if stem.hasPrefix(token + "-") { stem.removeFirst(token.count + 1) }
        if let range = stem.range(of: #" -\d+$"#, options: .regularExpression) {
            stem.removeSubrange(range)
        }
        return stem
    }

    static func readSidecar(for zipURL: URL) -> BackupReceipt? {
        let url = sidecarURL(for: zipURL)
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(BackupReceipt.self, from: data)
    }

    static func readInfoPlistFromZip(_ zipURL: URL, bundleName: String) -> [String: Any] {
        let entry = "\(bundleName)/Contents/Info.plist"
        guard let outcome = try? runProcess(
            executable: "/usr/bin/unzip",
            arguments: ["-p", zipURL.path(percentEncoded: false), entry]),
              outcome.terminationStatus == 0 else { return [:] }
        var format = PropertyListSerialization.PropertyListFormat.xml
        guard let root = try? PropertyListSerialization.propertyList(
            from: outcome.stdoutData, options: [], format: &format) else { return [:] }
        return root as? [String: Any] ?? [:]
    }

    static func uniqueAsidePath(for destination: URL) -> URL {
        let parent = destination.deletingLastPathComponent()
        let baseName = destination.lastPathComponent + "~~~appupdater-restore-old~~~"
        var candidate = parent.appendingPathComponent(baseName)
        var sequence = 1
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            sequence += 1
            candidate = parent.appendingPathComponent("\(baseName)-\(sequence)")
        }
        return candidate
    }
}
