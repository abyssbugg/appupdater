// T16 tests: default scan roots (~/Applications), system-app classification,
// installed Homebrew formulae probe, and read-only system update probe.

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct ScanAndSystemTests {
    private func tempHome() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-scanroots-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func defaultRootsIncludeUserApplicationsWhenPresent() throws {
        let home = try tempHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let userApps = home.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: userApps, withIntermediateDirectories: true)

        let roots = DefaultScanRoots.roots(homeDirectory: home)

        #expect(roots.count == 2)
        #expect(roots[0].path == "/Applications")
        #expect(roots[1].path == userApps.path)
    }

    @Test func defaultRootsOmitMissingUserApplications() throws {
        let home = try tempHome()
        defer { try? FileManager.default.removeItem(at: home) }

        let roots = DefaultScanRoots.roots(homeDirectory: home)

        #expect(roots.map(\.path) == ["/Applications"])
    }

    @Test func systemAppClassificationCoversSafariAndSystemPaths() {
        let safari = InstalledApp(
            bundleIdentifier: "com.apple.Safari", name: "Safari",
            path: "/Applications/Safari.app", shortVersion: "18.0")
        let mail = InstalledApp(
            bundleIdentifier: "com.apple.mail", name: "Mail",
            path: "/System/Applications/Mail.app", shortVersion: "15.0")
        let thirdParty = InstalledApp(
            bundleIdentifier: "com.example.app", name: "Example",
            path: "/Applications/Example.app", shortVersion: "1.0")
        let userApp = InstalledApp(
            bundleIdentifier: "com.example.user", name: "UserApp",
            path: "/Users/me/Applications/UserApp.app", shortVersion: "1.0")

        #expect(safari.isSystemApp)
        #expect(mail.isSystemApp)
        #expect(!thirdParty.isSystemApp)
        #expect(!userApp.isSystemApp)
    }

    @Test func installedFormulaeParserHandlesVersionsAndSkipsJunk() {
        let output = """
        git 2.47.1
        node 22.11.0 20.18.1
        python@3.12 3.12.7
        not a valid line with spaces
        """
        let parsed = BrewInstalledFormulaeProbe.parse(output)
        #expect(parsed.map(\.name) == ["git", "node", "python@3.12"])
        #expect(parsed.first { $0.name == "node" }?.versions == ["22.11.0", "20.18.1"])
        #expect(parsed.first { $0.name == "git" }?.versionText == "2.47.1")
    }

    @Test func installedFormulaeProbeUsesReadOnlyCommandAndHardening() async {
        let captured = LockedBox<[String]>([])
        let runner = BrewProcessRunner { launchPath, arguments, environment in
            captured.with { $0 = [launchPath] + arguments }
            #expect(environment["HOMEBREW_NO_AUTO_UPDATE"] == "1")
            return BrewProcessRun(stdout: "git 2.47.1\n", stderr: "", exitStatus: 0)
        }
        let result = await BrewInstalledFormulaeProbe(runner: runner).list()

        #expect(result.verdict == .ok)
        #expect(result.formulae.map(\.name) == ["git"])
        #expect(captured.with { $0 } == ["/usr/bin/env", "brew", "list", "--formula", "--versions"])
    }

    @Test func installedFormulaeProbeReportsBrewMissingHonestly() async {
        let runner = BrewProcessRunner { _, _, _ in
            BrewProcessRun(stdout: "", stderr: "env: brew: No such file or directory", exitStatus: 127)
        }
        let result = await BrewInstalledFormulaeProbe(runner: runner).list()
        #expect(result.verdict == .brewMissing)
        #expect(result.note?.contains("Homebrew was not found") == true)
        #expect(result.formulae.isEmpty)
    }

    @Test func systemUpdateParserReadsStandardOutput() {
        let output = """
        Software Update found the following new or updated software:
        * Label: macOS Sequoia 15.2-24C101
        \tTitle: macOS Sequoia 15.2, Version: 15.2, Size: 1234567KiB, Recommended: YES, Action: restart,
        * Label: Command Line Tools for Xcode 16.2
        \tTitle: Command Line Tools for Xcode 16.2, Version: 16.2, Size: 800000KiB, Recommended: NO, Action: restart,
        """
        let items = SystemUpdateProbe.parse(output)
        #expect(items.count == 2)
        #expect(items[0].label == "macOS Sequoia 15.2-24C101")
        #expect(items[0].title == "macOS Sequoia 15.2")
        #expect(items[0].version == "15.2")
        #expect(items[0].size == "1234567KiB")
        #expect(items[0].recommended == true)
        #expect(items[0].action == "restart")
        #expect(items[1].recommended == false)
    }

    @Test func systemUpdateProbeRunsReadOnlyListAndReportsItems() async {
        let captured = LockedBox<[String]>([])
        let runner = BrewProcessRunner { launchPath, arguments, _ in
            captured.with { $0 = [launchPath] + arguments }
            return BrewProcessRun(
                stdout: """
                Software Update found the following new or updated software:
                * Label: macOS Test 1.0
                \tTitle: macOS Test, Version: 1.0, Size: 10KiB, Recommended: YES, Action: restart,
                """,
                stderr: "", exitStatus: 0)
        }
        let report = await SystemUpdateProbe(runner: runner).list()

        #expect(report.verdict == .ok)
        #expect(report.items.count == 1)
        #expect(report.items[0].title == "macOS Test")
        #expect(captured.with { $0 } == ["/usr/sbin/softwareupdate", "--list"])
    }

    @Test func systemUpdateProbeReportsNoUpdatesAndFailuresHonestly() async {
        let noneRunner = BrewProcessRunner { _, _, _ in
            BrewProcessRun(stdout: "No new software available.\n", stderr: "", exitStatus: 0)
        }
        let none = await SystemUpdateProbe(runner: noneRunner).list()
        #expect(none.verdict == .ok)
        #expect(none.items.isEmpty)
        #expect(none.note == nil)

        let failRunner = BrewProcessRunner { _, _, _ in
            BrewProcessRun(stdout: "", stderr: "network unavailable", exitStatus: 1)
        }
        let failed = await SystemUpdateProbe(runner: failRunner).list()
        #expect(failed.verdict == .failed)
        #expect(failed.note?.contains("exited 1") == true)
    }
}
