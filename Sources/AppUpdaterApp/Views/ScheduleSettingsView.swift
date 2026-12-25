import SwiftUI
import AppUpdaterCore

/// The schedule pane (window sheet): the SchedulePolicy editor + honest
/// current-state lines. Apply clamps → persists → restarts the engine
/// stream (policy is fixed per stream — the engine's own contract).
struct ScheduleSettingsView: View {
    let onClose: () -> Void
    @EnvironmentObject private var appState: AppState

    @State private var draftMinutes = 240
    @State private var draftPauseChecksOnBattery = false
    @State private var draftCatchUp = true
    @State private var draftDeferOffline = false
    @State private var draftWindowEnabled = false
    @State private var draftWindowStart = ScheduleSettingsView.date(minutes: 9 * 60)
    @State private var draftWindowEnd = ScheduleSettingsView.date(minutes: 17 * 60)

    /// Picker choices keep the interval floor (15 min) and the explicit
    /// off state (0) honest — no value the engine would silently rewrite.
    static let minuteChoices: [(minutes: Int, label: String)] = [
        (0, "Off"),
        (15, "Every 15 minutes"),
        (30, "Every 30 minutes"),
        (60, "Hourly"),
        (120, "Every 2 hours"),
        (240, "Every 4 hours"),
        (480, "Every 8 hours"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            Form {
                Section("Automatic Checking") {
                    Picker("Interval", selection: $draftMinutes) {
                        ForEach(Self.minuteChoices, id: \.minutes) { choice in
                            Text(choice.label).tag(choice.minutes)
                        }
                    }
                    Toggle("Pause scheduled checks while on battery power", isOn: $draftPauseChecksOnBattery)
                    Toggle("Catch up a missed check on wake", isOn: $draftCatchUp)
                    Toggle("Defer checks while offline", isOn: $draftDeferOffline)
                    Toggle("Only check during an active window", isOn: $draftWindowEnabled)
                    if draftWindowEnabled {
                        DatePicker("Start", selection: $draftWindowStart, displayedComponents: .hourAndMinute)
                        DatePicker("End", selection: $draftWindowEnd, displayedComponents: .hourAndMinute)
                        if !windowIsValid {
                            Text("End must be after start — an invalid window is treated as no restriction.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                Section("Notifications") {
                    Toggle("Notify about newly discovered updates", isOn: Binding(
                        get: { appState.notificationsEnabled },
                        set: { appState.setNotificationsEnabled($0) }))
                    if let state = appState.notificationsState {
                        Label(state, systemImage: "bell.slash")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .textSelection(.enabled)
                    }
                    Text("When exactly one app newly pends, its notification carries actions: "
                        + "Open AppUpdater and Update (runs the verified update "
                        + "chain in-app; a .pkg update stages a command you run instead). "
                        + "Other fires stay quiet summaries.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Section("Display") {
                    Picker("Display mode", selection: Binding(
                        get: { appState.displaySettings.mode },
                        set: { appState.setDisplayMode($0) })) {
                        ForEach(DisplayMode.allCases, id: \.self) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    Text("Changes apply immediately. The Dock icon carries the pending-updates badge; "
                        + "the menu bar extra shows the pending count and quick actions.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let failure = appState.displayError {
                        Label(failure, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }

                Section("Current state") {
                    ForEach(appState.menuData.scheduleSection, id: \.self) { line in
                        Label {
                            Text(line).font(.callout)
                        } icon: {
                            Image(systemName: "clock").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if let failure = appState.scheduleError {
                        Label(failure, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                    if let note = appState.settingsMigrationNote {
                        Label(note, systemImage: "arrow.triangle.2.circlepath")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .textSelection(.enabled)
                    }
                }

                Section {
                    Text("Automatic checks surface updates; AppUpdater never auto-applies unless you "
                        + "explicitly enable Auto-Apply for an app (Settings → Auto-Apply…; user-space "
                        + "updates only, PKG never auto-applied). Scheduled checks notify only about "
                        + "newly pending apps; the first check after launch sets a quiet baseline.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)

            Divider()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onClose() }
                Button("Apply") {
                    Task {
                        await appState.applyPolicy(
                            SchedulePolicy(
                                intervalMinutes: draftMinutes,
                                skipOnBattery: appState.schedule.policy.skipOnBattery,
                                pauseChecksOnBattery: draftPauseChecksOnBattery,
                                onWakeCatchUp: draftCatchUp,
                                deferWhenOffline: draftDeferOffline,
                                activeWindowStartMinute: draftWindowEnabled ? startMinutes : nil,
                                activeWindowEndMinute: draftWindowEnabled ? endMinutes : nil,
                                cadence: nil,
                                timeOfDayMinutes: nil))
                    }
                    onClose()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!windowIsValid)
            }
            .padding(12)
        }
        .frame(width: 440)
        .onAppear(perform: loadDraft)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.badge.checkmark")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text("Schedule & Notifications").font(.headline)
                Text("How often AppUpdater looks for updates on its own")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
    }

    /// Snaps the loaded interval onto the picker honestly: an off-policy
    /// value maps to Off (≤ 0); an arbitrary ≥ 15 value snaps to the
    /// nearest choice (the APPLY path clamps again, so no silent rewrite).
    private func loadDraft() {
        let policy = appState.schedule.policy
        let loaded = policy.intervalMinutes
        if loaded <= 0 {
            draftMinutes = 0
        } else if let exact = Self.minuteChoices.first(where: { $0.minutes == loaded }) {
            draftMinutes = exact.minutes
        } else {
            draftMinutes = Self.minuteChoices
                .dropFirst()   // exclude the "Off" row from nearest-matching
                .min(by: { abs($0.minutes - loaded) < abs($1.minutes - loaded) })?
                .minutes ?? 240
        }
        draftPauseChecksOnBattery = policy.pauseChecksOnBattery
        draftCatchUp = policy.onWakeCatchUp
        draftDeferOffline = policy.deferWhenOffline
        if let start = policy.activeWindowStartMinute,
           let end = policy.activeWindowEndMinute,
           (0...1_439).contains(start), (0...1_439).contains(end), start < end {
            draftWindowEnabled = true
            draftWindowStart = Self.date(minutes: start)
            draftWindowEnd = Self.date(minutes: end)
        } else {
            draftWindowEnabled = false
            draftWindowStart = Self.date(minutes: 9 * 60)
            draftWindowEnd = Self.date(minutes: 17 * 60)
        }
    }

    private var startMinutes: Int { Self.minutes(from: draftWindowStart) }
    private var endMinutes: Int { Self.minutes(from: draftWindowEnd) }
    private var windowIsValid: Bool {
        !draftWindowEnabled || startMinutes < endMinutes
    }

    static func date(minutes: Int) -> Date {
        var components = DateComponents()
        components.hour = minutes / 60
        components.minute = minutes % 60
        return Calendar.current.date(from: components) ?? Date()
    }

    static func minutes(from date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }
}
