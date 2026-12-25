import SwiftUI
import AppUpdaterCore

struct SettingsIgnoredView: View {
    @EnvironmentObject private var appState: AppState
    let onClose: () -> Void

    private var grouped: [(kind: IgnoreKind, entries: [IgnoreEntry])] {
        let kinds = IgnoreKind.allCases
        return kinds.compactMap { kind in
            let entries = appState.ignoreEntries.filter { $0.kind == kind }
            return entries.isEmpty ? nil : (kind, entries)
        }
    }

    private var ruleIgnoredRows: [AppRow] {
        appState.list.rows.filter { $0.decision.ignoredBundle || $0.decision.ignoredVersion }
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(
                title: "Ignored",
                subtitle: "Temporary and permanent ignores, skipped updates, and adoption/community exclusions",
                onClose: onClose)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if grouped.isEmpty && ruleIgnoredRows.isEmpty {
                        Text("No ignored items.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(grouped, id: \.kind) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(group.kind.title).font(.headline)
                                Spacer()
                                Button("Clear") {
                                    Task { await appState.clearIgnored(kind: group.kind) }
                                }
                                .controlSize(.small)
                            }
                            ForEach(group.entries) { entry in
                                HStack(alignment: .top, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.target).font(.callout.monospaced())
                                        if let version = entry.version {
                                            Text("Version: " + version).font(.caption).foregroundStyle(.secondary)
                                        }
                                        if let expires = entry.expiresAt {
                                            Text("Expires: " + expires.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        } else {
                                            Text("Permanent").font(.caption2).foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Button("Remove") {
                                        Task { await appState.removeIgnore(id: entry.id) }
                                    }
                                    .controlSize(.small)
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 8).fill(.quinary))
                            }
                        }
                    }
                    if !ruleIgnoredRows.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Rule-ignored apps").font(.headline)
                            ForEach(ruleIgnoredRows) { row in
                                HStack {
                                    Text(row.app.name)
                                    if let claim = row.check?.resolved?.newestShortVersion {
                                        Text(claim).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button("Clear Rules") {
                                        Task { await appState.removeRules(for: row.app.bundleIdentifier) }
                                    }
                                    .controlSize(.small)
                                }
                            }
                        }
                    }
                    if let error = appState.ignoreError {
                        Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
                    }
                }
                .padding(16)
            }
            SettingsPaneFooter(onClose: onClose)
        }
        .frame(minWidth: 560, minHeight: 520)
    }
}
