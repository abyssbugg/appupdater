// ScannerTests.swift — hermetic tests for ProductionAppScanner.
// Scan lane only. Swift Testing ONLY — XCTest discovery is broken on this toolchain
// (Xcode 27 beta, see AGENTS.md gotcha ledger). Swift Testing does not re-export Foundation,
// so `import Foundation` is required here.

import Testing
import Foundation
@testable import AppUpdaterCore

// MARK: - Hermetic fixtures (real .app bundles written under a per-test temp directory)

/// Creates a unique scan root under the process temporary directory.
private func makeScanRoot() throws -> URL {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("appupdater-scantests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
}

/// Writes a standard `.app` bundle into `root` (or a plain file when `asDirectory` is false)
/// and returns its URL. `bundleName` must include the ".app" suffix.
@discardableResult
private func writeBundle(
    in root: URL,
    name bundleName: String,
    plist: [String: Any] = [:],
    withMASReceipt: Bool = false,
    asDirectory: Bool = true
) throws -> URL {
    let appURL = root.appendingPathComponent(bundleName)
    if asDirectory {
        let contents = appURL.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        if withMASReceipt {
            let receiptDir = contents.appendingPathComponent("_MASReceipt")
            try FileManager.default.createDirectory(at: receiptDir, withIntermediateDirectories: true)
            try Data().write(to: receiptDir.appendingPathComponent("_MASReceipt"))
        }
        if !plist.isEmpty {
            let data = try PropertyListSerialization.data(
                fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
        }
    } else {
        try Data("junk".utf8).write(to: appURL)
    }
    return appURL
}

// MARK: - Helpers shared with assertions

/// Path expectation for one component under a directory the scanner enumerates, derived by
/// *performing the same enumeration* (`contentsOfDirectory`) and applying the same trailing-
/// slash normalization. URL arithmetic (appendingPathComponent/resolvingSymlinksInPath) does
/// not reproduce FileManager's directory-symlink-resolving enumeration (e.g. /var →
/// /private/var under the system temporary directory), so predictions come from enumeration.
private func enumeratedAppPath(_ directory: URL, _ component: String) throws -> String {
    let entries = try FileManager.default.contentsOfDirectory(
        at: directory, includingPropertiesForKeys: nil, options: [])
    let entry = try #require(entries.first { $0.lastPathComponent == component })
    var path = entry.path(percentEncoded: false)
    while path.count > 1, path.hasSuffix("/") {
        path.removeLast()
    }
    return path
}

// MARK: - Tests

@Suite struct ScannerTests {

    @Test func mapsInfoPlistBasics() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "Target.app", plist: [
            "CFBundleIdentifier": "com.acme.target",
            "CFBundleName": "Target",
            "CFBundleShortVersionString": "1.2.3",
            "CFBundleVersion": "123",
            "LSMinimumSystemVersion": "14.0",
        ])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])

        #expect(apps.count == 1)
        let app = try #require(apps.first)
        #expect(app.bundleIdentifier == "com.acme.target")
        #expect(app.name == "Target")
        let expectedPath = try enumeratedAppPath(root, "Target.app")
        #expect(app.path == expectedPath)
        #expect(app.shortVersion == "1.2.3")
        #expect(app.bundleVersion == "123")
        #expect(app.minimumSystemVersion == "14.0")
        #expect(app.sparkleFeedURL == nil)
        #expect(app.suDefaultChannel == nil)  // a plist without the key captures nil
        #expect(app.isMacAppStore == false)
        #expect(app.signatureTeamID == nil)   // codesign is another lane's work
        #expect(app.checkedAt == nil)         // result stamping is another lane's work
    }

    @Test func nameUsesFinderDisplayNameThenFolderName() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "DisplayOnly.app", plist: [
            "CFBundleIdentifier": "com.acme.displayonly",
            "CFBundleDisplayName": "Shown Name",
        ])
        try writeBundle(in: root, name: "Bare.app", plist: [
            "CFBundleIdentifier": "com.acme.bare",
        ])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        let byID = Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleIdentifier, $0) })

        #expect(byID["com.acme.displayonly"]?.name == "DisplayOnly")
        #expect(byID["com.acme.bare"]?.name == "Bare")
    }

    @Test func sparkleFeedURLPopulatedWhenSUFeedURLPresent() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let feedURL = "https://updates.acme.example/target/appcast.xml"
        try writeBundle(in: root, name: "Fed.app", plist: [
            "CFBundleIdentifier": "com.acme.fed",
            "CFBundleName": "Fed",
            "SUFeedURL": feedURL,
        ])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        #expect(apps.count == 1)
        #expect(apps.first?.sparkleFeedURL == feedURL)
    }

    @Test func macAppStoreReceiptDetection() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "Store.app", plist: [
            "CFBundleIdentifier": "com.acme.store",
            "CFBundleName": "Store",
        ], withMASReceipt: true)
        try writeBundle(in: root, name: "Vendor.app", plist: [
            "CFBundleIdentifier": "com.acme.vendor",
            "CFBundleName": "Vendor",
        ], withMASReceipt: false)

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        let byID = Dictionary(uniqueKeysWithValues: apps.map { ($0.bundleIdentifier, $0) })

        #expect(byID["com.acme.store"]?.isMacAppStore == true)
        #expect(byID["com.acme.vendor"]?.isMacAppStore == false)
    }

    @Test func macAppStoreRealReceiptPathDetection() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let appURL = try writeBundle(in: root, name: "RealStore.app", plist: [
            "CFBundleIdentifier": "com.acme.realstore",
            "CFBundleName": "RealStore",
        ])
        let receiptDir = appURL.appendingPathComponent("Contents/_MASReceipt", isDirectory: true)
        try FileManager.default.createDirectory(at: receiptDir, withIntermediateDirectories: true)
        try Data("receipt".utf8).write(to: receiptDir.appendingPathComponent("receipt"))

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        let app = try #require(apps.first)
        #expect(app.isMacAppStore == true)
    }

    @Test func capturesSignatureIdentityAndSparklePublicKey() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "Signed.app", plist: [
            "CFBundleIdentifier": "com.acme.signed",
            "CFBundleName": "Signed",
            "SUPublicEDKey": "cHVibGljLWtleS1iYXNlNjQ=",
        ])
        let probe = CodeSignatureProbe { _ in
            CodeSignatureInfo(
                teamID: "TEAM123",
                identifier: "com.acme.signed",
                designatedRequirement: "identifier \"com.acme.signed\" and anchor apple generic",
                isValid: true,
                isAdHoc: false,
                isUnsigned: false)
        }
        let apps = try await ProductionAppScanner(signatureProbe: probe).scan(directoryURLs: [root])
        let app = try #require(apps.first)
        #expect(app.signatureTeamID == "TEAM123")
        #expect(app.signatureRequirement == "identifier \"com.acme.signed\" and anchor apple generic")
        #expect(app.sparklePublicEDKey == "cHVibGljLWtleS1iYXNlNjQ=")
    }

    @Test func ignoresNonAppEntriesAndNonDirectoryAppFiles() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "Real.app", plist: [
            "CFBundleIdentifier": "com.acme.real",
            "CFBundleName": "Real",
        ])
        try Data("notes".utf8).write(to: root.appendingPathComponent("Notes.txt"))
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("Support"), withIntermediateDirectories: true)
        try writeBundle(in: root, name: "Fake.app", asDirectory: false)

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        #expect(apps.count == 1)
        #expect(apps.first?.name == "Real")
    }

    @Test func duplicateBundleIdentifiersKeptAsSeparateEntries() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "One.app", plist: [
            "CFBundleIdentifier": "com.acme.dupe",
            "CFBundleName": "Dupe",
            "CFBundleShortVersionString": "1.0",
        ])
        try writeBundle(in: root, name: "Two.app", plist: [
            "CFBundleIdentifier": "com.acme.dupe",
            "CFBundleName": "Dupe",
            "CFBundleShortVersionString": "2.0",
        ])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        #expect(apps.count == 2)
        #expect(Set(apps.map(\.bundleIdentifier)) == ["com.acme.dupe"])
        #expect(Set(apps.map(\.id)).count == 2)   // id includes path → distinct, no Identifiable collision
        #expect(Set(apps.compactMap(\.shortVersion)) == ["1.0", "2.0"])
    }

    @Test func deterministicSortOrderByNameThenPath() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "Z.app", plist: ["CFBundleName": "Zed", "CFBundleIdentifier": "com.z"])
        try writeBundle(in: root, name: "A.app", plist: ["CFBundleName": "Alpha", "CFBundleIdentifier": "com.a"])
        try writeBundle(in: root, name: "B.app", plist: ["CFBundleName": "Beta", "CFBundleIdentifier": "com.b"])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        #expect(apps.count == 3)
        #expect(apps.map(\.name) == ["A", "B", "Z"])
    }

    @Test func nameTiesSortByPathRegardlessOfInputOrder() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let dirA = root.appendingPathComponent("DirA", isDirectory: true)
        let dirB = root.appendingPathComponent("DirB", isDirectory: true)
        try FileManager.default.createDirectory(at: dirA, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: dirB, withIntermediateDirectories: true)
        try writeBundle(in: dirA, name: "P.app", plist: ["CFBundleName": "Same", "CFBundleIdentifier": "com.pair.a"])
        try writeBundle(in: dirB, name: "P.app", plist: ["CFBundleName": "Same", "CFBundleIdentifier": "com.pair.b"])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [dirB, dirA])
        #expect(apps.count == 2)
        #expect(apps.map(\.name).allSatisfy { $0 == "P" })
        let expectedPaths = [
            try enumeratedAppPath(dirA, "P.app"),
            try enumeratedAppPath(dirB, "P.app"),
        ]
        #expect(apps.map(\.path) == expectedPaths)
    }

    @Test func followsSymlinkedAppBundleAndReportsTheLinkPath() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let realDir = root.appendingPathComponent("Real", isDirectory: true)
        let linkDir = root.appendingPathComponent("Linked", isDirectory: true)
        try FileManager.default.createDirectory(at: realDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: linkDir, withIntermediateDirectories: true)
        let realURL = try writeBundle(in: realDir, name: "Rel.app", plist: [
            "CFBundleIdentifier": "com.acme.rel",
            "CFBundleName": "RelApp",
            "CFBundleShortVersionString": "3.1",
        ])
        let linkURL = linkDir.appendingPathComponent("Rel.app")
        try FileManager.default.createSymbolicLink(at: linkURL, withDestinationURL: realURL)

        let apps = try await ProductionAppScanner().scan(directoryURLs: [linkDir])
        #expect(apps.count == 1)
        let app = try #require(apps.first)
        let linkedPath = try enumeratedAppPath(linkDir, "Rel.app")
        let targetPath = try enumeratedAppPath(realDir, "Rel.app")
        #expect(app.path == linkedPath)   // entry path = the link itself
        #expect(app.path != targetPath)   // NOT the resolved target
        #expect(app.name == "Rel")        // Finder display name of the link target
        #expect(app.shortVersion == "3.1")
    }

    @Test func degenerateAppBundleWithoutInfoPlistUsesFolderNameIdentity() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "Mystery.app")   // Contents only, no Info.plist

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        #expect(apps.count == 1)
        let app = try #require(apps.first)
        #expect(app.bundleIdentifier == "Mystery")   // documented fallback: folder name
        #expect(app.name == "Mystery")
        #expect(app.shortVersion == nil)
        #expect(app.bundleVersion == nil)
    }

    @Test func throwsWhenDirectoryCannotBeListed() async {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-does-not-exist-\(UUID().uuidString)", isDirectory: true)
        // Per scan()'s doc comment: an unlistable directory aborts the scan.
        await #expect(throws: Error.self) {
            _ = try await ProductionAppScanner().scan(directoryURLs: [missing])
        }
    }

    @Test func repeatedDirectoryURLYieldsNoDuplicatePaths() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "A.app", plist: ["CFBundleName": "A", "CFBundleIdentifier": "com.a"])
        try writeBundle(in: root, name: "B.app", plist: ["CFBundleName": "B", "CFBundleIdentifier": "com.b"])

        let once = try await ProductionAppScanner().scan(directoryURLs: [root])
        let twice = try await ProductionAppScanner().scan(directoryURLs: [root, root])
        #expect(once.count == 2)
        #expect(twice.count == 2)   // identical POSIX paths collapse to one entry
    }

    // MARK: - SUDefaultChannel capture (lane channels)

    @Test func suDefaultChannelCapturedWhenPresent() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "Channeled.app", plist: [
            "CFBundleIdentifier": "com.acme.channeled",
            "CFBundleName": "Channeled",
            "SUFeedURL": "https://updates.acme.example/channeled/appcast.xml",
            "SUDefaultChannel": "delta",
        ])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        #expect(apps.count == 1)
        // Captured verbatim (no trimming, no case folding).
        #expect(apps.first?.suDefaultChannel == "delta")
    }

    @Test func suDefaultChannelNilWhenKeyAbsent() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "Plain.app", plist: [
            "CFBundleIdentifier": "com.acme.plain",
            "CFBundleName": "Plain",
        ])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        #expect(apps.count == 1)
        #expect(apps.first?.suDefaultChannel == nil)
    }

    @Test func suDefaultChannelNilWhenEmptyString() async throws {
        let root = try makeScanRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try writeBundle(in: root, name: "EmptyChannel.app", plist: [
            "CFBundleIdentifier": "com.acme.emptychannel",
            "CFBundleName": "EmptyChannel",
            "SUDefaultChannel": "",   // documented: empty string counts as unset
        ])

        let apps = try await ProductionAppScanner().scan(directoryURLs: [root])
        #expect(apps.count == 1)
        #expect(apps.first?.suDefaultChannel == nil)
    }

    @Test func oldEncodedJSONWithoutChannelKeyStillDecodes() throws {
        // Pre-addition fixture: the exact JSON shape the synthesized encoder wrote BEFORE the
        // `suDefaultChannel` field existed (keys in old property order, key absent). Decoding must
        // succeed with the channel nil — an amendment to the coordinator-owned interchange type
        // may never break previously-written encoded UpdateCheck/rules/scan JSON.
        let oldJSON = """
        {"bundleIdentifier":"com.acme.old","name":"Old","path":"/Applications/Old.app",\
        "shortVersion":"1.0","bundleVersion":"10","minimumSystemVersion":"13.0",\
        "signatureTeamID":null,"isMacAppStore":true,\
        "sparkleFeedURL":"https://updates.acme.example/old/appcast.xml",\
        "checkedAt":747811200.0}
        """
        let app = try JSONDecoder().decode(InstalledApp.self, from: Data(oldJSON.utf8))
        #expect(app.suDefaultChannel == nil)          // missing key ⇒ nil, decode NOT rejected
        #expect(app.bundleIdentifier == "com.acme.old")
        #expect(app.name == "Old")
        #expect(app.path == "/Applications/Old.app")
        #expect(app.shortVersion == "1.0")
        #expect(app.bundleVersion == "10")
        #expect(app.minimumSystemVersion == "13.0")
        #expect(app.signatureTeamID == nil)
        #expect(app.isMacAppStore == true)
        #expect(app.sparkleFeedURL == "https://updates.acme.example/old/appcast.xml")

        // Full decode sanity in the other direction: a present key round-trips verbatim.
        var declared = app
        declared.suDefaultChannel = "delta"
        let encoded = try JSONEncoder().encode(declared)
        let redecoded = try JSONDecoder().decode(InstalledApp.self, from: encoded)
        #expect(redecoded.suDefaultChannel == "delta")
    }
}
