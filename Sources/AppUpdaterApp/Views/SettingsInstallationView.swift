import SwiftUI
import AppUpdaterCore

struct SettingsInstallationView: View {
    @EnvironmentObject private var appState: AppState
    let onClose: () -> Void
    @State private var showAppManagementPrompt = false

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "Installation",
                subtitle: "How AppUpdater installs updates and asks for permission",
                onClose: onClose)
            Form {
                Section("Install behavior") {
                    Toggle("Enable in-app updates", isOn: appState.prefBinding(\.enableInAppUpdates))
                    Toggle("Use brew upgrade --force", isOn: appState.prefBinding(\.useBrewForceUpgrade))
                    Toggle("Show App Store options for Terminal", isOn: appState.prefBinding(\.showAppStoreOptionsForTerminal))
                    Text("Adds options to update App Store apps in Terminal with mas, one app at a time. "
                        + "Update All leaves them out. With terminal alerts suppressed, AppUpdater opens "
                        + "Terminal and runs the command directly; otherwise you choose Run in Terminal or Copy Command.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Picker("Default terminal", selection: appState.prefBinding(\.defaultTerminalBundleID)) {
                        Text("Terminal").tag("com.apple.Terminal")
                        Text("iTerm2").tag("com.googlecode.iterm2")
                        Text("Ghostty").tag("com.mitchellh.ghostty")
                    }
                }

                Section("App Management permission") {
                    Toggle("I have enabled App Management for AppUpdater", isOn: Binding(
                        get: { appState.preferences.hasAppManagementPermission },
                        set: { newValue in
                            if newValue {
                                showAppManagementPrompt = true
                            } else {
                                appState.preferences.hasAppManagementPermission = false
                                appState.persistPreferences()
                            }
                        }))
                    Text("macOS does not tell apps whether App Management is allowed. Open System Settings, add AppUpdater under Privacy & Security → App Management, then check this box.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Button("Open App Management Settings") {
                        appState.openAppManagementSettings()
                    }
                }

                Section("Touch ID for sudo") {
                    HStack {
                        Text("Status: " + appState.sudoTouchIDStatus.title)
                        Spacer()
                        Button("Refresh") { Task { await appState.refreshSudoTouchIDStatus() } }
                            .controlSize(.small)
                    }
                    Text("Homebrew updates that need your administrator password can use Touch ID instead. AppUpdater stages the exact command; you run it in Terminal and macOS asks for your password.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Copy Enable Command") { appState.copySudoTouchIDCommand(enable: true) }
                        Button("Copy Disable Command") { appState.copySudoTouchIDCommand(enable: false) }
                    }
                    if let message = appState.sudoTouchIDMessage {
                        Text(message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }

                Section("Alerts") {
                    Toggle("Suppress terminal confirmation alerts", isOn: appState.prefBinding(\.suppressTerminalAlert))
                    Toggle("Suppress manual adoption alerts", isOn: appState.prefBinding(\.suppressManualAdoptionAlert))
                    Toggle("Suppress manual source alerts", isOn: appState.prefBinding(\.suppressManualSourceAlert))
                    Toggle("Suppress manual source removal alerts", isOn: appState.prefBinding(\.suppressManualSourceRemovalAlert))
                    Toggle("Suppress Update All confirmation", isOn: appState.prefBinding(\.suppressUpdateAllAlert))
                    Toggle("Suppress open apps alert", isOn: appState.prefBinding(\.suppressOpenAppsAlert))
                    Toggle("Suppress single open app alert", isOn: appState.prefBinding(\.suppressSingleOpenAppAlert))
                }
            }
            .formStyle(.grouped)
            SettingsPaneFooter(onClose: onClose)
        }
        .frame(minWidth: 560, minHeight: 560)
        .confirmationDialog(
            "Enable App Management?",
            isPresented: $showAppManagementPrompt,
            titleVisibility: .visible
        ) {
            Button("Open System Settings") {
                appState.openAppManagementSettings()
                appState.preferences.hasAppManagementPermission = true
                appState.persistPreferences()
            }
            Button("I've Already Enabled It") {
                appState.preferences.hasAppManagementPermission = true
                appState.persistPreferences()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Before turning this on, make sure AppUpdater is enabled for App Management in System Settings → Privacy & Security → App Management. Enabling this without granting the macOS permission will cause issues.")
        }
    }
}
