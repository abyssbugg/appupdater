// Gatekeeper pre-assessment tests: pure policy matrix + probe parsing +
// swap refusal before any rename. Hermetic (stub runner/probes).

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct GatekeeperCheckTests {
    private func result(_ verdict: SecReport.GatekeeperAssessment, note: String? = nil) -> GatekeeperResult {
        GatekeeperResult(verdict: verdict, source: nil, origin: nil, note: note)
    }

    @Test func acceptedStagedAlwaysMatches() {
        for installed in [SecReport.GatekeeperAssessment.accepted, .rejected, .unknown] {
            let verdict = GatekeeperPolicy.verify(
                installed: result(installed), staged: result(.accepted))
            guard case .match(let detail) = verdict else {
                Issue.record("accepted staged should match")
                continue
            }
            #expect(detail.contains("accepts staged app"))
        }
    }

    @Test func rejectedStagedRefusedOnlyWhenInstalledAccepted() {
        let refused = GatekeeperPolicy.verify(
            installed: result(.accepted), staged: result(.rejected))
        guard case .mismatch(let reason) = refused else {
            Issue.record("expected mismatch")
            return
        }
        #expect(reason.contains("rejected by Gatekeeper"))

        let bothRejected = GatekeeperPolicy.verify(
            installed: result(.rejected), staged: result(.rejected))
        guard case .match(let detail) = bothRejected else {
            Issue.record("expected match for both rejected")
            return
        }
        #expect(detail.contains("no security downgrade"))

        let installedUnknown = GatekeeperPolicy.verify(
            installed: result(.unknown), staged: result(.rejected))
        guard case .match = installedUnknown else {
            Issue.record("expected match when installed unknown")
            return
        }
    }

    @Test func unknownStagedRefusedWhenInstalledAccepted() {
        let refused = GatekeeperPolicy.verify(
            installed: result(.accepted), staged: result(.unknown, note: "spctl failed"))
        guard case .mismatch(let reason) = refused else {
            Issue.record("expected mismatch")
            return
        }
        #expect(reason.contains("could not assess"))

        let allowed = GatekeeperPolicy.verify(
            installed: result(.rejected), staged: result(.unknown, note: "spctl failed"))
        guard case .match(let detail) = allowed else {
            Issue.record("expected match when installed rejected")
            return
        }
        #expect(detail.contains("recorded unknown"))
    }

    @Test func probeParsesAcceptedAndRejectedRuns() async {
        let acceptedProbe = GatekeeperProbe(runner: SecProcessRunner { _, _ in
            SecProcessRunner.Run(
                stdout: "",
                stderr: "App.app: accepted\nsource=Notarized Developer ID\norigin=Developer ID Application: Example (TEAM1234)\n",
                exitStatus: 0)
        })
        let accepted = await acceptedProbe.assess(appURL: URL(fileURLWithPath: "/tmp/App.app"))
        #expect(accepted.verdict == .accepted)
        #expect(accepted.source == "Notarized Developer ID")
        #expect(accepted.origin == "Developer ID Application: Example (TEAM1234)")

        let rejectedProbe = GatekeeperProbe(runner: SecProcessRunner { _, _ in
            SecProcessRunner.Run(
                stdout: "",
                stderr: "App.app: rejected\nsource=no usable signature\n",
                exitStatus: 3)
        })
        let rejected = await rejectedProbe.assess(appURL: URL(fileURLWithPath: "/tmp/App.app"))
        #expect(rejected.verdict == .rejected)
        #expect(rejected.source == "no usable signature")
    }

    @Test func probeLaunchFailureIsUnknownWithNote() async {
        struct Boom: Error {}
        let probe = GatekeeperProbe(runner: SecProcessRunner { _, _ in throw Boom() })
        let result = await probe.assess(appURL: URL(fileURLWithPath: "/tmp/App.app"))
        #expect(result.verdict == .unknown)
        #expect(result.note?.contains("could not be launched") == true)
    }

    @Test func swapRefusesGatekeeperDowngradeBeforeAnyRename() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-gatekeeper-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let installed = root.appendingPathComponent("Installed.app", isDirectory: true)
        let staged = root.appendingPathComponent("Staged.app", isDirectory: true)
        for app in [installed, staged] {
            let contents = app.appendingPathComponent("Contents", isDirectory: true)
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let plist: [String: Any] = [
                "CFBundleIdentifier": "com.example.gatekeeper",
                "CFBundleShortVersionString": "1.0",
            ]
            let data = try PropertyListSerialization.data(
                fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: contents.appendingPathComponent("Info.plist"))
        }

        let signatureProbe = CodeSignatureProbe { _ in
            CodeSignatureInfo(
                teamID: "TEAM1234", identifier: "com.example.gatekeeper",
                designatedRequirement: "identifier com.example.gatekeeper",
                isValid: true, isAdHoc: false, isUnsigned: false)
        }
        let gatekeeperProbe = GatekeeperProbe(runner: SecProcessRunner { _, arguments in
            let path = arguments.last ?? ""
            if path == installed.path {
                return SecProcessRunner.Run(
                    stdout: "", stderr: "Installed.app: accepted\n", exitStatus: 0)
            }
            return SecProcessRunner.Run(
                stdout: "", stderr: "Staged.app: rejected\n", exitStatus: 3)
        })

        do {
            _ = try await AppSwapper.swap(
                staged: DeployedBundle(stagedAppURL: staged, kind: .zip),
                into: installed.path,
                signatureProbe: signatureProbe,
                gatekeeperProbe: gatekeeperProbe)
            Issue.record("expected Gatekeeper refusal")
        } catch {
            #expect(String(describing: error).contains("Gatekeeper pre-assessment failed"))
        }
        // Nothing moved: both bundles still exist at their original paths.
        #expect(FileManager.default.fileExists(atPath: installed.path))
        #expect(FileManager.default.fileExists(atPath: staged.path))
    }
}
