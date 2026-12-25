import SwiftUI
import AppUpdaterCore

/// Decision-14 auto-apply consent surface: global master switch (default OFF),
/// per-app opt-in switches (default OFF), and the verbatim last-run receipt.
/// Nothing here installs; the scheduled pass reads the same persisted store.
struct AutoApplySettingsSheet: View {
    let onClose: () -> Void
    @EnvironmentObject private var appState: AppState

    private var rows: [AppRow] {
        appState.list.rows.sorted { $0.app.name.localizedCaseInsensitiveCompare($1.app.name) == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Auto-Apply").font(.title3.weight(.semibold))
                Spacer()
                Button("Done") { onClose() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
            Divider()
            Form {
                Section("Consent") {
                    Toggle("Enable auto-apply", isOn: Binding(
                        get: { appState.autoApplySettings.autoApplyEnabled },
                        set: { on in Task { await appState.setAutoApplyEnabled(on) } }))
                    Text("Default OFF. Both this master switch and each app's opt-in must be on. "
                        + "Only user-space zip/dmg updates are auto-applied; .pkg, Mac App Store, "
                        + "ignored, running, battery/offline-gated apps are skipped. Every pass "
                        + "produces verbatim receipts below.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let error = appState.autoApplyError {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                            .textSelection(.enabled)
                    }
                }

                Section("Per-app opt-in") {
                    if rows.isEmpty {
                        Text("No apps scanned yet.").foregroundStyle(.secondary)
                    } else {
                        ForEach(rows) { row in
                            Toggle(isOn: Binding(
                                get: { appState.autoApplySettings.isOptedIn(bundleIdentifier: row.app.bundleIdentifier) },
                                set: { on in
                                    Task {
                                        await appState.setPerAppOptIn(
                                            bundleID: row.app.bundleIdentifier, on)
                                    }
                                })) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(row.app.name)
                                    Text(row.app.bundleIdentifier)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .disabled(row.app.isMacAppStore)
                        }
                    }
                }

                Section("Last auto-apply pass") {
                    if let receipt = appState.lastAutoApplyReceipt {
                        Text("Applied \(receipt.appliedCount), skipped \(receipt.skippedCount) "
                            + "(\(receipt.outcomes.count) considered)")
                            .font(.callout.weight(.medium))
                        ForEach(Array(receipt.outcomes.enumerated()), id: \.offset) { _, outcome in
                            outcomeRow(outcome)
                        }
                    } else {
                        Text("No auto-apply pass has run yet. The pass runs after a scheduled check "
                            + "when the master switch is on.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(minWidth: 560, minHeight: 520)
        .task { await appState.loadAutoApplySettings() }
    }

    @ViewBuilder
    private func outcomeRow(_ outcome: AutoApplyOutcome) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(outcome.app.name).font(.callout.weight(.medium))
                Spacer()
                Text(decisionLabel(outcome.decision))
                    .font(.caption)
                    .foregroundStyle(decisionColor(outcome.decision))
            }
            if case .skip(let skip) = outcome.decision {
                Text(skip.reason.rawValue + (skip.detail.map { ": \($0)" } ?? ""))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if let note = outcome.planningNote {
                Text("planning refused: \(note)")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
            }
            if let install = outcome.installOutcome {
                Text(install.abortedStep == nil
                     ? "installed \(install.finalInstalledShortVersion ?? "?")"
                     : "aborted at \(install.abortedStep?.rawValue ?? "?")")
                    .font(.caption2)
                    .foregroundStyle(install.abortedStep == nil ? .green : .red)
                    .textSelection(.enabled)
            }
        }
    }

    private func decisionLabel(_ decision: AutoApplyDecision) -> String {
        switch decision {
        case .apply: return "apply"
        case .skip(let skip): return "skip (\(skip.reason.rawValue))"
        }
    }

    private func decisionColor(_ decision: AutoApplyDecision) -> Color {
        switch decision {
        case .apply: return .green
        case .skip: return .secondary
        }
    }
}
