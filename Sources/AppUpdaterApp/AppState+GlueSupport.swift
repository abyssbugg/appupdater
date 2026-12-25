// AppState+GlueSupport.swift — bulk extracted from AppState.swift for
// file-length lint (2026-11-04), following the Decision14 pattern: everything
// that does NOT write a published property lives here; the class body keeps
// the thin wrappers that assign ``notificationsState`` / ``actionError`` /
// the glue-flow receipts (private(set) setters are file-scoped). Behavior is
// moved VERBATIM — no semantics changed: the notification posting path, the
// notification-action routing, the source roster, and the glue-flow engines
// (adopt decision, vendor watch poll, rule-pack reads).

import AppKit
import Foundation
import AppUpdaterCore
import UserNotifications

extension AppState {

    // MARK: Notifications (moved verbatim from the class body)

    /// The notification content for one fire's plan (pure). nil = post
    /// nothing (the planner's empty-passive-summary defense).
    static func notificationContent(
        for plan: NotificationActionPlanner.Plan
    ) -> UNMutableNotificationContent? {
        let content = UNMutableNotificationContent()
        switch plan {
        case .actionableSingleApp(let name, let bundleID):
            content.title = "Update available: \(name)"
            content.body =
                "AppUpdater found a newer version of \(name) — nothing installs by itself."
            content.categoryIdentifier = NotificationActionIDs.categoryPendingUpdate
            content.userInfo = NotificationActionIDs.pendingUpdateUserInfo(
                appName: name, bundleID: bundleID)
        case .passiveSummary(let names):
            // The decider never yields empty news; this guard is the
            // planner's total-function defense — post nothing rather than a
            // fake summary.
            guard !names.isEmpty else { return nil }
            content.title = "AppUpdater: \(names.count) app updates available"
            content.body = AppState.summaryLine(for: names)
        }
        return content
    }

    /// The shared authorization + posting path for every local notification
    /// (summary or actionable). Ask-per-fire keeps the flow boring and the
    /// honesty surface single-purpose: the returned text is the VERBATIM
    /// outcome for ``notificationsState`` (denial is NOT success — no fake
    /// green); nil = posted clean.
    static func postLocal(_ content: UNMutableNotificationContent) async -> String? {
        let center = UNUserNotificationCenter.current()
        let granted: Bool
        do {
            granted = try await center.requestAuthorization(options: [.alert])
        } catch {
            return "notification authorization failed — \(error)"
        }
        guard granted else {
            return "macOS denied notification permission — enable it in System Settings"
        }
        do {
            try await center.add(
                UNNotificationRequest(
                    identifier: UUID().uuidString,
                    content: content,
                    trigger: nil))
            return nil
        } catch {
            return "notification posting failed — \(error)"
        }
    }

