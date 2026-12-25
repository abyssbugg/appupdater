import Foundation

/// Local, user-exportable diagnostics snapshot (T17). Contains no secrets and
/// no personal data — only version strings, file-presence booleans, and
/// non-sensitive paths the owner can review before sharing.
public struct DiagnosticsReport: Codable, Hashable, Sendable {
    public var generatedAt: Date
    public var appVersion: String
    public var osVersion: String
    public var architecture: String
    public var appSupportPath: String
    public var settingsFilesPresent: [String: Bool]
    public var settingsSchemaVersion: Int?
    public var scanRoots: [String]
    /// File NAMES (never contents) of AppUpdater crash reports found in the
    /// user's DiagnosticReports folder. Local crash-reporting surface (T17).
    public var crashReportFiles: [String]
    public var notes: [String]

    public init(
        generatedAt: Date,
        appVersion: String,
        osVersion: String,
        architecture: String,
        appSupportPath: String,
        settingsFilesPresent: [String: Bool],
        settingsSchemaVersion: Int?,
        scanRoots: [String],
        crashReportFiles: [String] = [],
        notes: [String] = []
    ) {
        self.generatedAt = generatedAt
        self.appVersion = appVersion
        self.osVersion = osVersion
        self.architecture = architecture
        self.appSupportPath = appSupportPath
        self.settingsFilesPresent = settingsFilesPresent
        self.settingsSchemaVersion = settingsSchemaVersion
        self.scanRoots = scanRoots
        self.crashReportFiles = crashReportFiles
        self.notes = notes
    }
}

public enum DiagnosticsCollector {
    public static let trackedFiles: [String] = [
        "rules.json",
        "schedule.json",
        "proxy_settings.json",
        "auto_apply_settings.json",
        "terminal_emulator.json",
        "scan_locations.json",
        "manual_sources.json",
        "display_settings.json",
        "welcome_state.json",
        "settings_migration_state.json",
        "cask.json",
        "formula.json",
    ]

    public static func collect(
        appSupportDirectory: URL,
        appVersion: String,
        osVersion: String = ProcessInfo.processInfo.operatingSystemVersionString,
        architecture: String = currentArchitecture(),
        scanRoots: [URL] = DefaultScanRoots.roots(),
        crashReportsDirectory: URL? = nil,
        now: Date = Date()
    ) -> DiagnosticsReport {
        let fm = FileManager.default
        var present: [String: Bool] = [:]
        for name in trackedFiles {
            present[name] = fm.fileExists(
                atPath: appSupportDirectory.appendingPathComponent(name).path)
        }
        var schemaVersion: Int?
        let migrationURL = appSupportDirectory.appendingPathComponent("settings_migration_state.json")
        if let data = try? Data(contentsOf: migrationURL),
           let state = try? JSONDecoder().decode(SettingsMigrationState.self, from: data) {
            schemaVersion = state.settingsSchemaVersion
        }
        var notes: [String] = []
        if !fm.fileExists(atPath: appSupportDirectory.path) {
            notes.append("Application Support directory does not exist yet")
        }
        if present["settings_migration_state.json"] == true, schemaVersion == nil {
            notes.append("settings_migration_state.json exists but could not be decoded")
        }
        let crashDir = crashReportsDirectory ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true)
        let crashFiles = Self.crashReportFileNames(in: crashDir)
        if !crashFiles.isEmpty {
            notes.append("\(crashFiles.count) AppUpdater crash report(s) found in \(crashDir.path) — filenames only, contents never read")
        }
        return DiagnosticsReport(
            generatedAt: now,
            appVersion: appVersion,
            osVersion: osVersion,
            architecture: architecture,
            appSupportPath: appSupportDirectory.path,
            settingsFilesPresent: present,
            settingsSchemaVersion: schemaVersion,
            scanRoots: scanRoots.map(\.path),
            crashReportFiles: crashFiles,
            notes: notes)
    }

    /// Lists AppUpdater crash report file names (never contents) in `directory`.
    public static func crashReportFileNames(in directory: URL, limit: Int = 20) -> [String] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil) else { return [] }
        let names = entries
            .map(\.lastPathComponent)
            .filter { name in
                let lower = name.lowercased()
                return lower.hasPrefix("appupdater")
                    && (lower.hasSuffix(".ips") || lower.hasSuffix(".crash"))
            }
            .sorted()
        return Array(names.prefix(limit))
    }

    public static func jsonString(_ report: DiagnosticsReport) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(report)
        return String(decoding: data, as: UTF8.self)
    }

    public static func currentArchitecture() -> String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }
}
