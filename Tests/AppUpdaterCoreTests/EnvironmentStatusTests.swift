// EnvironmentStatus probe tests: hermetic seams, version parsing, and the
// mas 4.0+ sudo/outdated policy.

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct EnvironmentStatusTests {
    @Test func probeReportsAllFieldsFromSeams() async {
        let probe = EnvironmentProbe(
            fileExists: { path in
                path == "/opt/homebrew/bin/brew" || path == "/opt/homebrew/bin/mas"
            },
            run: { path, args in
                #expect(path == "/opt/homebrew/bin/mas")
                #expect(args == ["version"])
                return "7.0.0\n"
            },
            networkReachable: { true },
            defaultBrowser: { "Safari" },
            microsoftAutoUpdate: { true })
        let status = await probe.probe()
        #expect(status.hasHomebrew)
        #expect(status.hasNetwork)
        #expect(status.hasMASCLI)
        #expect(status.masVersion == "7.0.0")
        #expect(status.masRequiresSudo)
        #expect(!status.masIsOutdated)
        #expect(status.hasMicrosoftAutoUpdate)
        #expect(status.defaultBrowserName == "Safari")
    }

    @Test func oldMasIsOutdatedAndDoesNotRequireSudo() async {
        let probe = EnvironmentProbe(
            fileExists: { $0 == "/usr/local/bin/mas" },
            run: { _, _ in "3.5.0" },
            networkReachable: { false },
            defaultBrowser: { nil },
            microsoftAutoUpdate: { false })
        let status = await probe.probe()
        #expect(status.hasMASCLI)
        #expect(status.masVersion == "3.5.0")
        #expect(!status.masRequiresSudo)
        #expect(status.masIsOutdated)
        #expect(!status.hasHomebrew)
        #expect(!status.hasNetwork)
        #expect(!status.hasMicrosoftAutoUpdate)
        #expect(status.defaultBrowserName == nil)
    }

    @Test func missingMasLeavesVersionNil() async {
        let probe = EnvironmentProbe(
            fileExists: { _ in false },
            run: { _, _ in "should not run" },
            networkReachable: { true },
            defaultBrowser: { "Chrome" },
            microsoftAutoUpdate: { false })
        let status = await probe.probe()
        #expect(!status.hasMASCLI)
        #expect(status.masVersion == nil)
        #expect(!status.masRequiresSudo)
        #expect(!status.masIsOutdated)
    }

    @Test func versionParserHandlesNoiseAndEmpty() {
        #expect(EnvironmentProbe.parseVersion("7.0.0\n") == "7.0.0")
        #expect(EnvironmentProbe.parseVersion("mas 4.1.2") == "4.1.2")
        #expect(EnvironmentProbe.parseVersion("   ") == nil)
        #expect(EnvironmentProbe.parseVersion(nil) == nil)
    }
}
