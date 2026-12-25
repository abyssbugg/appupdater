// InstallCoordinator.swift — Phase 3 close-out wire-up (coordinator lane).
//
// Composes the four merged installer executors into the LOCKED step order of
// `InstallStep` (download → verifySha256 → verifyArtifactMagic → backup →
// quitRunningApp → deployArtifact → swapBundles → relaunch → postScan),
// producing one honest `StepReceipt` per ATTEMPTED step and aborting at the
// FIRST failure (`abortedStep`). Executed steps before the abort keep their
// green receipts — including a completed backup, which survives into
// `outcome.backup` regardless of where the run aborted.
//
// Executors are NEVER re-implemented here; the coordinator owns only:
//   • sequencing + receipts (timing, detail text, success flags),
//   • the INDEPENDENT sha256 re-verification (`Checksum.sha256Hex(ofFile:)` —
//     a second opinion on the staged bytes; the downloader already hashed
//     while writing, so this is defense in depth against pipeline bugs),
//   • the independent artifact-magic re-verification (zip PK\x03\x04 re-read;
//     dmg carries no leading magic — documented boundary, mount-time
//     authenticity belongs to the deploy lane),
//   • the old-copy DISPOSITION policy (default: move the retained
//     `~~~appupdater-old~~~` copy to the user's Trash, best effort — a failed
//     disposition never downgrades a green swap; the receipt records retention),
//   • per-apply staging hygiene (fresh `apply-<uuid>` workspace under
//     `stagingRoot`, removed after EVERY outcome — `backupsRoot` is separate
//     and cleanup never touches it; no half-artifacts are left behind),
//   • the post-scan identity + version read (direct Info.plist read through
//     Scan's InfoProbe — no Bundle cache, fresh disk truth).
//
// Honesty invariants:
//   • `abortedStep` is the FIRST failed step; following steps are simply not
//     in the receipts (never fabricated).
//   • A green swap is never downgraded by a late failure (a failed relaunch
//     aborts at .relaunch; the swap receipt above it stays green).
//   • postScan failing on a healthy swap still aborts AT postScan — the
//     install happened, but verification would not vouch for it; reports show
//     both truths side by side.
//   • Nothing here shells out to `sudo`; user-space only (project floor).
//     STAGED-PKG v1 (2026-10-27): a pkg apply stays on the same floor — it
//     downloads + verifies the pkg, leaves it in PERSISTENT staging (outside
//     the per-apply workspace cleanup), and RECORDS the owner-run
//     `sudo installer -pkg <path> -target /` command in the outcome
//     (`stagedCommand`). The command is never executed; no backup, deploy,
//     swap, relaunch, postScan or retention happens on a pkg path.
//   • BACKUP RETENTION is hygiene, not a step: its outcome surfaces ONLY in
//     `InstallOutcome.retentionNote` and can never add/remove receipts,
//     change `abortedStep`, or downgrade a green apply.
//
// BACKUP RETENTION v1 — decision 2026-10-26, coordinator, owner-delegated:
// default keep 3, nil disables, best-effort only, refusals never prune,
// hygiene failures never abort apply.
//
// Wiring contract of this file (v1): exactly ONE retention call site exists —
// at the end of a fully green apply chain (after postScan passed, before the
// final `return done()`), calling `backupManager.keepLatest(_, in:)`. It runs
// there because: (a) the backup step has produced its BackupReceipt, so the
// just-created zip takes its chronological place in the newest-first order;
// and (b) ONLY a chain that reached a green postScan is "a successful apply"
// — every earlier `return done()` is an aborted or refused apply, where the
// backup store must remain untouched (refusals never prune). `retentionKeep`
// is nil = retention fully disabled; ≥ 1 = keep that many newest; < 1 is
// rejected at init (programmer error — see `validateRetentionKeep`).

import Foundation

public struct InstallCoordinator: Sendable {

