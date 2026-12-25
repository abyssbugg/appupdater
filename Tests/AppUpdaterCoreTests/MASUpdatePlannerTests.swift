// MAS update two-way planner tests: direct Terminal run, confirm dialog,
// App Store fallback, and unavailable.

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct MASUpdatePlannerTests {
    @Test func directRunWhenTerminalAlertsSuppressed() {
        let mode = MASUpdatePlanner.plan(
            appStoreID: 123456,
            masPath: "/opt/homebrew/bin/mas",
            showTerminalOptions: true,
            suppressTerminalAlert: true)
        #expect(mode == .runInTerminal(command: "/opt/homebrew/bin/mas upgrade 123456"))
    }

    @Test func confirmWhenTerminalAlertsEnabled() {
        let mode = MASUpdatePlanner.plan(
            appStoreID: 123456,
            masPath: "/opt/homebrew/bin/mas",
            showTerminalOptions: true,
            suppressTerminalAlert: false)
        #expect(mode == .confirm(command: "/opt/homebrew/bin/mas upgrade 123456"))
    }

    @Test func fallsBackToAppStoreWhenTerminalOptionsOffOrMasMissing() {
        #expect(MASUpdatePlanner.plan(
            appStoreID: 42,
            masPath: "/opt/homebrew/bin/mas",
            showTerminalOptions: false,
            suppressTerminalAlert: false) == .openAppStore(id: 42))
        #expect(MASUpdatePlanner.plan(
            appStoreID: 42,
            masPath: nil,
            showTerminalOptions: true,
            suppressTerminalAlert: false) == .openAppStore(id: 42))
        #expect(MASUpdatePlanner.plan(
            appStoreID: 42,
            masPath: "   ",
            showTerminalOptions: true,
            suppressTerminalAlert: false) == .openAppStore(id: 42))
    }

    @Test func unavailableWithoutAppStoreID() {
        #expect(MASUpdatePlanner.plan(
            appStoreID: nil,
            masPath: "/opt/homebrew/bin/mas",
            showTerminalOptions: true,
            suppressTerminalAlert: false) == .unavailable)
    }
}
