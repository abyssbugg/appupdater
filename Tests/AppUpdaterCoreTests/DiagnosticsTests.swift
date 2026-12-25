import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct DiagnosticsTests {
    @Test func collectsFilePresenceAndMigrationVersion() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-diag-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("{}".utf8).write(to: dir.appendingPathComponent("rules.json"))
        let state = SettingsMigrationState(
            settingsSchemaVersion: 1,
            recordedFiles: ["rules.json": 1],
            migratedAt: Date(timeIntervalSince1970: 1_700_000_000))
        try JSONEncoder().encode(state).write(to: dir.appendingPathComponent("settings_migration_state.json"))

        let report = DiagnosticsCollector.collect(
            appSupportDirectory: dir,
            appVersion: "9.9.9",
            osVersion: "macOS Test",
            architecture: "arm64",
            scanRoots: [URL(fileURLWithPath: "/Applications")],
            now: Date(timeIntervalSince1970: 1_700_000_100))

        #expect(report.appVersion == "9.9.9")
        #expect(report.osVersion == "macOS Test")
        #expect(report.architecture == "arm64")
        #expect(report.settingsFilesPresent["rules.json"] == true)
        #expect(report.settingsFilesPresent["schedule.json"] == false)
        #expect(report.settingsSchemaVersion == 1)
        #expect(report.scanRoots == ["/Applications"])
        #expect(report.notes.isEmpty)
    }

    @Test func missingDirectoryIsNotedAndJsonRoundTrips() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-diag-missing-\(UUID().uuidString)", isDirectory: true)
        let report = DiagnosticsCollector.collect(
            appSupportDirectory: dir,
            appVersion: "0.1.0",
            osVersion: "macOS Test",
            architecture: "arm64",
            scanRoots: [])
        #expect(report.notes.contains { $0.contains("does not exist") })
        let json = try DiagnosticsCollector.jsonString(report)
        #expect(json.contains("\"appVersion\" : \"0.1.0\""))
        #expect(json.contains("\"settingsFilesPresent\""))
    }

    @Test func crashReportFileNamesAreListedWithoutReadingContents() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-diag-crash-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("secret crash body".utf8).write(to: dir.appendingPathComponent("AppUpdater-2026-12-01.ips"))
        try Data("other".utf8).write(to: dir.appendingPathComponent("Safari-2026-12-01.ips"))
        try Data("crash".utf8).write(to: dir.appendingPathComponent("AppUpdater-2026-12-02.crash"))

        let report = DiagnosticsCollector.collect(
            appSupportDirectory: dir.appendingPathComponent("support"),
            appVersion: "0.1.0",
            osVersion: "macOS Test",
            architecture: "arm64",
            scanRoots: [],
            crashReportsDirectory: dir)
        #expect(report.crashReportFiles == [
            "AppUpdater-2026-12-01.ips", "AppUpdater-2026-12-02.crash",
        ])
        #expect(report.notes.contains { $0.contains("crash report") })
        let json = try DiagnosticsCollector.jsonString(report)
        #expect(!json.contains("secret crash body"))
    }
}
