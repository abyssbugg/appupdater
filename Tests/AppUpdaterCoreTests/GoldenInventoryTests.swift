// Golden 65-app inventory regression suite (T8). Hermetic: encodes the
// audit's 65-app inventory (docs/competitive-analysis/04-application-discovery.md,
// inventory-table.md) with representative source claims and asserts the
// oracle's verdict. Catches comparator/precedence regressions without network.

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite struct GoldenInventoryTests {
    private struct Claim {
        let source: SourceKind
        let short: String
        let build: String?
        let bundle: String?

        init(_ source: SourceKind, _ short: String, build: String? = nil, bundle: String? = nil) {
            self.source = source
            self.short = short
            self.build = build
            self.bundle = bundle
        }
    }

    private struct Row {
        let name: String
        let short: String
        let build: String?
        let bundleID: String
        let claims: [Claim]
        let expected: String
    }

    private static let rows: [Row] = [
        Row(name: "1Password", short: "8.12.52-18.NIGHTLY", build: nil,
            bundleID: "com.1password.1password", claims: [Claim(.cask, "8.12.50")], expected: "current"),
        Row(name: "AdGuard", short: "2.21 Nightly 8", build: "2654",
            bundleID: "com.adguard.mac.adguard", claims: [], expected: "unknown"),
        Row(name: "Alcove", short: "1.7.11", build: "208",
            bundleID: "com.alcove.app", claims: [Claim(.cask, "1.7.11")], expected: "current"),
        Row(name: "Antigravity", short: "2.42.0", build: nil,
            bundleID: "com.google.antigravity", claims: [Claim(.cask, "2.42.0")], expected: "current"),
        Row(name: "BlueMail", short: "1.143.73", build: "23421",
            bundleID: "com.bluemail.app", claims: [Claim(.mas, "1.143.73", bundle: "23421")], expected: "current"),
        Row(name: "Brave", short: "159.1.101.67", build: "201.67",
            bundleID: "com.brave.Browser", claims: [Claim(.cask, "1.101.67.0")], expected: "current"),
        Row(name: "ByteRover", short: "4.2.0", build: nil,
            bundleID: "com.byterover.app", claims: [Claim(.unknown, "4.2.0")], expected: "current"),
        Row(name: "CactusVPN", short: "7.4", build: "132",
            bundleID: "com.cactusvpn.app", claims: [], expected: "unknown"),
        Row(name: "Capy", short: "0.13.2", build: nil,
            bundleID: "ai.capy.app", claims: [Claim(.cask, "0.13.1"), Claim(.unknown, "0.13.2")], expected: "current"),
        Row(name: "Chrome", short: "159.0.8154.113", build: "8154.113",
            bundleID: "com.google.Chrome", claims: [Claim(.cask, "159.0.8154.113")], expected: "current"),
        Row(name: "Claude", short: "19.39161.4", build: nil,
            bundleID: "com.anthropic.claudefordesktop", claims: [Claim(.cask, "19.39161.4")], expected: "current"),
        Row(name: "CleanMyMac_5_CLI", short: "1.0.0", build: "10000.0.2607141452",
            bundleID: "com.macpaw.cleanmymac.cli", claims: [Claim(.cask, "1.0.0")], expected: "current"),
        Row(name: "Code", short: "1.151.1", build: nil,
            bundleID: "com.microsoft.VSCode", claims: [Claim(.cask, "1.151.1")], expected: "current"),
        Row(name: "Codenotch", short: "1.29.0", build: "31",
            bundleID: "com.codenotch.app", claims: [Claim(.sparkle, "1.29.0", bundle: "31")], expected: "current"),
        Row(name: "Cursor", short: "3.35.19", build: nil,
            bundleID: "com.todesktop.230313mzl4w4u92", claims: [Claim(.cask, "3.35.11")], expected: "current"),
        Row(name: "DeepSeek Harness", short: "0.3.0-rc.4", build: nil,
            bundleID: "com.deepseek.harness", claims: [Claim(.cask, "0.3.0-rc.4")], expected: "current"),
        Row(name: "Developer", short: "11.1.2", build: "1112.2.3",
            bundleID: "com.apple.dt.Xcode", claims: [Claim(.mas, "11.1.2", bundle: "1112.2.3")], expected: "current"),
        Row(name: "Devin", short: "3.17.27", build: nil,
            bundleID: "com.cognition.devin", claims: [Claim(.cask, "3.14.30833")], expected: "current"),
        Row(name: "DuckDuckGo", short: "1.220.0", build: "907",
            bundleID: "com.duckduckgo.macos.browser", claims: [Claim(.cask, "1.220.0")], expected: "current"),
        Row(name: "ego lite", short: "0.6.5.39", build: "6.5.39",
            bundleID: "com.ego.lite", claims: [Claim(.cask, "0.6.5.39")], expected: "current"),
        Row(name: "ExpressVPN", short: "14.4.0", build: "14.4.0",
            bundleID: "com.expressvpn.ExpressVPN", claims: [Claim(.cask, "14.4.0", build: "17595")], expected: "current"),
        Row(name: "Factory", short: "1.38.0", build: "17289",
            bundleID: "com.factory.app", claims: [Claim(.cask, "1.38.0")], expected: "current"),
        Row(name: "Figma", short: "126.13.7", build: nil,
            bundleID: "com.figma.Desktop", claims: [Claim(.cask, "126.13.7")], expected: "current"),
        Row(name: "Folx", short: "5.34", build: "14042",
            bundleID: "com.eltima.Folx5", claims: [Claim(.cask, "5.34")], expected: "current"),
        Row(name: "FreeMilk", short: "2.6.0", build: "1269",
            bundleID: "com.freemilk.app", claims: [Claim(.sparkle, "2.6.0", bundle: "1269")], expected: "current"),
        Row(name: "Ghostty", short: "1.4.0", build: "18457",
            bundleID: "com.mitchellh.ghostty", claims: [Claim(.cask, "1.4.0")], expected: "current"),
        Row(name: "Grammarly Desktop", short: "1.219.1", build: "1.219.1.1",
            bundleID: "com.grammarly.ProjectLlama", claims: [Claim(.cask, "1.219.1.1")], expected: "current"),
        Row(name: "Granola", short: "7.971.4", build: nil,
            bundleID: "com.granola.app", claims: [Claim(.cask, "7.971.4"), Claim(.unknown, "7.971.5")], expected: "current"),
        Row(name: "Grok Bot", short: "1.14.0", build: nil,
            bundleID: "com.xai.grok", claims: [Claim(.cask, "1.14.0")], expected: "current"),
        Row(name: "Hark", short: "0.1.29", build: nil,
            bundleID: "com.hark.app", claims: [Claim(.cask, "0.1.29")], expected: "current"),
        Row(name: "Hex Fiend", short: "2.18.1", build: "1728795549",
            bundleID: "com.ridiculousfish.HexFiend", claims: [Claim(.cask, "2.18.1"), Claim(.github, "2.18.1")], expected: "current"),
        Row(name: "Hopper Disassembler", short: "6.7.0-demo", build: "42.6320128",
            bundleID: "com.cryptic-apps.hopper-web-4", claims: [Claim(.cask, "6.7.0")], expected: "update"),
        Row(name: "IceHub", short: "1.0.0", build: "1",
            bundleID: "com.icehub.app", claims: [], expected: "unknown"),
        Row(name: "IDmelon Pairing Tool", short: "1.1.5", build: "6",
            bundleID: "com.idmelon.pairing", claims: [], expected: "unknown"),
        Row(name: "Kiro", short: "1.7.61", build: nil,
            bundleID: "com.kiro.app", claims: [Claim(.cask, "1.7.61")], expected: "current"),
        Row(name: "Linear", short: "1.32.10", build: nil,
            bundleID: "com.linear", claims: [Claim(.cask, "1.32.10")], expected: "current"),
        Row(name: "MacUpdater", short: "3.5.0", build: "17599",
            bundleID: "com.corecode.MacUpdater", claims: [Claim(.cask, "3.5.0")], expected: "current"),
        Row(name: "magpie", short: "0.1.7063", build: nil,
            bundleID: "com.yetone.magpie", claims: [Claim(.github, "0.1.7036")], expected: "current"),
        Row(name: "Merlin", short: "1.6.8", build: nil,
            bundleID: "com.merlin.app", claims: [Claim(.unknown, "1.6.8")], expected: "current"),
        Row(name: "Mloca", short: "1.0", build: "1",
            bundleID: "com.mloca.app", claims: [], expected: "unknown"),
        Row(name: "Muse", short: "18.2", build: "1143315753",
            bundleID: "com.muse.app", claims: [Claim(.sparkle, "18.2", bundle: "1143315753")], expected: "current"),
        Row(name: "Ollama", short: "0.40.25", build: nil,
            bundleID: "com.electron.ollama", claims: [Claim(.cask, "0.40.25")], expected: "current"),
        Row(name: "Orca", short: "1.4.316", build: nil,
            bundleID: "com.stablyai.orca", claims: [Claim(.unknown, "1.4.319")], expected: "update"),
        Row(name: "Parallels Desktop", short: "27.1.0", build: "58756",
            bundleID: "com.parallels.desktop.console", claims: [Claim(.cask, "27.1.0", build: "58756")], expected: "current"),
        Row(name: "PureMac", short: "3.6.0", build: "35",
            bundleID: "com.puremac.app", claims: [Claim(.cask, "3.5.0"), Claim(.github, "3.5.0")], expected: "current"),
        Row(name: "Rex", short: "1.0.2", build: "2496",
            bundleID: "com.superlogical.rex", claims: [Claim(.cask, "1.0.1"), Claim(.sparkle, "1.0.2", bundle: "2511")], expected: "update"),
        Row(name: "Safari", short: "27.4", build: "22626.2.3.11.1",
            bundleID: "com.apple.Safari", claims: [], expected: "unknown"),
        Row(name: "Signal Beta", short: "8.40.0-beta.4", build: "1",
            bundleID: "org.whispersystems.signal-desktop-beta", claims: [Claim(.cask, "8.40.0-beta.4"), Claim(.unknown, "8.39.3")], expected: "current"),
        Row(name: "Slack", short: "4.53.304", build: "453000304",
            bundleID: "com.tinyspeck.slackmacgap", claims: [Claim(.cask, "4.53.304")], expected: "current"),
        Row(name: "Spotify", short: "1.3.14.3042", build: nil,
            bundleID: "com.spotify.client", claims: [Claim(.cask, "1.3.14.3042")], expected: "current"),
        Row(name: "T3 Code (Nightly)", short: "0.1.18-nightly.20261221.6559", build: nil,
            bundleID: "com.t3code.nightly", claims: [Claim(.cask, "0.1.18-nightly.20261221.6559"), Claim(.unknown, "0.1.17")], expected: "current"),
        Row(name: "Tailscale", short: "1.106.7", build: "101.106.7",
            bundleID: "io.tailscale.ipn.macsys", claims: [Claim(.sparkle, "1.106.7", bundle: "101.106.7")], expected: "current"),
        Row(name: "Telegram", short: "7.5.4", build: nil,
            bundleID: "com.tdesktop.Telegram", claims: [Claim(.cask, "7.5.3")], expected: "current"),
        Row(name: "Tern", short: "1.0.2", build: nil,
            bundleID: "com.stencilhq.tern", claims: [Claim(.github, "1.0.1")], expected: "current"),
        Row(name: "TestFlight", short: "4.4.0", build: "692.1",
            bundleID: "com.apple.TestFlight", claims: [Claim(.mas, "4.4.0", bundle: "692.1")], expected: "current"),
        Row(name: "The Unarchiver", short: "4.3.9", build: "147",
            bundleID: "cx.c3.theunarchiver", claims: [Claim(.cask, "4.3.9")], expected: "current"),
        Row(name: "Updatest", short: "3.1.3", build: "20261215.1548",
            bundleID: "com.updatest.app", claims: [Claim(.sparkle, "3.1.3", bundle: "20261215.1548")], expected: "current"),
        Row(name: "Urban VPN", short: "2.5.2", build: "369",
            bundleID: "com.urbanvpn.app", claims: [Claim(.mas, "2.5.2", bundle: "369")], expected: "current"),
        Row(name: "VigilPC", short: "2.0.1", build: "1",
            bundleID: "com.vigilpc.app", claims: [Claim(.sparkle, "2.0.1", bundle: "1")], expected: "current"),
        Row(name: "Warp", short: "0.2026.12.16.08.18.00", build: nil,
            bundleID: "dev.warp.Warp-Stable", claims: [Claim(.cask, "0.2026.12.16.08.18.00")], expected: "current"),
        Row(name: "WhatsApp", short: "27.1.19", build: "1139994972",
            bundleID: "net.whatsapp.WhatsApp", claims: [Claim(.cask, "27.1.19")], expected: "current"),
        Row(name: "Windows App", short: "11.4.5", build: "3151",
            bundleID: "com.microsoft.rdc.macos", claims: [Claim(.mas, "11.4.5", bundle: "3151")], expected: "current"),
        Row(name: "Wispr Flow", short: "1.6.1898", build: nil,
            bundleID: "com.wisprflow.app", claims: [Claim(.cask, "1.6.1898")], expected: "current"),
        Row(name: "Xcode", short: "27.3", build: "25500.43.5",
            bundleID: "com.apple.dt.Xcode", claims: [], expected: "unknown"),
        Row(name: "ZCode", short: "4.2.1", build: "4.2.1.11467",
            bundleID: "com.zcode.app", claims: [Claim(.cask, "4.2.1")], expected: "current"),
    ]

    @Test func goldenInventoryHas65Rows() {
        #expect(Self.rows.count == 65)
    }

    @Test func goldenInventoryVerdictsMatchPolicy() {
        let oracle = VersionOracle()
        for row in Self.rows {
            let candidates = row.claims.map { claim in
                UpdateInfo(
                    source: claim.source,
                    newestShortVersion: claim.short,
                    newestBundleVersion: claim.bundle,
                    newestBuild: claim.build
                )
            }
            let resolved = oracle.resolve(
                candidates: candidates,
                installedShortVersion: row.short,
                installedBundleVersion: row.build,
                installedBundleIdentifier: row.bundleID
            )
            let verdict: String
            if resolved != nil {
                verdict = "update"
            } else if candidates.isEmpty {
                verdict = "unknown"
            } else {
                verdict = "current"
            }
            #expect(verdict == row.expected, "\(row.name): expected \(row.expected), got \(verdict)")
        }
    }

    @Test func goldenInventoryUnknownOnlyForNoSourceApps() {
        let oracle = VersionOracle()
        for row in Self.rows where row.expected == "unknown" {
            #expect(row.claims.isEmpty, "\(row.name) has claims but expected unknown")
            #expect(oracle.resolve(
                candidates: [],
                installedShortVersion: row.short,
                installedBundleVersion: row.build) == nil)
        }
    }
}
