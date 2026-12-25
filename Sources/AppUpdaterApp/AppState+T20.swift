// AppState+T20.swift — tags, Sparkle channel overrides, and backup rollback
// surfaces (T17/T20). Extracted from AppState.swift for file-length lint;
// behavior is unchanged. Published properties are declared in the class body.

import Foundation
import AppUpdaterCore

extension AppState {
    // MARK: Tags, channel overrides, backups (T17/T20)

    func loadTags() async {
        do {
            tags = try await tagStore.load()
            tagError = nil
        } catch {
            tagError = "tags unreadable: \(error)"
        }
    }

    func tags(for bundleID: String) -> [String] {
        tags.filter { $0.bundleIdentifier == bundleID }.map(\.tag)
    }

    func allTagNames() -> [String] {
        Array(Set(tags.map { $0.tag.lowercased() })).sorted()
    }

    func setTag(bundleID: String, tag: String) async {
        do {
            tags = try await tagStore.setTag(bundleID, tag: tag)
            tagError = nil
        } catch {
            tagError = "tag save failed: \(error)"
        }
    }

    func removeTag(bundleID: String, tag: String) async {
        do {
            tags = try await tagStore.removeTag(bundleID, tag: tag)
            tagError = nil
        } catch {
            tagError = "tag removal failed: \(error)"
        }
    }

    func loadChannelOverrides() async {
        do {
            channelOverrides = try await channelOverrideStore.dictionary()
        } catch {
            channelOverrides = [:]
        }
    }

    func setChannelOverride(bundleID: String, channel: String) async {
        do {
            let overrides = try await channelOverrideStore.setOverride(bundleID, channel: channel)
            channelOverrides = Dictionary(
                uniqueKeysWithValues: overrides.map { ($0.bundleIdentifier, $0.channel) })
            channelError = nil
        } catch {
            channelError = "channel override save failed — \(error)"
        }
    }

    func loadBackups() async {
        do {
            backups = try BackupManager().listBackups(in: backupsRoot)
            restoreError = nil
        } catch {
            backups = []
            restoreError = "backup list failed: \(error)"
        }
    }

    /// Restores one backup record. Uses the recorded original path when
    /// present; otherwise an explicit destination root is required. The
    /// restore itself refuses while the app is running and requires
    /// `overwrite` to replace an existing bundle.
    func restoreBackup(
        _ record: BackupRecord,
        to destinationRoot: URL? = nil,
        overwrite: Bool = false
    ) async {
        guard !restoreInFlight else { return }
        restoreInFlight = true
        defer { restoreInFlight = false }
        restoreMessage = nil
        restoreError = nil
        do {
            let receipt: RestoreReceipt
            if let destinationRoot {
                receipt = try await BackupManager().restore(
                    zipURL: record.zipURL,
                    to: destinationRoot,
                    expectedBundleName: record.appBundleName,
                    allowOverwrite: overwrite)
            } else {
                receipt = try await BackupManager().restore(
                    record: record, allowOverwrite: overwrite)
            }
            restoreMessage = "Restored \(record.appBundleName) "
                + (receipt.shortVersion.map { "v\($0)" } ?? "")
                + " to \(receipt.restoredAppPath)"
            await loadBackups()
            await refreshInventoryOnly()
        } catch {
            restoreError = "Restore failed: \(error)"
        }
    }

}
