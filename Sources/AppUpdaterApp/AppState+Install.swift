// AppState+Install.swift — the CLICKED-install engine. THE CLICK IS THE
// CONSENT (locked decision 14's click-driven default): for user-space
// updates (dmg/zip) this runs EXACTLY the sequence the CLI
// `install --apps <name> --apply` runs — plan → InstallCoordinator
// (download → HTTPS + SHA-256 + artifact-magic verify → backup → quit →
// swap → postScan) — in-process, receipts verbatim. A .pkg plan terminates
// in the coordinator's staged owner-command (installer(8) is NEVER executed
// — the outcome carries stagedCommand and the class body surfaces + copies
// it, unchanged UX). Store apps are refused: they cannot be user-space
// installed (the MenuData honesty rule). relaunchRequested is FALSE
// everywhere here — identical to the CLI's default (no --relaunch flag) and
// to the auto-apply pass; the receipt records the swap and the owner
// reopens the app. Serialization lives in the class body's in-flight guard
// (installs are heavy; one at a time).

import Foundation
import AppKit
import AppUpdaterCore

extension AppState {

    enum InstallActionError: LocalizedError {
        /// The row has no newer verified claim right now — same refusal the
        /// CLI prints ("no newer claim to install — never installs from a
        /// missing or non-newer claim").
        case notAnUpdate(name: String)
        /// Store-distributed apps cannot be user-space installed; the Store
        /// itself updates them.
        case storeApp(name: String)

        var errorDescription: String? {
            switch self {
            case .notAnUpdate(let name):
                return "nothing to update — no newer verified claim for \(name) right now (run a check to refresh)"
            case .storeApp(let name):
                return "\(name) came from the Mac App Store — it cannot be user-space installed; update it in the App Store"
            }
        }
    }

    /// Plans + runs the install for one row. Throws honestly BEFORE anything
    /// is touched when the row has no installable newer claim (CLI parity).
    /// Returns the outcome: a green user-space apply (receipts + post-scan
    /// version) OR a green pkg staging carrying the owner-run command.
    func performClickedInstall(row: AppRow) async throws -> InstallOutcome {
        guard row.app.isMacAppStore == false else {
            throw InstallActionError.storeApp(name: row.app.name)
        }
        guard let check = row.check, check.verdict == "update", let update = check.resolved else {
            throw InstallActionError.notAnUpdate(name: row.app.name)
        }
        let plan = try InstallPlanner().plan(app: row.app, update: update)
        let fm = FileManager.default
        let stagingRoot = appSupportDirectory.appendingPathComponent("staging", isDirectory: true)
        let backupsRoot = appSupportDirectory.appendingPathComponent("backups", isDirectory: true)
        try? fm.createDirectory(at: stagingRoot, withIntermediateDirectories: true)
        try? fm.createDirectory(at: backupsRoot, withIntermediateDirectories: true)
        // NOTE: run() does NOT throw — it records aborts in outcome.abortedStep
        // (same as the CLI; the pre-existing Decision14 call carries a spurious
        // `try` that warns). Guard/planner failures above DO throw.
        let outcome = await InstallCoordinator(
            session: proxySession.session,
            allowForceQuit: forceQuitRunningApps
        ).run(
            plan, stagingRoot: stagingRoot, backupsRoot: backupsRoot,
            relaunchRequested: relaunchAfterInstall)
        recordVerifiedInstall(outcome)
        return outcome
    }

    // MARK: - Update queue (Updatest parity)

    /// The clicked-install entry point. Runs immediately when the queue is
    /// idle; otherwise enqueues so the update starts once the updates ahead
    /// of it finish.
    func requestInstall(bundleID: String) async {
        if let row = list.rows.first(where: { $0.app.bundleIdentifier == bundleID }),
           isSparkleManagedUpdate(row), !row.canUpdateInApp {
            if installInFlightBundleID == nil && updateQueueTask == nil {
                await triggerSparkleUpdate(for: row)
            } else {
                enqueueInstall(bundleID: bundleID)
            }
            return
        }
        if installInFlightBundleID == nil && updateQueueTask == nil {
            await runInstallNow(bundleID: bundleID)
        } else {
            enqueueInstall(bundleID: bundleID)
        }
    }

