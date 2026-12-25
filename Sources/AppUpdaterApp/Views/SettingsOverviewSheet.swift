import SwiftUI
import AppKit
import AppUpdaterCore

/// Settings chooser opened from the menu bar's "Settings…" action (T15 /
/// IR-23). Lists every settings area and exposes the install-behavior opt-ins
/// (relaunch + opt-in force quit) in one place.
struct SettingsOverviewSheet: View {
    @EnvironmentObject private var appState: AppState
    let onSelect: (SettingsSheet) -> Void
    let onClose: () -> Void
    @State private var diagnosticsCopied = false
    @State private var diagnosticsCrashCount: Int?
    @State private var migrationCheckNote: String?

    private var areas: [SettingsSheet] {
        SettingsSheet.allCases.filter { $0 != .settings }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Settings")
                    .font(.title2.weight(.semibold))
                Spacer()
                Button("Done") { onClose() }
                    .keyboardShortcut(.cancelAction)
            }
            Text("Choose a settings area:")
                .font(.callout)
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 8)], spacing: 8) {
                ForEach(areas) { which in
                    Button {
                        onSelect(which)
                    } label: {
                        HStack {
                            Text(which.title)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 6)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(which.title)
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text("Install behavior")
                    .font(.headline)
                Toggle("Relaunch app after update", isOn: Binding(
                    get: { appState.relaunchAfterInstall },
                    set: { appState.relaunchAfterInstall = $0 }))
                Toggle("Force quit if needed (opt-in)", isOn: Binding(
                    get: { appState.forceQuitRunningApps },
                    set: { appState.forceQuitRunningApps = $0 }))
                Text("Force quit is only used after AppleScript quit and graceful terminate both time out.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text("Diagnostics")
                    .font(.headline)
                if let note = appState.settingsMigrationNote {
                    Text("Settings migration: \(note)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button(diagnosticsCopied ? "Copied" : "Copy Diagnostics") {
                        copyDiagnostics()
                    }
                    Text("Local snapshot only — version, OS, file-presence booleans, scan roots, crash-report filenames. No secrets or personal data.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                if let count = diagnosticsCrashCount {
                    Text(count == 0
                         ? "Crash reports: none found in ~/Library/Logs/DiagnosticReports."
                         : "Crash reports: \(count) AppUpdater report(s) found (filenames only, contents never read).")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button("Check Settings Migration") { runMigrationCheck() }
                    if let note = migrationCheckNote {
                        Text(note)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 520, minHeight: 460)
    }

    private func copyDiagnostics() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let report = DiagnosticsCollector.collect(
            appSupportDirectory: appState.appSupportDirectory,
            appVersion: version)
        guard let json = try? DiagnosticsCollector.jsonString(report) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(json, forType: .string)
        diagnosticsCopied = true
        diagnosticsCrashCount = report.crashReportFiles.count
    }

    private func runMigrationCheck() {
        do {
            let outcome = try SettingsMigrationService(
                directory: appState.appSupportDirectory).runIfNeeded()
            switch outcome {
            case .freshEnvelope:
                migrationCheckNote = "Fresh settings envelope stamped at schema v\(SettingsMigrationService.currentSchemaVersion)."
            case .alreadyCurrent:
                migrationCheckNote = "Settings schema is current (v\(SettingsMigrationService.currentSchemaVersion))."
            case .migrated(let from, let to):
                migrationCheckNote = "Settings migrated from schema v\(from) to v\(to)."
            }
        } catch {
            migrationCheckNote = "Migration check failed: \(error)"
        }
    }
}
