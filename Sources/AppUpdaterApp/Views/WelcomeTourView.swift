// WelcomeTourView.swift — multi-page onboarding (Updatest parity):
// Welcome / Homebrew / Network / Permissions / Ready. HONEST COPY ONLY.

import SwiftUI

struct WelcomeTourView: View {
    let onGetStarted: () -> Void
    var onOpenAppManagement: (() -> Void)?
    var onMarkAppManagementEnabled: (() -> Void)?
    @State private var page = 0

    private let pageCount = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            Divider()
            Group {
                switch page {
                case 0: welcomePage
                case 1: homebrewPage
                case 2: networkPage
                case 3: permissionsPage
                default: readyPage
                }
            }
            .frame(minHeight: 230, alignment: .topLeading)
            Spacer(minLength: 4)
            HStack {
                if page > 0 {
                    Button("Back") { page -= 1 }
                }
                Spacer()
                Text(String(page + 1) + " of " + String(pageCount))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if page < pageCount - 1 {
                    Button("Next") { page += 1 }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Get Started") { onGetStarted() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(26)
        .frame(width: 520)
    }

    private var header: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [.orange, .pink],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .frame(width: 46, height: 46)
                .overlay {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text("Welcome to AppUpdater")
                    .font(.title2.weight(.bold))
                Text("Update checks you can trust — installs you control.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private var welcomePage: some View {
        VStack(alignment: .leading, spacing: 12) {
            section(
                icon: "arrow.triangle.2.circlepath", tint: .accentColor,
                title: "What AppUpdater does",
                body: "It scans your installed apps and checks public sources — Homebrew casks, each app's "
                    + "own Sparkle feed, the Mac App Store, GitHub releases, Electron feeds, and vendor APIs — "
                    + "then reports, honestly, which apps have a newer version. Apps it cannot verify are "
                    + "labeled unknown, never guessed.")
            section(
                icon: "hand.tap", tint: .orange,
                title: "Nothing updates by itself",
                body: "Updates are click-driven: Update… downloads, verifies (HTTPS + SHA-256/EdDSA), backs up "
                    + "and replaces the app. A .pkg update instead stages a command you run yourself. Automatic "
                    + "updating exists but is strictly opt-in per app, and off by default.")
        }
    }

    private var homebrewPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            section(
                icon: "shippingbox", tint: .brown,
                title: "Homebrew packages",
                body: "The Packages tab reads installed formulae and casks with brew info --json=v2, shows "
                    + "outdated, pinned, deprecated, disabled, and dependency packages, and runs update, "
                    + "reinstall, pin, adopt, sync, repair, cleanup, doctor, and Brewfile export only when you click.")
            section(
                icon: "gearshape.2", tint: .secondary,
                title: "System items",
                body: "The System tab reports macOS Software Update, Homebrew self-update, Command Line Tools, "
                    + "and Rosetta. macOS updates are staged as sudo softwareupdate commands you run yourself.")
        }
    }

    private var networkPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            section(
                icon: "dot.radiowaves.left.and.right", tint: .blue,
                title: "Optional community feed",
                body: "Updatest Network is a proprietary paid service. AppUpdater uses an optional serverless "
                    + "community feed instead: point it at any public HTTPS JSON feed you trust, or leave it "
                    + "empty. No proprietary data is copied and no owner server is required.")
            section(
                icon: "lock.shield", tint: .green,
                title: "Anonymous sharing",
                body: "If you turn on anonymous sharing, AppUpdater sends only bundle identifiers, versions, "
                    + "build numbers, macOS version, and architecture. No license key, email, or user identifier.")
        }
    }

    private var permissionsPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            section(
                icon: "checkmark.shield", tint: .green,
                title: "App Management permission",
                body: "macOS does not tell apps whether App Management is allowed. If an update needs it, open "
                    + "System Settings → Privacy & Security → App Management, add AppUpdater, then mark the "
                    + "checkbox in Settings → Installation.")
            HStack(spacing: 8) {
                Button("Open App Management Settings") { onOpenAppManagement?() }
                Button("I've Enabled It") { onMarkAppManagementEnabled?() }
            }
            .controlSize(.small)
            section(
                icon: "touchid", tint: .purple,
                title: "Touch ID for sudo",
                body: "Homebrew updates that need your administrator password can use Touch ID instead. "
                    + "AppUpdater stages the exact command; you run it in Terminal and macOS asks for your password.")
            section(
                icon: "key", tint: .secondary,
                title: "GitHub token (optional)",
                body: "A fine-grained GitHub token raises the API limit from 60 to 5,000 requests per hour. "
                    + "It is stored in your Keychain and never written to disk in plain text.")
        }
    }

    private var readyPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            section(
                icon: "sparkles", tint: .accentColor,
                title: "You're ready",
                body: "Settings → General, Discovery, Installation, Ignored, Network, Advanced, and About cover "
                    + "the rest. The Console shows what AppUpdater did, and Diagnostics copies a local snapshot "
                    + "with no secrets.")
            section(
                icon: "checkmark.shield", tint: .green,
                title: "First launch on macOS",
                body: "This build is ad-hoc signed and not notarized, so Gatekeeper may ask you to confirm "
                    + "opening it once (right-click → Open, or System Settings → Privacy & Security).")
        }
    }

    private func section(icon: String, tint: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(body)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}