    public let downloader: UpdateDownloader
    public let backupManager: BackupManager
    public let terminator: AppTerminator
    /// Old-copy disposition policy. Receives the URL of the `~~~appupdater-old~~~`
    /// copy a SUCCESSFUL swap retained at; returns where it now lives (or nil when
    /// the policy hands it off without a destination). Default = one move to the
    /// user's Trash. A throwing disposition never downgrades the swap — the
    /// swapBundles receipt records the retention honestly. Tests inject a fake so
    /// the user's real Trash is never touched.
    public let disposeOfOldCopy: @Sendable (URL) throws -> String?
    /// BACKUP RETENTION v1 policy (decision 2026-10-26 — record at the head of
    /// this file): how many newest managed backup zips `BackupManager.keepLatest`
    /// keeps store-wide after a fully GREEN apply. `nil` disables retention
    /// entirely (no pruner call is ever made and `InstallOutcome.retentionNote`
    /// stays nil); values ≥ 1 keep that many newest (default 3); values < 1 are
    /// rejected at init as a programmer error. Best-effort ONLY: a retention
    /// failure is caught and recorded in the note — it can never abort or
    /// downgrade a green apply, and refusals never prune.
    public let retentionKeep: Int?
    /// T14 opt-in: when true, the quit ladder may use forceTerminate() as its
    /// last rung. Default false (graceful AppleScript → terminate only).
    public let allowForceQuit: Bool
    /// Test seam (internal): applied immediately after the download receipt is
    /// written, BEFORE the independent sha256 re-verification — mutations it
    /// makes to the staged bytes are exactly what the indepedent verify is
    /// designed to catch. Default nil; production wiring never sets it (doc'd
    /// seam, following the AppTerminator internal-init pattern).
    let postDownloadHook: (@Sendable (DownloadedUpdate) throws -> Void)?

    /// Production wiring: real session, real terminator, Trash disposition,
    /// BACKUP RETENTION v1 default (keep 3).
    public init(
        session: URLSession = .shared,
        terminator: AppTerminator = AppTerminator(),
        disposeOfOldCopy: @escaping @Sendable (URL) throws -> String? = InstallCoordinator.trashDisposition,
        retentionKeep: Int? = 3,
        allowForceQuit: Bool = false
    ) {
        Self.validateRetentionKeep(retentionKeep)
        self.downloader = UpdateDownloader(session: session)
        self.backupManager = BackupManager()
        self.terminator = terminator
        self.disposeOfOldCopy = disposeOfOldCopy
        self.retentionKeep = retentionKeep
        self.allowForceQuit = allowForceQuit
        self.postDownloadHook = nil
    }

    /// Injected-everything init (internal: used by hermetic tests via @testable).
    internal init(
        downloader: UpdateDownloader,
        terminator: AppTerminator,
        disposeOfOldCopy: @escaping @Sendable (URL) throws -> String?,
        postDownloadHook: (@Sendable (DownloadedUpdate) throws -> Void)?,
        retentionKeep: Int? = 3,
        allowForceQuit: Bool = false
    ) {
        Self.validateRetentionKeep(retentionKeep)
        self.downloader = downloader
        self.backupManager = BackupManager()
        self.terminator = terminator
        self.disposeOfOldCopy = disposeOfOldCopy
        self.retentionKeep = retentionKeep
        self.allowForceQuit = allowForceQuit
        self.postDownloadHook = postDownloadHook
    }

    /// Default old-copy policy: a single move to the Trash (Folder semantics via
    /// trashItem — recoverable by the user, not a deletion).
    public static func trashDisposition(for oldCopy: URL) throws -> String? {
        var destination: NSURL?
        try FileManager.default.trashItem(at: oldCopy, resultingItemURL: &destination)
        return (destination as URL?)?.path
    }

