import SwiftUI
import AppKit
import AppUpdaterCore

// MARK: - Release notes URL loader

struct ReleaseNotesURLView: View {
    let url: URL
    @State private var content: ReleaseNotesContent?
    @State private var isLoading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let content {
                switch content {
                case .html(let html):
                    ReleaseNotesWebView(html: html)
                        .frame(minHeight: 160, maxHeight: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                case .text(let text):
                    Text(text)
                        .font(.system(size: 12))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .none(let reason):
                    if let reason {
                        Text(reason).font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled)
                    } else {
                        Text("No Release Notes Available").font(.system(size: 12, weight: .medium))
                    }
                    Link("Open Release Notes", destination: url).font(.system(size: 11))
                }
            } else {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView().controlSize(.small)
                        Text("Loading release notes…").font(.system(size: 12)).foregroundStyle(.secondary)
                    } else {
                        Button("Load Release Notes") { Task { await load() } }
                        Link("Open Release Notes", destination: url).font(.system(size: 11))
                    }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        content = await ReleaseNotesResolver().resolve(notes: nil, releaseNotesURL: url)
        isLoading = false
    }
}

// MARK: - MAS to Homebrew adoption

struct AdoptSection: View {
    let row: AppRow
    @EnvironmentObject private var appState: AppState
    @State private var forceAdopt = false
    @State private var confirmForceAdopt = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Force replacement when versions differ (override warning)", isOn: $forceAdopt)
                .toggleStyle(.checkbox)
                .font(.system(size: 11))
                .help("Overrides the version-mismatch gate; the staged command carries a force-override warning receipt")
            Button {
                if forceAdopt {
                    confirmForceAdopt = true
                } else {
                    Task { await appState.requestAdopt(bundleID: row.app.bundleIdentifier, force: false) }
                }
            } label: {
                Label(
                    appState.adoptInFlightBundleID == row.app.bundleIdentifier
                        ? "Deciding…"
                        : (forceAdopt ? "Force adopt as Homebrew cask…" : "Adopt as Homebrew cask…"),
                    systemImage: "shippingbox")
            }
            .disabled(appState.adoptInFlightBundleID != nil)
            .accessibilityLabel("Adopt as Homebrew cask")
            .help(
                "Decides whether this App Store install can be adopted by a Homebrew cask. "
                    + "AppUpdater stages the brew command — you run it.")
            .alert("Force adopt this App Store app?", isPresented: $confirmForceAdopt) {
                Button("Stage Force Command", role: .destructive) {
                    Task { await appState.requestAdopt(bundleID: row.app.bundleIdentifier, force: true) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Force adoption replaces the App Store build with the Homebrew (vendor) build even when versions differ. The App Store purchase/license does not transfer. AppUpdater only stages the command — you run it.")
            }

            if appState.lastAdoptDecisionBundleID == row.app.bundleIdentifier {
                if let flowError = appState.lastAdoptError {
                    Text(flowError)
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
                if let decision = appState.lastAdoptDecision {
                    if let reason = decision.refusalReason {
                        Text("Adoption refused: " + reason)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    } else if let command = decision.stagedCommand {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(decision.warnings, id: \.self) { warning in
                                Text(warning)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.orange)
                            }
                            Text(command)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                            Text("Copied to the clipboard — run it in Terminal. AppUpdater never executes brew.")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}
