import SwiftUI
import AppUpdaterCore

struct SettingsGeneralView: View {
    @EnvironmentObject private var appState: AppState
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "General",
                subtitle: "Appearance, launch behavior, list display, and automatic checks",
                onClose: onClose)
            Form {
                Section("Appearance") {
                    Picker("Appearance", selection: appState.prefBinding(\.appearance)) {
                        ForEach(AppAppearance.allCases, id: \.self) { choice in
                            Text(choice.title).tag(choice)
                        }
                    }
                    .onChange(of: appState.preferences.appearance) { _, _ in
                        appState.applyAppearance()
                    }
                    Picker("List layout", selection: appState.prefBinding(\.listLayout)) {
                        ForEach(AppListLayoutMode.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    Toggle("Compact list rows", isOn: appState.prefBinding(\.compactListMode))
                    Toggle("Show number of updates in the Dock", isOn: appState.prefBinding(\.showDockBadge))
                }

                Section("Launch") {
                    Toggle("Open at login", isOn: Binding(
                        get: { appState.preferences.launchAtLogin },
                        set: { enabled in Task { await appState.setLaunchAtLogin(enabled) } }))
                    Text("Launch at login status: " + appState.launchAtLoginStatus.rawValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle("Check for updates when AppUpdater opens", isOn: appState.prefBinding(\.autoCheckOnOpen))
                    Toggle("Check for updates when you refresh", isOn: appState.prefBinding(\.autoCheckOnRefresh))
                }

                Section("List and detail") {
                    Toggle("Show release notes in the list", isOn: appState.prefBinding(\.showsListReleaseNotes))
                    Toggle("Show notes for all apps", isOn: appState.prefBinding(\.showNotes))
                    Toggle("Show security information", isOn: appState.prefBinding(\.showSecurityInfo))
                    Toggle("Show security details", isOn: appState.prefBinding(\.showsSecurityDetails))
                    Toggle("Show compatible badge", isOn: appState.prefBinding(\.showCompatibleBadge))
                }

                Section("Discovery filters") {
                    Toggle("Show unverified updates", isOn: appState.prefBinding(\.showUnverifiedUpdates))
                    Toggle("Show updates for other macOS versions", isOn: appState.prefBinding(\.showIncompatibleOSUpdates))
                    Toggle("Show Homebrew pre-releases", isOn: appState.prefBinding(\.showHomebrewPreReleaseUpdates))
                    Toggle("Show all Sparkle updates", isOn: appState.prefBinding(\.showAllSparkleUpdates))
                    Toggle("Show beta and pre-release updates", isOn: appState.prefBinding(\.showBetaUpdates))
                    Toggle("Show less-verified community updates", isOn: appState.prefBinding(\.showLessVerifiedUpdates))
                    Toggle("Include community updates in badge count", isOn: appState.prefBinding(\.includesAPIUpdatesInBadgeCount))
                    Toggle("Show community pre-releases", isOn: appState.prefBinding(\.showAPIPreReleaseUpdates))
                    Toggle("Show low-confidence community updates", isOn: appState.prefBinding(\.showLowConfidenceAPIUpdates))
                }

                Section("Automatic checks") {
                    Picker("Check for updates", selection: appState.prefBinding(\.autoRefreshCadence)) {
                        ForEach(AppRefreshCadence.allCases, id: \.self) { cadence in
                            Text(cadence.title).tag(cadence)
                        }
                    }
                    .onChange(of: appState.preferences.autoRefreshCadence) { _, _ in
                        Task { await appState.applyAutoRefreshSchedule() }
                    }
                    if appState.preferences.autoRefreshCadence != .manual {
                        DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                            .onChange(of: appState.preferences.autoRefreshTimeMinutes) { _, _ in
                                Task { await appState.applyAutoRefreshSchedule() }
                            }
                        Stepper(
                            "Interval: " + String(appState.preferences.autoRefreshIntervalMinutes) + " minutes",
                            value: appState.prefBinding(\.autoRefreshIntervalMinutes),
                            in: 15...1440,
                            step: 15)
                        Button("Apply Interval to Schedule") {
                            Task {
                                let policy = appState.schedule.policy
                                await appState.applyPolicy(SchedulePolicy(
                                    intervalMinutes: appState.preferences.autoRefreshIntervalMinutes,
                                    skipOnBattery: policy.skipOnBattery,
                                    pauseChecksOnBattery: policy.pauseChecksOnBattery,
                                    onWakeCatchUp: policy.onWakeCatchUp,
                                    deferWhenOffline: policy.deferWhenOffline,
                                    activeWindowStartMinute: policy.activeWindowStartMinute,
                                    activeWindowEndMinute: policy.activeWindowEndMinute))
                            }
                        }
                        .controlSize(.small)
                    }
                    Text("AppUpdater checks when it opens and when you refresh. The scheduled engine remains the only automatic check path.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section("Tools") {
                    HStack {
                        Button("Open Console") { appState.showConsole = true }
                        Button("Show Welcome Tour") { appState.showWelcomeTourNow() }
                        Button("Reset to Defaults") {
                            appState.resetPreferences()
                            Task { await appState.applyAutoRefreshSchedule() }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            SettingsPaneFooter(onClose: onClose)
        }
        .frame(minWidth: 560, minHeight: 560)
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                var components = DateComponents()
                components.hour = appState.preferences.autoRefreshTimeMinutes / 60
                components.minute = appState.preferences.autoRefreshTimeMinutes % 60
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                appState.preferences.autoRefreshTimeMinutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
                appState.persistPreferences()
            })
    }
}