    /// Idempotent registration of the frozen actionable category (once at
    /// launch, before any fire can post).
    static func registerNotificationCategories() {
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(
                identifier: NotificationActionIDs.categoryPendingUpdate,
                actions: [
                    UNNotificationAction(
                        identifier: NotificationActionIDs.actionOpen,
                        title: "Open AppUpdater",
                        options: [.foreground]),
                    UNNotificationAction(
                        identifier: NotificationActionIDs.actionStageInstall,
                        title: "Update",
                        options: []),
                ],
                intentIdentifiers: [],
                options: []),
        ])
    }

    /// Builds the response delegate wired back into the class body's handler
    /// (the class body keeps the delegate reference alive).
    func makeNotificationActionDelegate() -> NotificationResponseDelegate {
        NotificationResponseDelegate { [weak self] outcome in
            self?.handleNotificationAction(outcome)
        }
    }

    /// Routes a notification response's outcome. Every branch routes through
    /// the EXISTING consent boundary — nothing here downloads, installs, or
    /// executes anything. Returns the ``actionError`` text for the
    /// vanished-row branch (nil otherwise; never a silent no-op, never a
    /// fabricated success):
    /// - `.openMainWindow` → ``openMainWindowFromNotification()``.
    /// - `.stageInstall` → ``requestInstall(bundleID:)`` ONLY when the app
    ///   is still in the current rows.
    /// - `.ignored` → executes nothing.
    func routeNotificationAction(
        _ outcome: NotificationActionRouter.Outcome
    ) -> String? {
        switch outcome {
        case .openMainWindow:
            openMainWindowFromNotification()
            return nil
        case .stageInstall(let bundleID, let appName):
            if list.rows.contains(where: { $0.app.bundleIdentifier == bundleID }) {
                Task { await requestInstall(bundleID: bundleID) }
                return nil
            }
            return "Update for \(appName): it is no longer in the current list — run a check and update it from the window."
        case .ignored:
            return nil
        }
    }

    /// The notification actions' window opening. ``mainWindowOpener`` (the
    /// SwiftUI seam) wins when wired; otherwise the AppKit fallback brings
    /// the EXISTING main window forward (the scene presents it at launch —
    /// the normal case). Honest limitation: neither path can recreate a
    /// window the user closed, because `openWindow(id:)` lives in view
    /// context only — see ``mainWindowOpener``'s doc.
    func openMainWindowFromNotification() {
        NSApp.activate(ignoringOtherApps: true)
        if let opener = mainWindowOpener {
            opener()
            return
        }
        if let window = NSApp.windows.first(where: { $0.title == "AppUpdater" }) {
            window.makeKeyAndOrderFront(nil)
        }
    }

    /// The summary line (pure): up to ~5 names, then an honest "…" (the
    /// title already carries the exact count, so the ellipsis hides nothing
    /// the user cannot read in the window list — the count is stated, the
    /// rest is the stable sorted order).
    static func summaryLine(for names: [String]) -> String {
        let displayLimit = 5
        let shown = names.prefix(displayLimit).joined(separator: ", ")
        return names.count > displayLimit ? shown + ", …" : shown
    }

    // MARK: Source roster (moved verbatim; ``caskIndexStore`` is internal)

    /// The check sources for one engine run: whole-index cask (loaded first,
    /// per its own contract) with an honest fallback to the per-token
    /// pipeline, then the remaining tiers.
    func checkSources() async -> [any UpdateSource] {
        var sources: [any UpdateSource] = []
        await loadHomebrewPackages()
        if let snapshot = homebrewSnapshot {
            sources.append(HomebrewInstalledSource(snapshot: snapshot))
        }
        let cached = await caskIndexStore.loadCachedRecords()
        if cached {
            caskIndexRefreshedAt = await caskIndexStore.lastRefreshAt
            sources.append(CaskIndexSource(store: caskIndexStore))
            Task { [store = caskIndexStore] in
                _ = await store.ensureLoaded()
            }
        } else {
            let revalidated = await caskIndexStore.ensureLoaded()
            var indexUsable = revalidated
            if !indexUsable {
                indexUsable = await caskIndexStore.isLoaded
            }
            caskIndexRefreshedAt = await caskIndexStore.lastRefreshAt
            if indexUsable {
                sources.append(CaskIndexSource(store: caskIndexStore))
            } else {
                sources.append(CaskSource(session: proxySession.session))
            }
        }
        sources.append(SparkleSource(session: proxySession.session, channelOverrides: channelOverrides))
        if preferences.enableMASUpdates {
            sources.append(MASSource(session: proxySession.session))
        }
        if preferences.enableGitHubUpdates {
            let tokenProvider: @Sendable () -> String? = { [store = githubTokenStore] in
                (try? store.load()) ?? nil
            }
            sources.append(GithubSource(
                directory: appSupportDirectory,
                session: proxySession.session,
                tokenProvider: tokenProvider,
                pageFirst: true))
        }
        sources.append(VendorAPISource(session: proxySession.session))
        if preferences.enableElectronUpdates {
            sources.append(ElectronSource(session: proxySession.session))
        }
        if let url = URL(string: preferences.communityFeedURL),
           url.scheme?.lowercased() == "https" {
            sources.append(CommunityVersionSource(
                feedURL: url,
                session: proxySession.session,
                cache: communityCache))
        }
        return sources
    }

    // MARK: Adopt flow (bulk; thin class-body publisher)

    /// The adopt flow outcome for one row: a catalog FLOW failure (text for
    /// ``AppState/lastAdoptError``) or the gate's verbatim decision.
    enum AdoptFlowResult {
        case catalogFailure(String)
        case decision(MASAdoptDecision)
    }

    /// Runs the adopt decision for one row through the production resolver,
    /// honoring the engine's LOAD CONTRACT (`ensureLoaded()` BEFORE
    /// resolution — an unloaded store would report a false ".none → no-cask"
    /// refusal with a certainty it does not have). A catalog that cannot
    /// load is a FLOW failure, never a fabricated gate refusal.
    func performAdoptFlow(row: AppRow, force: Bool = false) async -> AdoptFlowResult {
        let catalogLoaded = await caskIndexStore.ensureLoaded()
        guard catalogLoaded, await caskIndexStore.isLoaded else {
            let storeError = await caskIndexStore.lastError
            return .catalogFailure(
                "cask catalog unavailable — the adoption gate refuses to judge "
                    + "\(row.app.name) without it" + (storeError.map { " (\($0))" } ?? ""))
        }
        return .decision(await adoptDecision(for: row, resolver: .store(caskIndexStore), force: force))
    }

    // MARK: Vendor watch (bulk; thin class-body publisher)

    /// Polls the staged vendor flow's watch target until the expected bundle
    /// appears (or the watch reports honestly), refreshing the installed
    /// list on appearance. Purely OBSERVATIONAL: the watch is a read-only
    /// filesystem probe and the refresh is the scan-only inventory path —
    /// it NEVER triggers checks, installs or schedule changes (LOCKED
    /// decision 13 discipline for anything filesystem-driven). Returns the
    /// verbatim final status line for ``AppState/vendorWatchStatus``.
    func runVendorWatchPoll(
        target: PostInstallWatchTarget, label: String
    ) async -> String {
        let report = await PostInstallRescan.watch(
            target: target, pollInterval: 2, timeout: 600)
        switch report.outcome {
        case .appeared(let path, _):
            await refreshInventoryOnly()
            return "New bundle appeared at \(path) — the installed list was refreshed."
        case .timedOut:
            return "Watch timed out after 10 minutes without \(label) appearing — the vendor "
                + "installer may write elsewhere; run a check later. Nothing was guessed."
        case .probeFailed(let reason):
            return "Watch probe failed: \(reason)"
        }
    }

    // MARK: Rule packs (bulk; thin class-body publishers)

    /// Reads the pack list from the store (throws the store's clean-text
    /// error — never a fake-empty list).
    func readRulePacks() throws -> [StoredRulePack] {
        try rulePackStore.packs()
    }

    /// Verifies + imports one rule-pack file. Trust anchor: the SAME EdDSA
    /// public key embedded in THIS app bundle (Info.plist SUPublicEDKey) —
    /// one trust domain per the engine's contract. Success carries the
    /// import receipt note; failure the verbatim error. Either way a refusal
    /// or a failed persistence applied ZERO rules.
    enum RulePackImportOutcome {
        case imported(note: String)
        case failed(text: String)
    }

    func importRulePackChecked(at url: URL) async -> RulePackImportOutcome {
        guard let keyBase64 = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
              let key = RulePackPublicKey(base64Encoded: keyBase64) else {
            return .failed(text: "this app bundle carries no usable SUPublicEDKey — rule packs "
                + "cannot be verified (the trust anchor is the app's own embedded key)")
        }
        switch SignedRulePackLoader.load(fileAt: url, verifyingWith: key) {
        case .failure(let refusal):
            return .failed(text: "rule pack refused — ZERO rules applied: \(refusal)")
        case .success(let pack):
            do {
                try rulePackStore.apply(pack, importedAt: Date())
                let note = "Verified + imported from \(url.lastPathComponent): "
                    + "\(pack.caskAliases.count) alias(es), \(pack.caskTokenPins.count) pin(s)"
                    + (pack.unconsumedPayloadKeys.isEmpty
                        ? ""
                        : "; unconsumed payload keys (signature-covered, not acted on): "
                            + pack.unconsumedPayloadKeys.joined(separator: ", "))
                return .imported(note: note)
            } catch {
                // Verified but not persisted: the consumers never see a
                // failed store, so zero rules are live.
                return .failed(text: "the pack VERIFIED but persistence failed — ZERO rules "
                    + "applied: \(error)")
            }
        }
    }

    /// Removes one imported pack (idempotent; the store contract).
    func removeRulePackChecked(sourceFile: String) throws {
        try rulePackStore.remove(sourceFile: sourceFile)
    }

    /// MAS→Homebrew adoption for a Store row (glue-wiring completion):
    /// runs the engine's adopt gate and publishes the verbatim decision.
    /// An eligible decision's OWNER-RUN command rides the SAME pasteboard +
    /// display surface as the staged-PKG command (``lastInstallCommand``).
    /// AppUpdater never executes brew; force is not offered from a click.
    /// (Thin wrapper; the flow bulk lives in AppState+GlueSupport.swift.)
    func requestAdopt(bundleID: String, force: Bool = false) async {
        guard adoptInFlightBundleID == nil else { return }
        guard let row = list.rows.first(where: { $0.app.bundleIdentifier == bundleID }) else {
            return
        }
        adoptInFlightBundleID = bundleID
        defer { adoptInFlightBundleID = nil }
        // A fresh attempt clears the previous decision/error for this row —
        // the card shows the CURRENT truth, never a stale receipt.
        lastAdoptDecision = nil
        lastAdoptDecisionBundleID = bundleID
        lastAdoptError = nil
        switch await performAdoptFlow(row: row, force: force) {
        case .catalogFailure(let text):
            lastAdoptError = text
        case .decision(let decision):
            lastAdoptDecision = decision
            if let command = decision.stagedCommand {
                lastInstallCommand = command
                lastInstallBundleID = bundleID
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(command, forType: .string)
            }
        }
    }

    /// VENDOR-INSTALLER BRANCH watch (thin wrapper; the poll bulk lives in
    /// AppState+GlueSupport.swift — observational only, LOCKED decision 13).
    func requestVendorWatch() async {
        guard !vendorWatchInFlight else { return }
        guard let staging = lastInstallOutcome?.vendorFlow?.staging else { return }
        vendorWatchInFlight = true
        defer { vendorWatchInFlight = false }
        vendorWatchStatus = "Watching \(staging.expectedInstallDirectory) for "
            + "\(staging.expectedAppBundleName)…"
        vendorWatchStatus = await runVendorWatchPoll(target: staging.watch, label: staging.expectedAppBundleName)
    }

    /// Menu "View Details": open the window with this row preselected.
    func showDetails(bundleID: String) {
        if let row = list.rows.first(where: { $0.app.bundleIdentifier == bundleID }) {
            list.select(row.id)
        }
    }

    /// Rule-pack surface (thin wrappers; bulk in AppState+GlueSupport.swift).
    /// A store that cannot be read surfaces its clean-text error — never a
    /// fake-empty list; a refused pack or a failed persistence applies ZERO
    /// rules and says so verbatim.
    func reloadRulePacks() {
        do {
            rulePacks = try readRulePacks()
            rulePacksError = nil
        } catch {
            rulePacks = []
            rulePacksError = "\(error)"
        }
    }

    func importRulePack(at url: URL) async {
        rulePackImportNote = nil
        switch await importRulePackChecked(at: url) {
        case .imported(let note):
            reloadRulePacks()
            rulePackImportNote = note
            rulePacksError = nil
        case .failed(let text):
            rulePacksError = text
        }
    }

    func removeRulePack(sourceFile: String) {
        rulePackImportNote = nil
        do {
            try removeRulePackChecked(sourceFile: sourceFile)
            reloadRulePacks()
            rulePacksError = nil
        } catch {
            rulePacksError = "\(error)"
        }
    }

}
