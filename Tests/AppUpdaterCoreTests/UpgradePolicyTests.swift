import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct UpgradePolicyTests {
    @Test func demoAndTrialBuildsArePaidUpgradeCandidates() {
        #expect(UpgradePolicy.isDemoOrTrial("6.7.0-demo"))
        #expect(UpgradePolicy.isDemoOrTrial("2.0 Trial"))
        #expect(!UpgradePolicy.isDemoOrTrial("6.7.0"))
        #expect(!UpgradePolicy.isDemoOrTrial(nil))
        #expect(UpgradePolicy.actionLabel(installedVersion: "6.7.0-demo") == "Upgrade…")
        #expect(UpgradePolicy.actionLabel(installedVersion: "6.7.0") == "Update…")
        #expect(UpgradePolicy.badgeLabel(installedVersion: "6.7.0-demo") == "Upgrade available")
        #expect(UpgradePolicy.badgeLabel(installedVersion: "6.7.0") == nil)
    }
}
