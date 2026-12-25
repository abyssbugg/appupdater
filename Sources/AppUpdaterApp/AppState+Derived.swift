import Foundation
import AppUpdaterCore

extension AppState {
    // MARK: Derived surfaces for the two views

    /// Menu-bar data (pure transform over rows + snapshot; recomputed per
    /// render — MenuData never caches or polls).
    var menuData: MenuData {
        MenuData(appRowSummary: list.rows, schedule: schedule, now: Date())
    }

    /// Pending app updates shown in the Apps tab (system apps are excluded;
    /// community updates follow the badge-count preference).
    var pendingAppRows: [AppRow] {
        let rows = list.rows.filter { !$0.app.isSystemApp && $0.updateAvailable }
        guard !preferences.includesAPIUpdatesInBadgeCount else { return rows }
        return rows.filter { $0.check?.resolved?.source != .community }
    }

    /// Pending app updates that need the user's help (Open…, Terminal, etc.).
    var pendingNeedHelpCount: Int {
        pendingAppRows.filter { !canUpdate($0) }.count
    }

    /// True when the row can be updated in place: either the verified
    /// in-app chain accepts it, or Homebrew manages the app and its installed
    /// cask is outdated (Updatest's Homebrew Update path).
    func canUpdate(_ row: AppRow) -> Bool {
        guard preferences.hasAppManagementPermission else { return false }
        if row.canUpdateInApp { return true }
        if isSparkleManagedUpdate(row) { return true }
        guard row.updateAvailable, !row.app.isMacAppStore else { return false }
        if let cask = installedHomebrewCask(for: row), cask.isOutdated { return true }
        return false
    }

    /// True when the row is a Homebrew-managed app whose installed cask is
    /// outdated (the Update action should run Homebrew, not the direct chain).
    func isHomebrewManagedUpdate(_ row: AppRow) -> Bool {
        guard row.updateAvailable, !row.app.isMacAppStore else { return false }
        return installedHomebrewCask(for: row)?.isOutdated == true
    }

    /// Updatest's button label: Homebrew casks that need sudo say
    /// "Update (With Password)" because the command asks for the Mac password.
    func updateActionTitle(for row: AppRow) -> String {
        if let cask = installedHomebrewCask(for: row), cask.requiresSudo {
            return "Update (With Password)"
        }
        if let info = row.check?.resolved,
           info.isPackage == true || info.adoptionRequiresSudo == true {
            return "Update (With Password)"
        }
        return "Update"
    }

    /// Per-app override for Homebrew version-mismatch updates.
    func unverifiedPreference(for bundleID: String) -> UnverifiedUpdatePreference {
        preferences.unverifiedPreference(for: bundleID)
    }

    func setUnverifiedPreference(_ preference: UnverifiedUpdatePreference, for bundleID: String) {
        preferences.setUnverifiedPreference(preference, for: bundleID)
        persistPreferences()
    }

    /// All outdated Homebrew packages (the Packages sidebar badge).
    var outdatedPackages: [HomebrewPackage] {
        homebrewSnapshot?.outdated ?? []
    }

    /// Package updates counted in the menu bar: formulae plus casks that are
    /// not already represented by a pending app row (Updatest's menu bar
    /// shows the two non-app package updates, not the app casks again).
    var menuBarPackageUpdates: [HomebrewPackage] {
        let pendingTokens = Set(pendingAppRows.compactMap { $0.check?.resolved?.caskToken?.lowercased() })
        let pendingNames = Set(pendingAppRows.map { $0.app.name.lowercased() })
        let pendingPaths = Set(pendingAppRows.map { $0.app.path })
        return outdatedPackages.filter { package in
            if package.kind == .formula { return true }
            if pendingTokens.contains(package.name.lowercased()) { return false }
            if pendingNames.contains(package.name.lowercased()) { return false }
            if package.appPaths.contains(where: { pendingPaths.contains($0) }) { return false }
            return true
        }.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    /// System updates with an available version (current macOS is excluded).
    var pendingSystemEntries: [SystemUpdateEntry] {
        (systemSnapshot?.entries ?? [])
            .filter { $0.version != nil }
            .sorted { $0.title.lowercased() < $1.title.lowercased() }
    }

    /// Total pending updates for the menu bar and Dock badge.
    var pendingUpdateCount: Int {
        pendingAppRows.count + menuBarPackageUpdates.count + pendingSystemEntries.count
    }

    /// Coordinator-owned classification for the menu's `.currentApps`
    /// section — exactly the one MenuData deliberately refuses to guess:
    /// ONLY `verdict == "current"` rows count as up to date. Rule-muted
    /// update claims and failed/unknown verdicts are excluded (honest
    /// neither-pending-nor-current stance, stated in MenuData's docs).
    var upToDateCount: Int {
        list.rows.filter { $0.check?.verdict == "current" }.count
    }

    func autoCheckBundleIDs() -> [String] {
        list.rows.filter { $0.decision.autoCheck }.map { $0.app.bundleIdentifier }
    }

    /// apps keep their check; new, moved, or self-updated apps get an
    /// unchecked placeholder. No source is consulted (LOCKED decision 13).
    func carriedChecks(for apps: [InstalledApp]) -> [UpdateCheck] {
        let carried = CheckCarryOver.carry(previousChecks: lastChecks, previousApps: lastApps, newApps: apps)
        return zip(apps, carried).map { app, check in check ?? UpdateCheck(app: app, candidates: [], resolved: nil) }
    }

    func pipelineRows() async throws -> [AppRow] {
        isChecking = true
        isFindingApps = true
        defer {
            isChecking = false
            isFindingApps = false
        }
        let apps = try await ProductionAppScanner().scan(directoryURLs: effectiveScanDirectories())
        isFindingApps = false
        let result = await UpdateCheckEngine(
            sources: await checkSources(),
            manualSource: manualSourceResolver.engineResolver(
                session: proxySession.session, githubCacheDirectory: appSupportDirectory),
            verifiedInstalls: VerifiedInstallLedger(directory: appSupportDirectory),
            feedDerivation: FeedDerivationResolver { app in
                SparkleFeedDerivation.candidateFeeds(appBundlePath: app.path)
            }
        ).checkAllWithMetrics(apps: apps)
        let checks = result.checks
        if let slowest = result.metrics.slowestApp {
            let ms = Int((slowest.duration * 1000).rounded())
            consoleLog.append(
                "Check batch: \(apps.count) apps, slowest \(slowest.appName) (\(ms) ms)",
                level: .info)
        }
        lastApps = apps
        lastChecks = checks
        persistLastChecks()
        return await rules.evaluate(apps: apps, checks: checks)
    }

}
