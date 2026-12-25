import SwiftUI
import AppUpdaterCore

struct SettingsDiscoveryView: View {
    @EnvironmentObject private var appState: AppState
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "Discovery",
                subtitle: "Which sources AppUpdater checks and where it looks for apps",
                onClose: onClose)
            Form {
                Section("Update sources") {
                    Toggle("Include App Store apps", isOn: appState.prefBinding(\.enableMASUpdates))
                    Toggle("Check apps built with Electron for updates", isOn: appState.prefBinding(\.enableElectronUpdates))
                    Toggle("Check apps' GitHub releases for updates", isOn: appState.prefBinding(\.enableGitHubUpdates))
                    Text("GitHub releases are a best guess and GitHub may limit how often they are checked. Add a GitHub token in Advanced to raise the limit.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section("Homebrew") {
                    Toggle("Suggest adopting apps with Homebrew", isOn: appState.prefBinding(\.showBrewAdoption))
                    Toggle("Disable App Store adoption suggestions", isOn: appState.prefBinding(\.disableMASAdoption))
                    TextField("Custom brew path (optional)", text: appState.prefBinding(\.customBrewPath))
                        .textFieldStyle(.roundedBorder)
                    TextField("Custom mas path (optional)", text: appState.prefBinding(\.customMasPath))
                        .textFieldStyle(.roundedBorder)
                }

                Section("Scan locations") {
                    Text("AppUpdater scans /Applications and ~/Applications by default. Custom locations add to them.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open Scan Locations…") {
                        appState.requestSettingsSheet(.locations)
                    }
                }

                Section("Notices and filters") {
                    Toggle("Show no-update-source notice", isOn: appState.prefBinding(\.showsNoUpdateSourceNotice))
                    Toggle("Show ignored apps in All", isOn: appState.prefBinding(\.showIgnoredInAllFilter))
                    Toggle("Show skipped updates in All", isOn: appState.prefBinding(\.showSkippedInAllFilter))
                    if !appState.preferences.hiddenNoUpdateSourceNoticeApps.isEmpty {
                        HStack {
                            Text("Hidden notice apps: " + String(appState.preferences.hiddenNoUpdateSourceNoticeApps.count))
                                .font(.caption)
                            Spacer()
                            Button("Show Again") {
                                appState.preferences.hiddenNoUpdateSourceNoticeApps = []
                                appState.persistPreferences()
                            }
                            .controlSize(.small)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            SettingsPaneFooter(onClose: onClose)
        }
        .frame(minWidth: 560, minHeight: 520)
    }
}
