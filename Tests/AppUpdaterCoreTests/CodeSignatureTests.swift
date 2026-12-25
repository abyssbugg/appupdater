// Code-signature verification tests (T9). Pure verifier matrix + live
// Security.framework probe on real temp bundles (unsigned, ad-hoc signed,
// tampered). Swift Testing only.

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite struct CodeSignatureTests {
    private func info(
        team: String? = nil,
        requirement: String? = nil,
        valid: Bool = true,
        adHoc: Bool = false,
        unsigned: Bool = false
    ) -> CodeSignatureInfo {
        CodeSignatureInfo(
            teamID: team,
            identifier: "com.example.app",
            designatedRequirement: requirement,
            isValid: valid,
            isAdHoc: adHoc,
            isUnsigned: unsigned,
            error: valid ? nil : "invalid")
    }

    @Test func matchingTeamIDAndRequirementPasses() {
        let installed = info(team: "TEAM123", requirement: "identifier \"com.example.app\" and anchor apple generic")
        let staged = info(team: "TEAM123", requirement: "identifier \"com.example.app\" and anchor apple generic")
        guard case .match(let detail) = CodeSignatureVerifier.verify(installed: installed, staged: staged) else {
            Issue.record("expected match")
            return
        }
        #expect(detail.contains("TEAM123"))
    }

    @Test func differentTeamIDIsRefused() {
        let installed = info(team: "TEAM123")
        let staged = info(team: "EVIL999")
        guard case .mismatch(let reason) = CodeSignatureVerifier.verify(installed: installed, staged: staged) else {
            Issue.record("expected mismatch")
            return
        }
        #expect(reason.contains("team ID mismatch"))
        #expect(reason.contains("TEAM123"))
        #expect(reason.contains("EVIL999"))
    }

    @Test func tamperedStagedSignatureIsRefusedEvenWithSameTeam() {
        let installed = info(team: "TEAM123")
        let staged = info(team: "TEAM123", valid: false)
        guard case .mismatch(let reason) = CodeSignatureVerifier.verify(installed: installed, staged: staged) else {
            Issue.record("expected mismatch")
            return
        }
        #expect(reason.contains("invalid or tampered"))
    }

    @Test func unsignedInstalledRejectsSignedStaged() {
        let installed = info(valid: false, unsigned: true)
        let staged = info(team: "TEAM123")
        guard case .mismatch(let reason) = CodeSignatureVerifier.verify(installed: installed, staged: staged) else {
            Issue.record("expected mismatch")
            return
        }
        #expect(reason.contains("installed app is unsigned"))
    }

    @Test func signedInstalledRejectsUnsignedStaged() {
        let installed = info(team: "TEAM123")
        let staged = info(valid: false, unsigned: true)
        guard case .mismatch(let reason) = CodeSignatureVerifier.verify(installed: installed, staged: staged) else {
            Issue.record("expected mismatch")
            return
        }
        #expect(reason.contains("staged app is unsigned"))
    }

    @Test func unsignedToUnsignedIsAllowedWithHonestDetail() {
        let installed = info(valid: false, unsigned: true)
        let staged = info(valid: false, unsigned: true)
        guard case .match(let detail) = CodeSignatureVerifier.verify(installed: installed, staged: staged) else {
            Issue.record("expected match")
            return
        }
        #expect(detail.contains("both unsigned"))
    }

    @Test func adHocToAdHocIsAllowed() {
        let installed = info(valid: true, adHoc: true)
        let staged = info(valid: true, adHoc: true)
        guard case .match(let detail) = CodeSignatureVerifier.verify(installed: installed, staged: staged) else {
            Issue.record("expected match")
            return
        }
        #expect(detail.contains("ad-hoc"))
    }

    @Test func adHocInstalledRejectsTeamSignedStaged() {
        let installed = info(valid: true, adHoc: true)
        let staged = info(team: "TEAM123")
        guard case .mismatch(let reason) = CodeSignatureVerifier.verify(installed: installed, staged: staged) else {
            Issue.record("expected mismatch")
            return
        }
        #expect(reason.contains("no team ID"))
    }

    @Test func liveProbeReadsUnsignedAdHocAndTamperedBundles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("codesig-probe-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        func makeBundle(_ name: String) throws -> URL {
            let app = root.appendingPathComponent("\(name).app", isDirectory: true)
            let contents = app.appendingPathComponent("Contents", isDirectory: true)
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            <key>CFBundleIdentifier</key><string>com.example.\(name.lowercased())</string>
            <key>CFBundleName</key><string>\(name)</string>
            <key>CFBundleExecutable</key><string>\(name)</string>
            </dict></plist>
            """
            try plist.write(to: contents.appendingPathComponent("Info.plist"), atomically: true, encoding: .utf8)
            let macOS = contents.appendingPathComponent("MacOS", isDirectory: true)
            try FileManager.default.createDirectory(at: macOS, withIntermediateDirectories: true)
            try Data("#!/bin/sh\nexit 0\n".utf8).write(to: macOS.appendingPathComponent(name))
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: macOS.appendingPathComponent(name).path)
            return app
        }

        let unsigned = try makeBundle("Unsigned")
        let unsignedInfo = CodeSignatureProbe.live.probe(appBundleURL: unsigned)
        #expect(unsignedInfo.isUnsigned == true)
        #expect(unsignedInfo.teamID == nil)

        let signed = try makeBundle("Signed")
        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["--force", "--sign", "-", signed.path]
        try sign.run()
        sign.waitUntilExit()
        #expect(sign.terminationStatus == 0)
        let signedInfo = CodeSignatureProbe.live.probe(appBundleURL: signed)
        #expect(signedInfo.isUnsigned == false)
        #expect(signedInfo.isAdHoc == true)
        #expect(signedInfo.isValid == true)

        // Tamper after signing: modify Info.plist bytes.
        let plistURL = signed.appendingPathComponent("Contents/Info.plist")
        var bytes = try Data(contentsOf: plistURL)
        bytes.append(Data("<!-- tampered -->".utf8))
        try bytes.write(to: plistURL)
        let tamperedInfo = CodeSignatureProbe.live.probe(appBundleURL: signed)
        #expect(tamperedInfo.isValid == false)
    }
}