    /// Executes `plan` step by step and returns the full outcome. Never throws
    /// — every failure is captured in `receipts` + `abortedStep` (GUI/CLI
    /// consumers read data, not thrown errors).
    ///
    /// - Parameters:
    ///   - stagingRoot: root for the per-apply download/deploy workspace (a fresh
    ///     `apply-<uuid>` subdir is created and removed after the run).
    ///   - backupsRoot: where the pre-swap zip backup lands.
    ///   - relaunchRequested: when true, the relaunch step asks LaunchServices to
    ///     open the swapped bundle; when false the receipt honestly records
    ///     "not requested — nothing auto-opened".
    ///   - quitTimeout: how long the graceful-quit wait is given to observe the
    ///     app's absence (default 10 s; tests pass a tiny budget).
    public func run(
        _ plan: InstallPlan,
        stagingRoot: URL,
        backupsRoot: URL,
        relaunchRequested: Bool = false,
        quitTimeout: TimeInterval = 10
    ) async -> InstallOutcome {
        var receipts: [StepReceipt] = []
        var backupReceipt: BackupReceipt?
        var finalInstalledVersion: String?
        var abortedStep: InstallStep?
        /// BACKUP RETENTION v1 hygiene note; nil unless a fully green apply ran
        /// with retention enabled — the single honest place where the pruner's
        /// result (or its failure) is reported. See the decision record at the
        /// head of this file.
        var retentionNote: String?
        /// STAGED-PKG v1: the real owner-run command after a green pkg staging
        /// (nil for dmg/zip applies and aborted runs). See the pkg branch below.
        /// VENDOR-INSTALLER BRANCH (2026-11-04): also set for a green vendor
        /// staging — the OWNER-RUN `open "<installer>"` command. Never executed.
        var stagedCommand: String?
        /// VENDOR-INSTALLER BRANCH (GAP #13 wiring): the full flow outcome
        /// (classification + filter receipt + watch target) when a dmg/zip
        /// artifact classified as a vendor installer and the chain diverted
        /// before the swap. nil for every other outcome shape.
        var vendorFlow: VendorFlowOutcome?
        let fm = FileManager.default

        let workspace = stagingRoot.appendingPathComponent(
            "apply-\(UUID().uuidString)", isDirectory: true)
        let deployDir = workspace.appendingPathComponent("deploy", isDirectory: true)

        // STAGED-PKG v1: a pkg apply downloads into a PERSISTENT staging folder
        // (NOT the per-apply workspace) because the whole point is that the
        // verified pkg SURVIVES the run for the owner to install later. The
        // per-apply workspace is still created and cleaned as before — for pkg
        // it just stays empty (no deploy ever happens).
        let isPKGApply = plan.kind == .pkg
        let pkgStagingDir = stagingRoot.appendingPathComponent("staged-pkg", isDirectory: true)
        let downloadDir = isPKGApply
            ? pkgStagingDir.appendingPathComponent("apply-\(UUID().uuidString)", isDirectory: true)
            : workspace.appendingPathComponent("download", isDirectory: true)

        // Staging hygiene for every outcome — success or abort, the workspace
        // (download artifact + deploy leftovers) is best-effort removed. The
        // backup zip lives under backupsRoot and is NEVER touched by cleanup.
        defer { try? fm.removeItem(at: workspace) }

        func receipt(_ step: InstallStep, startedAt: Date, succeeded: Bool, detail: String) {
            receipts.append(StepReceipt(
                step: step, startedAt: startedAt, endedAt: Date(),
                succeeded: succeeded, detail: detail))
        }

        func abort(_ step: InstallStep, startedAt: Date, error: Error) {
            receipt(step, startedAt: startedAt, succeeded: false, detail: Self.describe(error))
            abortedStep = step
        }

        func done() -> InstallOutcome {
            InstallOutcome(
                plan: plan, receipts: receipts, abortedStep: abortedStep,
                finalInstalledShortVersion: finalInstalledVersion, backup: backupReceipt,
                retentionNote: retentionNote, stagedCommand: stagedCommand,
                vendorFlow: vendorFlow)
        }

        // MARK: .download — stream + hash-while-writing + SourceHash gate
        let downloaded: DownloadedUpdate
        do {
            let startedAt = Date()
            downloaded = try await downloader.downloadAndVerify(from: plan.update, into: downloadDir)
            let bytes = (try? Checksum.byteCount(ofFile: downloaded.stagedURL)) ?? 0
            receipt(.download, startedAt: startedAt, succeeded: true,
                    detail: "staged \(downloaded.stagedURL.lastPathComponent) (\(bytes) bytes) from "
                        + (plan.update.downloadURL?.host ?? "unknown host"))
        } catch {
            abort(.download, startedAt: Date(), error: error)
            return done()
        }

        // MARK: .verifySha256 — INDEPENDENT second opinion over the staged file
        do {
            let startedAt = Date()
            if let postDownloadHook { try postDownloadHook(downloaded) }
            if let expected = downloaded.expectedSha256Hex, !expected.isEmpty {
                let actual = try Checksum.sha256Hex(ofFile: downloaded.stagedURL)
                guard actual == expected else {
                    throw InstallerError.sha256Mismatch(expected: expected, actual: actual)
                }
                receipt(.verifySha256, startedAt: startedAt, succeeded: true,
                        detail: "independent re-verification over the staged bytes passed: sha256 \(actual.prefix(12))…")
            } else if downloaded.edSignatureVerified {
                let computed = downloaded.computedSha256Hex ?? "unknown"
                receipt(.verifySha256, startedAt: startedAt, succeeded: true,
                        detail: "sha256 absent; Sparkle EdDSA signature verified over the staged bytes "
                            + "(computed sha256 \(computed.prefix(12))…)")
            } else {
                throw InstallerError.sha256Missing(what: plan.update.source.rawValue)
            }
        } catch {
            abort(.verifySha256, startedAt: Date(), error: error)
            return done()
        }

        // MARK: .verifyArtifactMagic — zip PK\x03\x04 re-read / pkg xar! re-read / dmg honesty
        do {
            let startedAt = Date()
            switch downloaded.kind {
            case .zip:
                try UpdateDownloader.verifyZipMagic(at: downloaded.stagedURL)
                receipt(.verifyArtifactMagic, startedAt: startedAt, succeeded: true,
                        detail: "zip magic PK\\x03\\x04 re-verified over the staged bytes")
            case .pkg:
                try UpdateDownloader.verifyPKGMagic(at: downloaded.stagedURL)
                receipt(.verifyArtifactMagic, startedAt: startedAt, succeeded: true,
                        detail: "pkg magic xar! re-verified over the staged bytes")
            case .dmg:
                // UDIF has no leading magic; its 512-byte `koly` trailer is the
                // trailing magic. Re-read it over the staged bytes, then deploy
                // still confirms mount-time authenticity with hdiutil.
                try UpdateDownloader.verifyDMGMagic(at: downloaded.stagedURL)
                receipt(.verifyArtifactMagic, startedAt: startedAt, succeeded: true,
                        detail: "dmg UDIF koly trailer re-verified over the staged bytes")
            }
        } catch {
            abort(.verifyArtifactMagic, startedAt: Date(), error: error)
            return done()
        }

        // MARK: STAGED-PKG v1 — the pkg branch TERMINATES here, by design.
        // No backup (nothing is swapped), no quit, no deploy, no relaunch, no
        // postScan, no retention (refusals-and-aborts never prune; a pkg staging
        // is not a green user-space apply). The verified pkg REMAINS in
        // persistent staging — deliberately outside the per-apply workspace
        // cleanup above — and the exact owner-run command is recorded. Nothing
        // is ever executed by AppUpdater: the floor "installs are the owner's
        // explicit hand action" holds, now for pkg distributions too.
        if downloaded.kind == .pkg {
            let startedAt = Date()
            let path = downloaded.stagedURL.path(percentEncoded: false)
            let command = "sudo installer -pkg \"\(path)\" -target /"
            stagedCommand = command
            receipt(.stageOwnerCommand, startedAt: startedAt, succeeded: true,
                    detail: "verified pkg left at \(path); NOTHING executes — owner runs: "
                        + command + "  (the staged pkg stays on disk until you delete it; "
                        + "review `pkgutil --check-signature \"\(path)\"` first if you want)")
            return done()
        }

        // MARK: .backup — zip the OLD app before anything moves
        do {
            let startedAt = Date()
            let outcome = try await backupManager.backupWithNote(app: plan.app, into: backupsRoot)
            let backup = outcome.receipt
            backupReceipt = backup
            // Time Machine note (delta-backup lane): nil = no TM association; a present
            // note is the honest detection+adjustment record, appended to the receipt.
            let tm = outcome.timeMachineNote.map { "; " + $0 } ?? ""
            receipt(.backup, startedAt: startedAt, succeeded: true,
                    detail: "zip backup at \(backup.zipURL.path(percentEncoded: false)) "
                        + "(\(backup.byteCount) bytes); bundle \((backup.originalPath as NSString).lastPathComponent)\(tm)")
        } catch {
            abort(.backup, startedAt: Date(), error: error)
            return done()
        }

        // MARK: .quitRunningApp — escalation ladder (AppleScript → terminate → opt-in force)
        do {
            let startedAt = Date()
            let outcome = try await terminator.quitWithOutcome(
                bundleIdentifier: plan.app.bundleIdentifier,
                timeout: quitTimeout,
                allowForceQuit: allowForceQuit)
            receipt(.quitRunningApp, startedAt: startedAt, succeeded: true,
                    detail: outcome.detail)
        } catch {
            abort(.quitRunningApp, startedAt: Date(), error: error)
            return done()
        }

        // MARK: .deployArtifact — zip extract / dmg mount+copy (fresh subdir)
        let deployed: DeployedBundle
        do {
            let startedAt = Date()
            deployed = try await BundleDeployer.deploy(from: downloaded, into: deployDir)
            receipt(.deployArtifact, startedAt: startedAt, succeeded: true,
                    detail: "extracted \(deployed.kind.rawValue) artifact → staged app at \(deployed.stagedAppURL.path(percentEncoded: false))")
        } catch {
            abort(.deployArtifact, startedAt: Date(), error: error)
            return done()
        }

        // MARK: VENDOR-INSTALLER BRANCH (GAP #13 wiring, 2026-11-04) — the
        // staged-command mirror of the pkg branch above. When the extracted
        // bundle the deploy step staged is a VENDOR INSTALLER (the deep
        // filter's documented installer-bundle NAME check or InstallBuilder
        // marker check rejected it — see VendorInstallerFlow.installer-
        // Classification), swapping it into the app's path would REPLACE the
        // app with the installer. The chain diverts here: the OWNER-RUN
        // `open "<installer>"` command is staged (stagedCommand), the full
        // flow outcome (filter receipt + watch target) rides
        // `InstallOutcome.vendorFlow`, and NOTHING swaps, relaunches or
        // post-scans. Nothing is ever executed by AppUpdater. Any OTHER
        // classification (notAnInstallerCandidate / unproven / invalidInput)
        // changes nothing — the chain proceeds exactly as before.
        do {
            let vendorOutcome = VendorInstallerFlow.stageOwnerRunInstall(
                plan: plan, stagedInstallerURL: deployed.stagedAppURL)
            if vendorOutcome.classification == .staged, let staging = vendorOutcome.staging {
                let startedAt = Date()
                stagedCommand = staging.launchCommand
                vendorFlow = vendorOutcome
                receipt(.stageOwnerCommand, startedAt: startedAt, succeeded: true,
                        detail: "installer-classified artifact staged for OWNER-RUN launch: "
                            + staging.launchCommand
                            + "  (NOTHING executes — the vendor installer's own UI and password "
                            + "prompts stay with the owner. Expected install directory: "
                            + staging.expectedInstallDirectory + " — an expectation, not a "
                            + "guarantee; the watch target in vendorFlow reports what is actually "
                            + "seen. The chain had already backed up and quit the app — those "
                            + "receipts above are real, and re-opening the app restores it.)")
                return done()
            }
        }

        // MARK: .swapBundles — JMSU semantics + coordinator's old-copy policy
        do {
            let startedAt = Date()
            let result = try await AppSwapper.swap(staged: deployed, into: plan.app.path)
            var dispositionDetail = "old copy retained at \(result.oldAppMovedTo)"
            do {
                if let destination = try disposeOfOldCopy(URL(fileURLWithPath: result.oldAppMovedTo)) {
                    dispositionDetail = "old copy moved to \(destination)"
                }
            } catch {
                dispositionDetail = "old copy RETAINED at \(result.oldAppMovedTo) "
                    + "(disposition failed: \(Self.describe(error)))"
            }
            let signatureNote = result.signatureDetail.map { "; signature: \($0)" } ?? ""
            let gatekeeperNote = result.gatekeeperDetail.map { "; gatekeeper: \($0)" } ?? ""
            receipt(.swapBundles, startedAt: startedAt, succeeded: true,
                    detail: "swapped into \(plan.app.path); \(dispositionDetail)\(signatureNote)\(gatekeeperNote)")
        } catch {
            abort(.swapBundles, startedAt: Date(), error: error)
            return done()
        }

        // MARK: .relaunch — never auto-open unless explicitly requested
        if relaunchRequested {
            do {
                let startedAt = Date()
                _ = try await terminator.requestRelaunch(at: plan.app.path)
                receipt(.relaunch, startedAt: startedAt, succeeded: true,
                        detail: "relaunch requested for \(plan.app.path)")
            } catch {
                abort(.relaunch, startedAt: Date(), error: error)
                return done()
            }
        } else {
            receipt(.relaunch, startedAt: Date(), succeeded: true,
                    detail: "relaunch not requested — the swapped bundle was not auto-opened")
        }

        // MARK: .postScan — fresh Info.plist read of the swapped bundle
        let postScanStarted = Date()
        let installedInfo = InfoProbe.infoDictionary(appBundleURL: URL(fileURLWithPath: plan.app.path))
        if installedInfo.isEmpty {
            receipt(.postScan, startedAt: postScanStarted, succeeded: false,
                    detail: "post-scan could not read Info.plist at \(plan.app.path)")
            abortedStep = .postScan
            return done()
        }
        let scannedID = InfoProbe.string(for: ["CFBundleIdentifier"], in: installedInfo)
        if !plan.app.bundleIdentifier.isEmpty,
           let scannedID, scannedID != plan.app.bundleIdentifier {
            receipt(.postScan, startedAt: postScanStarted, succeeded: false,
                    detail: "post-scan identity mismatch: installed bundle id \(scannedID) "
                        + "vs planned \(plan.app.bundleIdentifier)")
            abortedStep = .postScan
            return done()
        }
        finalInstalledVersion = InfoProbe.string(for: ["CFBundleShortVersionString"], in: installedInfo)
        receipt(.postScan, startedAt: postScanStarted, succeeded: true,
                detail: "post-scan: \(plan.app.path) serves bundle id \(scannedID ?? "<absent>"), "
                    + "CFBundleShortVersionString = \(finalInstalledVersion ?? "<absent>")"
                    + Self.versionShortfallNote(installed: finalInstalledVersion, claimed: plan.update.newestShortVersion))

        // MARK: Backup retention (BACKUP RETENTION v1) — the ONLY pruner call
        // site in the file. Reaching here means the chain is fully green
        // (postScan passed; nothing aborted), the backup step produced its
        // BackupReceipt earlier, so the just-created zip competes in the
        // newest-first order. Every earlier `return done()` above is an
        // aborted or refused apply where the store is intentionally LEFT
        // UNTOUCHED (refusals never prune). Hygiene only: the prune is wrapped
        // so no error can ever escape — a failure degrades to the note, never
        // to changed receipts, abort state or exit semantics.
        if let keep = retentionKeep {
            do {
                let deleted = try await backupManager.keepLatest(keep, in: backupsRoot)
                // Honest residue count for the note: the store may have held
                // FEWER zips than the keep quota (nothing to prune, "kept 3"
                // would have been a fabrication); classification reuses
                // Backup's own managed-name policy, not a re-implementation.
                let kept = Self.managedBackupCount(in: backupsRoot)
                retentionNote = "kept \(kept) newest backups (retention v1 = \(keep); pruned \(deleted.count))"
            } catch {
                retentionNote = "retention skipped: \(Self.describe(error))"
            }
        }

        return done()
    }

