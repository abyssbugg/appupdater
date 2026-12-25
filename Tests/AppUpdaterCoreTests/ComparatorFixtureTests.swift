// Comparator fixture matrix (CF-01…CF-21) from docs/competitive-analysis/
// comparator-fixtures.csv. Pure logic, zero networking. Swift Testing only.

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite struct ComparatorFixtureTests {
    private let oracle = VersionOracle()

    private func info(
        _ source: SourceKind,
        _ short: String,
        build: String? = nil,
        bundle: String? = nil,
        detail: String? = nil
    ) -> UpdateInfo {
        UpdateInfo(
            source: source,
            newestShortVersion: short,
            newestBundleVersion: bundle,
            newestBuild: build,
            sourceDetail: detail
        )
    }

    private func record(_ json: String) throws -> CaskRecord {
        try JSONDecoder().decode(CaskRecord.self, from: Data(json.utf8))
    }

    // CF-01: demo is a distinct prerelease SKU; the release is newer.
    @Test func cf01_demoBuildIsOlderThanRelease() {
        #expect(oracle.compare("6.7.0", "6.7.0-demo") == .greater)
        #expect(oracle.isUpdateAvailable(installed: "6.7.0-demo", available: "6.7.0"))
        let resolved = oracle.resolve(
            candidates: [info(.cask, "6.7.0")],
            installedShortVersion: "6.7.0-demo",
            installedBundleVersion: "42.6320128")
        #expect(resolved?.newestShortVersion == "6.7.0")
    }

    // CF-02: space-separated channel label parses; 2.21 is not newer than 2.21 Nightly 8.
    @Test func cf02_spaceSeparatedChannelLabelParses() {
        #expect(AppVersion("2.21 Nightly 8").isParseable)
        #expect(oracle.compare("2.21", "2.21 Nightly 8") == .less)
        #expect(!oracle.isUpdateAvailable(installed: "2.21 Nightly 8", available: "2.21"))
        #expect(oracle.resolve(
            candidates: [info(.cask, "2.21")],
            installedShortVersion: "2.21 Nightly 8") == nil)
    }

    // CF-03: identical channel-in-version strings are equal, never an update.
    @Test func cf03_identicalChannelVersionIsCurrent() {
        #expect(oracle.compare("2.21 Nightly 8", "2.21 Nightly 8") == .equal)
        #expect(!oracle.isUpdateAvailable(installed: "2.21 Nightly 8", available: "2.21 Nightly 8"))
    }

    // CF-04: cask hyphen-build splits into marketing + build; equal build is current.
    @Test func cf04_caskHyphenBuildSplitsAndEqualBuildIsCurrent() {
        let split = CaskVersion.split("27.1.0-58756")
        #expect(split.marketing == "27.1.0")
        #expect(split.build == "58756")
        let equal = info(.cask, split.marketing, build: split.build)
        #expect(oracle.resolve(
            candidates: [equal],
            installedShortVersion: "27.1.0",
            installedBundleVersion: "58756") == nil)
        let newer = info(.cask, "27.1.0", build: "58757")
        #expect(oracle.resolve(
            candidates: [newer],
            installedShortVersion: "27.1.0",
            installedBundleVersion: "58756")?.newestBuild == "58757")
    }

    // CF-05: Brave's Chromium major prefix is stripped for comparison only.
    @Test func cf05_braveChromiumPrefixNormalization() {
        #expect(oracle.resolve(
            candidates: [info(.cask, "1.101.67.0")],
            installedShortVersion: "159.1.101.67",
            installedBundleVersion: "201.67",
            installedBundleIdentifier: "com.brave.Browser") == nil)
        #expect(oracle.resolve(
            candidates: [info(.cask, "1.102.67.0")],
            installedShortVersion: "159.1.101.67",
            installedBundleVersion: "201.67",
            installedBundleIdentifier: "com.brave.Browser")?.newestShortVersion == "1.102.67.0")
        // Non-Brave ids are never normalized.
        #expect(oracle.resolve(
            candidates: [info(.cask, "1.102.67.0")],
            installedShortVersion: "159.1.101.67",
            installedBundleIdentifier: "com.example.other") == nil)
    }

    // CF-06: Sparkle build-only update (Rex 2496 → 2511) is offered even
    // when a stale cask (1.0.1) is the strongest group.
    @Test func cf06_sparkleBuildOnlyUpdate() {
        let rex = info(.sparkle, "1.0.2", bundle: "2511")
        let staleCask = info(.cask, "1.0.1")
        #expect(oracle.resolve(
            candidates: [staleCask, rex],
            installedShortVersion: "1.0.2",
            installedBundleVersion: "2496")?.newestBundleVersion == "2511")
        #expect(oracle.resolve(
            candidates: [rex],
            installedShortVersion: "1.0.2",
            installedBundleVersion: "2496")?.newestBundleVersion == "2511")
        #expect(oracle.resolve(
            candidates: [info(.sparkle, "1.0.2", bundle: "2496")],
            installedShortVersion: "1.0.2",
            installedBundleVersion: "2496") == nil)
        // Different build shapes are not comparable (ExpressVPN class).
        #expect(oracle.resolve(
            candidates: [info(.cask, "14.4.0", build: "17595")],
            installedShortVersion: "14.4.0",
            installedBundleVersion: "14.4.0") == nil)
    }

    // CF-07: Ghostty build-only update (18457 → 19211) is offered.
    @Test func cf07_ghosttyBuildOnlyUpdate() {
        let ghostty = info(.sparkle, "1.4.0", bundle: "19211")
        #expect(oracle.resolve(
            candidates: [ghostty],
            installedShortVersion: "1.4.0",
            installedBundleVersion: "18457")?.newestBundleVersion == "19211")
    }

    // CF-08: numeric nightly dates compare numerically.
    @Test func cf08_numericNightlyDateCompares() {
        #expect(oracle.compare(
            "0.1.18-nightly.20261222.6627",
            "0.1.18-nightly.20261221.6559") == .greater)
        #expect(oracle.isUpdateAvailable(
            installed: "0.1.18-nightly.20261221.6559",
            available: "0.1.18-nightly.20261222.6627"))
    }

    // CF-09: stable 0.1.17 is older than installed nightly 0.1.18.
    @Test func cf09_stableOlderThanInstalledNightly() {
        #expect(!oracle.isUpdateAvailable(
            installed: "0.1.18-nightly.20261221.6559",
            available: "0.1.17"))
    }

    // CF-10: equal beta versions are current.
    @Test func cf10_equalBetaIsCurrent() {
        #expect(oracle.compare("8.40.0-beta.4", "8.40.0-beta.4") == .equal)
        #expect(!oracle.isUpdateAvailable(installed: "8.40.0-beta.4", available: "8.40.0-beta.4"))
    }

    // CF-11: semver build metadata is ignored.
    @Test func cf11_semverBuildMetadataIgnored() {
        #expect(oracle.compare("1.1.10+8", "1.1.10") == .equal)
        #expect(!oracle.isUpdateAvailable(installed: "1.1.10+8", available: "1.1.10"))
    }

    // CF-12: leading zeros and zero-fill normalize.
    @Test func cf12_leadingZerosAndZeroFill() {
        #expect(oracle.compare("1.02", "1.2.0") == .equal)
    }

    // CF-13: v prefix is decoration.
    @Test func cf13_vPrefix() {
        #expect(oracle.compare("v1.2.3", "1.2.3") == .equal)
    }

    // CF-14: unknown-word-with-digits is unparseable and refuses an update.
    @Test func cf14_unknownWordWithDigitsRefused() {
        #expect(!AppVersion("1x5").isParseable)
        #expect(!oracle.isUpdateAvailable(installed: "1x5", available: "1.5"))
        #expect(oracle.resolve(
            candidates: [info(.cask, "1.5")],
            installedShortVersion: "1x5") == nil)
    }

    // CF-15: documented deviation — numeric prerelease compares as a zero-numbered component.
    @Test func cf15_numericPrereleaseDeviationDocumented() {
        #expect(oracle.compare("1.0.0-1", "1.0.0-alpha") == .greater)
        #expect(oracle.compare("1.0-2", "1.0.2") == .equal)
    }

    // CF-16: nightly is an ignored channel word (documented conservative policy).
    @Test func cf16_nightlyIsIgnoredChannelWord() {
        #expect(oracle.compare("1.0.0", "1.0.0-nightly") == .equal)
        #expect(!oracle.isUpdateAvailable(installed: "1.0.0-nightly", available: "1.0.0"))
    }

    // CF-17: display strings with build in parens are never fed to the comparator.
    @Test func cf17_buildInParensDisplayIsUnparseable() {
        #expect(!AppVersion("1.0.2 (2496)").isParseable)
        #expect(!oracle.isUpdateAvailable(installed: "1.0.2 (2496)", available: "1.0.2"))
    }

    // CF-18: installed newer than available is never a downgrade.
    @Test func cf18_installedNewerIsCurrent() {
        #expect(oracle.compare("3.17.27", "3.14.30833") == .greater)
        #expect(!oracle.isUpdateAvailable(installed: "3.17.27", available: "3.14.30833"))
    }

    // CF-19: Warp stable channel label is stripped before comparison.
    @Test func cf19_warpStableLabelStripped() {
        let split = CaskVersion.split("0.2026.10.21.08.25.stable_02")
        #expect(split.marketing == "0.2026.10.21.08.25.02")
        #expect(oracle.compare(split.marketing, "0.2026.10.21.08.25.02") == .equal)
    }

    // CF-20: 1Password nightly installed is newer than an older stable claim.
    @Test func cf20_onePasswordNightlyInstalledIsCurrent() {
        #expect(oracle.compare("8.12.52-18.NIGHTLY", "8.12.50") == .greater)
        #expect(!oracle.isUpdateAvailable(installed: "8.12.52-18.NIGHTLY", available: "8.12.50"))
    }

    // CF-21: identity-first cask matching rejects same-named wrong-vendor casks.
    @Test func cf21_identityFirstCaskMatching() throws {
        let orcaCask = try record("""
        {"token":"orca","name":["Orca"],"homepage":"https://github.com/plotly/orca",
         "url":"https://github.com/plotly/orca/releases/download/v1/orca.dmg",
         "version":"1.0","artifacts":[{"app":["Orca.app"]}]}
        """)
        let stably = InstalledApp(
            bundleIdentifier: "com.stablyai.orca", name: "Orca",
            path: "/Applications/Orca.app", shortVersion: "1.4.0")
        #expect(!CaskMatching.caskMatchesInstalledApp(orcaCask, for: stably))

        let stablyCask = try record("""
        {"token":"orca-stably","name":["Orca"],"homepage":"https://github.com/stablyai/orca",
         "url":"https://github.com/stablyai/orca/releases/download/v1/orca.dmg",
         "version":"1.4.319","artifacts":[{"app":["Orca.app"]}]}
        """)
        #expect(CaskMatching.caskMatchesInstalledApp(stablyCask, for: stably))

        let telegramCask = try record("""
        {"token":"telegram","name":["Telegram"],"homepage":"https://telegram.org",
         "url":"https://telegram.org/Telegram.dmg","version":"13.1.0",
         "artifacts":[{"app":["Telegram.app"]},{"uninstall":{"quit":["ru.keepcoder.Telegram"]}}]}
        """)
        let telegramDesktop = InstalledApp(
            bundleIdentifier: "com.tdesktop.Telegram", name: "Telegram",
            path: "/Applications/Telegram.app", shortVersion: "7.3.4")
        #expect(!CaskMatching.caskMatchesInstalledApp(telegramCask, for: telegramDesktop))

        // Muse: a stale wrong cask must not beat the installed version.
        let museCask = try record("""
        {"token":"muse","name":["Muse"],"homepage":"https://muse.example",
         "url":"https://muse.example/Muse.dmg","version":"4.0",
         "artifacts":[{"app":["Muse.app"]}]}
        """)
        #expect(CaskMatching.caskMatchesInstalledApp(museCask, for: InstalledApp(
            bundleIdentifier: "com.muse.app", name: "Muse",
            path: "/Applications/Muse.app", shortVersion: "18.2")))
        #expect(oracle.resolve(
            candidates: [info(.cask, "4.0")],
            installedShortVersion: "18.2") == nil)
    }

    // T5: Grammarly object-shaped app target matches; build-shaped claim is current.
    @Test func grammarlyObjectTargetAndBuildShapedClaim() throws {
        let cask = try record("""
        {"token":"grammarly-desktop","name":["Grammarly Desktop"],
         "homepage":"https://www.grammarly.com/desktop","url":"https://www.grammarly.com/desktop",
         "version":"1.219.1.1",
         "artifacts":[{"app":[{"target":"Grammarly Desktop.app","path":"Grammarly Desktop.app"}]}]}
        """)
        let installed = InstalledApp(
            bundleIdentifier: "com.grammarly.ProjectLlama", name: "Grammarly Desktop",
            path: "/Applications/Grammarly Desktop.app",
            shortVersion: "1.219.1", bundleVersion: "1.219.1.1")
        #expect(CaskMatching.caskMatchesInstalledApp(cask, for: installed))
        #expect(oracle.resolve(
            candidates: [info(.cask, "1.219.1.1")],
            installedShortVersion: "1.219.1",
            installedBundleVersion: "1.219.1.1") == nil)
        #expect(oracle.resolve(
            candidates: [info(.cask, "1.219.2")],
            installedShortVersion: "1.219.1",
            installedBundleVersion: "1.219.1.1")?.newestShortVersion == "1.219.2")
    }

    // T5: ExpressVPN installer-only cask matches via uninstall delete path.
    @Test func expressVPNInstallerOnlyCaskMatches() throws {
        let cask = try record("""
        {"token":"expressvpn","name":["ExpressVPN"],"homepage":"https://www.expressvpn.com",
         "url":"https://www.expressvpn.com/ExpressVPN.dmg","version":"14.4.0,17595",
         "artifacts":[{"installer":{"manual":"ExpressVPN Installer.app"}},
                      {"uninstall":{"delete":["/Applications/ExpressVPN.app"]}}]}
        """)
        let installed = InstalledApp(
            bundleIdentifier: "com.expressvpn.ExpressVPN", name: "ExpressVPN",
            path: "/Applications/ExpressVPN.app",
            shortVersion: "14.4.0", bundleVersion: "14.4.0")
        #expect(CaskMatching.caskMatchesInstalledApp(cask, for: installed))
        let split = CaskVersion.split("14.4.0,17595")
        #expect(split.marketing == "14.4.0")
        #expect(split.build == "17595")
        #expect(oracle.resolve(
            candidates: [info(.cask, split.marketing, build: split.build)],
            installedShortVersion: "14.4.0",
            installedBundleVersion: "14.4.0") == nil)
    }
}
