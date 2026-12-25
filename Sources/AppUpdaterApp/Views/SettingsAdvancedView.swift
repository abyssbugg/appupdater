import SwiftUI
import AppKit
import AppUpdaterCore

struct SettingsAdvancedView: View {
    @EnvironmentObject private var appState: AppState
    let onClose: () -> Void
    @State private var githubToken = ""
    @State private var diagnosticsCopied = false
    @State private var diagnosticsCrashCount: Int?
    @State private var migrationCheckNote: String?
    @State private var environmentStatus: EnvironmentStatus?

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "Advanced",
                subtitle: "Caches, logs, GitHub token, proxy, and diagnostics",
                onClose: onClose)
            Form {
                Section("Homebrew and caches") {
                    Stepper("Brew check interval: " + String(appState.preferences.brewCheckIntervalMinutes) + " min",
                            value: appState.prefBinding(\.brewCheckIntervalMinutes), in: 15...1440, step: 15)
                    Stepper("Cache validity: " + String(appState.preferences.cacheValidityMinutes) + " min",
                            value: appState.prefBinding(\.cacheValidityMinutes), in: 5...1440, step: 5)
                    Toggle("Show brew output", isOn: appState.prefBinding(\.showBrewOutput))
                    Toggle("Show only leaves", isOn: appState.prefBinding(\.showOnlyLeaves))
                    Button("Open Proxy Settings…") { appState.requestSettingsSheet(.proxy) }
                }

                Section("Environment") {
                    if let environment = environmentStatus {
                        LabeledContent("Homebrew", value: environment.hasHomebrew ? "Installed" : "Not installed")
                        LabeledContent("Network", value: environment.hasNetwork ? "Reachable" : "Offline")
                        LabeledContent("mas CLI", value: environment.hasMASCLI
                            ? (environment.masVersion.map { "Version " + $0 } ?? "Installed")
                            : "Not installed")
                        if environment.hasMASCLI {
                            LabeledContent("mas password", value: environment.masRequiresSudo ? "Required" : "Not required")
                            LabeledContent("mas status", value: environment.masIsOutdated ? "Outdated (requires 4.0+)" : "Current")
                        }
                        LabeledContent("Microsoft AutoUpdate", value: environment.hasMicrosoftAutoUpdate ? "Installed" : "Not installed")
                        LabeledContent("Default browser", value: environment.defaultBrowserName ?? "Unknown")
                    } else {
                        Text("Probing environment…").font(.caption).foregroundStyle(.secondary)
                    }
                }

                Section("Console and logs") {
                    Stepper("Max log entries: " + String(appState.preferences.maxLogEntries),
                            value: appState.prefBinding(\.maxLogEntries), in: 100...20000, step: 100)
                        .onChange(of: appState.preferences.maxLogEntries) { _, value in
                            appState.consoleLog.setMaxEntries(value)
                        }
                    HStack {
                        Button("Open Console") { appState.showConsole = true }
                        Button("Open Logs Folder") { appState.openLogsFolder() }
                    }
                }

                Section("GitHub token") {
                    Text("Optional. Updatest reads releases from GitHub's pages first and asks GitHub's API only when it can't. A token raises the API limit from 60 to 5,000 requests per hour. It is stored in your Keychain.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    HStack {
                        SecureField("Fine-grained GitHub token", text: $githubToken)
                            .textFieldStyle(.roundedBorder)
                        Button("Save") {
                            let token = githubToken
                            githubToken = ""
                            Task { await appState.saveGitHubToken(token) }
                        }
                        Button("Remove") {
                            Task { await appState.deleteGitHubToken() }
                        }
                        .disabled(!appState.hasGitHubToken)
                    }
                    Text(appState.hasGitHubToken ? "A GitHub token is stored in Keychain." : "No GitHub token stored.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let status = appState.githubTokenStatus {
                        Text(status).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }

                Section("Diagnostics") {
                    if let note = appState.settingsMigrationNote {
                        Text("Settings migration: " + note).font(.caption).foregroundStyle(.secondary)
                    }
                    HStack {
                        Button(diagnosticsCopied ? "Copied" : "Copy Diagnostics") { copyDiagnostics() }
                        Button("Check Settings Migration") { runMigrationCheck() }
                    }
                    if let count = diagnosticsCrashCount {
                        Text(count == 0
                             ? "Crash reports: none found in ~/Library/Logs/DiagnosticReports."
                             : "Crash reports: " + String(count) + " AppUpdater report(s) found (filenames only).")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if let note = migrationCheckNote {
                        Text(note).font(.caption2).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }

                Section("Reset") {
                    Button("Reset Preferences to Defaults", role: .destructive) {
                        appState.resetPreferences()
                    }
                    Button("Clear Community Cache") {
                        try? FileManager.default.removeItem(at: appState.communityCache.fileURL)
                        appState.lastActionMessage = "Community cache cleared."
                    }
                }
            }
            .formStyle(.grouped)
            SettingsPaneFooter(onClose: onClose)
        }
        .frame(minWidth: 580, minHeight: 600)
        .task {
            environmentStatus = await EnvironmentProbe.live.probe(
                customMasPath: appState.preferences.customMasPath)
        }
    }

    private func copyDiagnostics() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let report = DiagnosticsCollector.collect(
            appSupportDirectory: appState.appSupportDirectory,
            appVersion: version)
        guard let json = try? DiagnosticsCollector.jsonString(report) else { return }
        appState.copyToPasteboard(json)
        diagnosticsCopied = true
        diagnosticsCrashCount = report.crashReportFiles.count
    }

    private func runMigrationCheck() {
        do {
            let outcome = try SettingsMigrationService(
                directory: appState.appSupportDirectory).runIfNeeded()
            switch outcome {
            case .freshEnvelope:
                migrationCheckNote = "Fresh settings envelope stamped at schema v" + String(SettingsMigrationService.currentSchemaVersion) + "."
            case .alreadyCurrent:
                migrationCheckNote = "Settings schema is current (v" + String(SettingsMigrationService.currentSchemaVersion) + ")."
            case .migrated(let from, let to):
                migrationCheckNote = "Settings migrated from schema v" + String(from) + " to v" + String(to) + "."
            }
        } catch {
            migrationCheckNote = "Migration check failed: " + String(describing: error)
        }
    }
}