    /// Live 2026-10-30 (cmux 0.65.2 → claimed 0.65.2.2): the vendor's release
    /// artifact still declared the OLD CFBundleShortVersionString, so a verified
    /// swap of NEW bytes reads back as the old version and later checks will
    /// offer the same claim again. The swap is real (step stays succeeded);
    /// the receipt must say the installed version did not reach the claim
    /// instead of implying it did. Empty when the claim was reached.
    static func versionShortfallNote(installed: String?, claimed: String) -> String {
        guard let installed, VersionOracle().isUpdateAvailable(installed: installed, available: claimed) else {
            return ""
        }
        return "; NOTE: the installed bundle still reports \(installed), below the claimed \(claimed) — "
            + "the vendor's artifact did not declare the new version, so later checks may offer it again"
    }

    /// Fluent detail text across BOTH error domains: frozen InstallerError cases
    /// print their honest descriptions; anything else prints with its type so no
    /// context is swallowed.
    private static func describe(_ error: Error) -> String {
        if let installer = error as? InstallerError { return installer.description }
        return String(describing: error)
    }

    /// BACKUP RETENTION v1 gate (decision 2026-10-26, coordinator): `nil` keeps
    /// retention fully disabled; `>= 1` keeps that many newest managed backup
    /// zips. Values < 1 are a PROGRAMMER error — a keep of 0 would direct the
    /// pruner at every backup including the one just created — so construction
    /// fails fast here via `precondition` (preconditionFailure at init). This
    /// is the DOCUMENTED choice per the decision record: chosen over a silent
    /// clamp-to-1, which would let a misconfigured policy masquerade as a
    /// working one instead of surfacing the defect to its author.
    private static func validateRetentionKeep(_ retentionKeep: Int?) {
        guard let keep = retentionKeep else { return }
        precondition(
            keep >= 1,
            "InstallCoordinator(retentionKeep:) must be nil (retention disabled) or >= 1, "
                + "got \(keep): keep < 1 would prune every backup including the one just "
                + "created (programmer error, rejected at init)")
    }

