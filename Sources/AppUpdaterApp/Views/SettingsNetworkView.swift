import SwiftUI
import AppUpdaterCore

struct SettingsNetworkView: View {
    @EnvironmentObject private var appState: AppState
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "Network",
                subtitle: "Optional serverless community version reports",
                onClose: onClose)
            Form {
                Section("Community version feed") {
                    Text("Updatest Network is a proprietary paid service. AppUpdater uses an optional serverless "
                         + "community feed instead: point it at any public HTTPS JSON feed you trust, or leave it "
                         + "empty. No proprietary data is copied and no owner server is required.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Community feed URL (HTTPS)", text: appState.prefBinding(\.communityFeedURL))
                        .textFieldStyle(.roundedBorder)
                    Text("The feed schema is a JSON object with schemaVersion 1 and an apps array of {bundleIdentifier, latestVersion, build, releaseNotes, downloadURL, confidence, deviceCount, percentage}.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section("Anonymous sharing") {
                    Toggle("Share anonymous app versions", isOn: appState.prefBinding(\.communityShareEnabled))
                    TextField("Sharing endpoint URL (HTTPS)", text: appState.prefBinding(\.communityShareEndpoint))
                        .textFieldStyle(.roundedBorder)
                    Button("Share Anonymous Versions Now") {
                        Task { await appState.shareCommunityVersions() }
                    }
                    .disabled(appState.communityShareInFlight)
                    if let status = appState.communityShareStatus {
                        Text(status).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    Text("Sharing sends only bundle identifiers, versions, build numbers, macOS version, and architecture. No license key, email, or user identifier is sent.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section("Cache") {
                    if let cached = appState.communityCache.load() {
                        Text("Cached feed: " + String(cached.apps.count) + " app report(s)")
                            .font(.caption)
                        Button("Clear Community Cache") {
                            try? FileManager.default.removeItem(at: appState.communityCache.fileURL)
                            appState.lastActionMessage = "Community cache cleared."
                        }
                    } else {
                        Text("No cached community feed.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            SettingsPaneFooter(onClose: onClose)
        }
        .frame(minWidth: 560, minHeight: 520)
    }
}
