import Foundation
import Testing
@testable import AppUpdaterCore

private func makeRestoreWorkspace() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("appupdater-restoretests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func writeRestoreFixture(
    in root: URL,
    name: String = "Fixture.app",
    bundleID: String = "io.appupdater.restorefixture",
    shortVersion: String = "1.2.3",
    bundleVersion: String = "456",
    marker: String = "original"
) throws -> (app: InstalledApp, appURL: URL, infoBytes: Data) {
    let appURL = root.appendingPathComponent(name)
    let contents = appURL.appendingPathComponent("Contents")
    let macos = contents.appendingPathComponent("MacOS")
    try FileManager.default.createDirectory(at: macos, withIntermediateDirectories: true)
    let plist: [String: Any] = [
        "CFBundleIdentifier": bundleID,
        "CFBundleName": "Fixture",
        "CFBundleShortVersionString": shortVersion,
        "CFBundleVersion": bundleVersion,
    ]
    let infoData = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    try infoData.write(to: contents.appendingPathComponent("Info.plist"))
    try Data(marker.utf8).write(to: macos.appendingPathComponent("stub"))
    let app = InstalledApp(
        bundleIdentifier: bundleID, name: "Fixture", path: appURL.path(percentEncoded: false))
    return (app, appURL, infoData)
}

@Suite struct BackupRestoreTests {
    @Test func listBackupsReadsSidecarAndFallsBackToZipPlist() async throws {
        let workspace = try makeRestoreWorkspace()
        let backupsRoot = workspace.appendingPathComponent("Backups", isDirectory: true)
        let fixture = try writeRestoreFixture(in: workspace.appendingPathComponent("Apps"))
        let receipt = try await BackupManager().backup(app: fixture.app, into: backupsRoot)

        let listed = try BackupManager().listBackups(in: backupsRoot)
        let record = try #require(listed.first)
        #expect(listed.count == 1)
        #expect(record.bundleIdentifier == fixture.app.bundleIdentifier)
        #expect(record.appBundleName == "Fixture.app")
        #expect(record.originalPath == fixture.app.path)
        #expect(record.shortVersion == "1.2.3")
        #expect(record.bundleVersion == "456")
        #expect(record.zipURL.lastPathComponent == receipt.zipURL.lastPathComponent)

        try FileManager.default.removeItem(at: BackupManager.sidecarURL(for: receipt.zipURL))
        let fallback = try BackupManager().listBackups(in: backupsRoot)
        let fallbackRecord = try #require(fallback.first)
        #expect(fallbackRecord.bundleIdentifier == fixture.app.bundleIdentifier)
        #expect(fallbackRecord.shortVersion == "1.2.3")
        #expect(fallbackRecord.originalPath == nil)
    }

    @Test func restoreExtractsVerifiedBundleToNewDestination() async throws {
        let workspace = try makeRestoreWorkspace()
        let backupsRoot = workspace.appendingPathComponent("Backups", isDirectory: true)
        let fixture = try writeRestoreFixture(in: workspace.appendingPathComponent("Apps"))
        let receipt = try await BackupManager().backup(app: fixture.app, into: backupsRoot)
        let destinationRoot = workspace.appendingPathComponent("Restored", isDirectory: true)
        try FileManager.default.createDirectory(at: destinationRoot, withIntermediateDirectories: true)

        let restored = try await BackupManager(runningProbe: { [] }).restore(
            zipURL: receipt.zipURL,
            to: destinationRoot,
            expectedBundleName: "Fixture.app",
            allowOverwrite: false)
        #expect(restored.bundleIdentifier == fixture.app.bundleIdentifier)
        #expect(restored.shortVersion == "1.2.3")
        #expect(restored.replacedExisting == false)
        let restoredURL = URL(fileURLWithPath: restored.restoredAppPath)
        #expect(restoredURL.lastPathComponent == "Fixture.app")
        let info = try Data(contentsOf: restoredURL.appendingPathComponent("Contents/Info.plist"))
        let stub = try Data(contentsOf: restoredURL.appendingPathComponent("Contents/MacOS/stub"))
        #expect(info == fixture.infoBytes)
        #expect(stub == Data("original".utf8))
    }

    @Test func restoreRefusesOccupiedDestinationUnlessOverwrite() async throws {
        let workspace = try makeRestoreWorkspace()
        let backupsRoot = workspace.appendingPathComponent("Backups", isDirectory: true)
        let fixture = try writeRestoreFixture(in: workspace.appendingPathComponent("Apps"))
        let receipt = try await BackupManager().backup(app: fixture.app, into: backupsRoot)
        // Mutate the original bundle to simulate the newer install.
        try Data("newer".utf8).write(
            to: fixture.appURL.appendingPathComponent("Contents/MacOS/stub"))

        let manager = BackupManager(runningProbe: { [] })
        do {
            _ = try await manager.restore(receipt: receipt, allowOverwrite: false)
            Issue.record("expected destinationOccupied")
        } catch let error as RestoreError {
            guard case .destinationOccupied = error else {
                Issue.record("unexpected error: \(error)")
                return
            }
        }

        let restored = try await manager.restore(receipt: receipt, allowOverwrite: true)
        #expect(restored.replacedExisting == true)
        #expect(restored.displacedCopyPath != nil)
        let stub = try Data(contentsOf: fixture.appURL.appendingPathComponent("Contents/MacOS/stub"))
        #expect(stub == Data("original".utf8))
        let displaced = try #require(restored.displacedCopyPath)
        let displacedStub = try Data(contentsOf: URL(fileURLWithPath: displaced)
            .appendingPathComponent("Contents/MacOS/stub"))
        #expect(displacedStub == Data("newer".utf8))
    }

    @Test func restoreRefusesWhileAppIsRunning() async throws {
        let workspace = try makeRestoreWorkspace()
        let backupsRoot = workspace.appendingPathComponent("Backups", isDirectory: true)
        let fixture = try writeRestoreFixture(in: workspace.appendingPathComponent("Apps"))
        let receipt = try await BackupManager().backup(app: fixture.app, into: backupsRoot)
        let manager = BackupManager(runningProbe: {
            [RunningRef(bundleIdentifier: fixture.app.bundleIdentifier, processIdentifier: 42)]
        })
        do {
            _ = try await manager.restore(receipt: receipt, allowOverwrite: true)
            Issue.record("expected appRunning")
        } catch let error as RestoreError {
            guard case .appRunning(let bundleID) = error else {
                Issue.record("unexpected error: \(error)")
                return
            }
            #expect(bundleID == fixture.app.bundleIdentifier)
        }
    }

    @Test func restoreRejectsInvalidArchive() async throws {
        let workspace = try makeRestoreWorkspace()
        let bogus = workspace.appendingPathComponent("bogus.zip")
        try Data("not a zip".utf8).write(to: bogus)
        do {
            _ = try await BackupManager(runningProbe: { [] }).restore(
                zipURL: bogus, to: workspace, expectedBundleName: "Fixture.app")
            Issue.record("expected extraction failure")
        } catch let error as RestoreError {
            guard case .extractionFailed = error else {
                Issue.record("unexpected error: \(error)")
                return
            }
        }
    }
}