    /// Store-wide count of MANAGED backup zips right now — used ONLY for the
    /// honest residue number in the retention note (post-prune; the store may
    /// have held fewer zips than the keep quota). Name classification is
    /// Backup's OWN internal token policy (`managedTimestampToken`, same-module
    /// reuse — never re-implemented here), excluding foreign/loose files
    /// exactly as `keepLatest` excludes them. An unreadable root counts 0.
    private static func managedBackupCount(in backupsRoot: URL) -> Int {
        let fm = FileManager.default
        var count = 0
        guard let folders = try? fm.contentsOfDirectory(
            at: backupsRoot, includingPropertiesForKeys: nil, options: []) else { return 0 }
        for folder in folders {
            var folderIsDirectory: ObjCBool = false
            guard fm.fileExists(
                    atPath: folder.path(percentEncoded: false), isDirectory: &folderIsDirectory),
                  folderIsDirectory.boolValue,
                  let entries = try? fm.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: nil, options: [])
            else { continue }
            for entry in entries {
                var entryIsDirectory: ObjCBool = false
                if BackupManager.managedTimestampToken(ofFileName: entry.lastPathComponent) != nil,
                   fm.fileExists(
                       atPath: entry.path(percentEncoded: false), isDirectory: &entryIsDirectory),
                   !entryIsDirectory.boolValue {
                    count += 1
                }
            }
        }
        return count
    }
}