    func enqueueInstall(bundleID: String) {
        guard let row = list.rows.first(where: { $0.app.bundleIdentifier == bundleID }) else { return }
        updateQueue.enqueue(UpdateQueueItem(
            id: "app|" + bundleID,
            kind: .app,
            targetID: bundleID,
            name: row.app.name))
        startUpdateQueueIfNeeded()
    }

    func enqueueHomebrewUpdate(row: AppRow) {
        let id = "brew|" + row.app.bundleIdentifier
        updateQueue.enqueue(UpdateQueueItem(
            id: id,
            kind: .homebrew,
            targetID: row.app.bundleIdentifier,
            name: row.app.name))
        startUpdateQueueIfNeeded()
    }

    func enqueueHomebrewPackageUpdate(_ package: HomebrewPackage) {
        let id = "brew|" + package.id
        updateQueue.enqueue(UpdateQueueItem(
            id: id,
            kind: .homebrew,
            targetID: package.id,
            name: package.name))
        startUpdateQueueIfNeeded()
    }

    func clearFinishedUpdateQueue() {
        updateQueue.clearFinished()
    }

    func isQueuedOrRunning(bundleID: String) -> Bool {
        updateQueue.items.contains { $0.kind == .app && $0.targetID == bundleID && !$0.isFinished }
    }

    func isPackageQueuedOrRunning(_ package: HomebrewPackage) -> Bool {
        updateQueue.items.contains { $0.kind == .homebrew && $0.targetID == package.id && !$0.isFinished }
    }

    private func startUpdateQueueIfNeeded() {
        guard updateQueueTask == nil else { return }
        updateQueueTask = Task { [weak self] in
            await self?.processUpdateQueue()
        }
    }

    private func processUpdateQueue() async {
        updateQueueRunning = true
        defer {
            updateQueueRunning = false
            updateQueueTask = nil
        }
        while let item = updateQueue.nextQueued {
            updateQueue.markRunning(id: item.id)
            switch item.kind {
            case .app:
                guard let row = list.rows.first(where: { $0.app.bundleIdentifier == item.targetID }) else {
                    updateQueue.finish(id: item.id, state: .failed, message: "App is no longer installed")
                    continue
                }
                if isSparkleManagedUpdate(row), !row.canUpdateInApp {
                    let triggered = await triggerSparkleUpdate(for: row)
                    updateQueue.finish(
                        id: item.id,
                        state: triggered ? .completed : .failed,
                        message: triggered ? "Sparkle update triggered" : (actionError ?? "Failed to trigger Sparkle update"))
                    continue
                }
                await runInstallNow(bundleID: item.targetID)
                if let outcome = lastInstallOutcome, lastInstallOutcomeBundleID == item.targetID {
                    if let aborted = outcome.abortedStep {
                        updateQueue.finish(id: item.id, state: .failed, message: "Stopped at " + aborted.rawValue)
                    } else if outcome.stagedCommand != nil {
                        updateQueue.finish(id: item.id, state: .staged, message: "Command staged and copied")
                    } else {
                        updateQueue.finish(id: item.id, state: .completed, message: "Updated")
                    }
                } else if let error = lastInstallError, lastInstallErrorBundleID == item.targetID {
                    updateQueue.finish(id: item.id, state: .failed, message: error)
                } else {
                    updateQueue.finish(id: item.id, state: .completed, message: "Done")
                }
            case .homebrew:
                while homebrewActionInFlight != nil {
                    try? await Task.sleep(nanoseconds: 100_000_000)
                }
                homebrewError = nil
                lastInstallCommand = nil
                lastInstallPackageID = nil
                if let row = list.rows.first(where: { $0.app.bundleIdentifier == item.targetID }) {
                    await updateViaHomebrew(row: row)
                } else if let package = homebrewSnapshot?.all.first(where: { $0.id == item.targetID }) {
                    await runHomebrewAction(.update, package: package)
                } else {
                    updateQueue.finish(id: item.id, state: .failed, message: "Package is no longer installed")
                    continue
                }
                if let error = homebrewError, !error.isEmpty {
                    updateQueue.finish(id: item.id, state: .failed, message: error)
                } else if let command = lastInstallCommand, command.hasPrefix("brew ") {
                    updateQueue.finish(id: item.id, state: .staged, message: "Command staged and copied")
                } else {
                    updateQueue.finish(id: item.id, state: .completed, message: lastActionMessage ?? "Updated")
                }
            }
        }
    }

}
