import SwiftUI
import AppUpdaterCore

/// Rollback UI (T20): lists pre-swap backup zips and restores one after an
/// explicit confirmation. Restores refuse while the app is running and
/// require the overwrite toggle to replace an existing bundle.
struct BackupsSheet: View {
    let onClose: () -> Void
    @EnvironmentObject private var appState: AppState
    @State private var overwriteExisting = false
    @State private var pendingRestore: BackupRecord?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.uturn.backward.circle")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Backups & Rollback").font(.headline)
                    Text("Pre-update backups are kept under Application Support/AppUpdater/backups")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Refresh") { Task { await appState.loadBackups() } }
                Button("Done") { onClose() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()

            if appState.backups.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "shippingbox")
                        .font(.system(size: 34))
                        .foregroundStyle(.tertiary)
                    Text("No Backups Yet").font(.title3.weight(.semibold))
                    Text("AppUpdater creates a verified zip backup before every swap.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(appState.backups) { record in
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(record.appBundleName)
                                .font(.callout.weight(.semibold))
                            Text(record.bundleIdentifier)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                if let version = record.shortVersion {
                                    Text("v\(version)")
                                }
                                if let build = record.bundleVersion, build != record.shortVersion {
                                    Text("(\(build))")
                                }
                                Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                                Text(ByteCountFormatter.string(fromByteCount: record.byteCount, countStyle: .file))
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            if let original = record.originalPath {
                                Text(original)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            } else {
                                Text("Original location unknown — restore from CLI with --to")
                                    .font(.caption2)
                                    .foregroundStyle(.orange)
                            }
                        }
                        Spacer(minLength: 8)
                        Button("Restore…") {
                            pendingRestore = record
                        }
                        .disabled(record.originalPath == nil || appState.restoreInFlight)
                        .help(record.originalPath == nil
                              ? "This backup has no recorded original path; use `appupdater-cli restore --backup <zip> --to <dir>`"
                              : "Restore this backup after confirmation")
                    }
                    .padding(.vertical, 4)
                }
            }

            if let message = appState.restoreMessage {
                Label(message, systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
            }
            if let error = appState.restoreError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
            }

            Divider()
            HStack(spacing: 8) {
                Toggle("Replace existing app if present", isOn: $overwriteExisting)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                Spacer()
                if appState.restoreInFlight {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(12)
        }
        .frame(width: 620, height: 460)
        .onAppear { Task { await appState.loadBackups() } }
        .confirmationDialog(
            "Restore \(pendingRestore?.appBundleName ?? "backup")?",
            isPresented: Binding(
                get: { pendingRestore != nil },
                set: { if !$0 { pendingRestore = nil } }),
            titleVisibility: .visible
        ) {
            Button("Restore Backup", role: .destructive) {
                guard let record = pendingRestore else { return }
                pendingRestore = nil
                Task {
                    await appState.restoreBackup(record, overwrite: overwriteExisting)
                }
            }
            Button("Cancel", role: .cancel) { pendingRestore = nil }
        } message: {
            Text("The app must be quit first. Restoring replaces the bundle at its recorded location"
                + (overwriteExisting ? " (existing copy is kept beside it)." : "."))
        }
    }
}
