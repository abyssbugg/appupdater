import SwiftUI
import AppKit
import AppUpdaterCore

/// Updatest parity surfaces: preferences, ignores, notes, console, launch at
/// login, GitHub token, sudo Touch ID status, Homebrew packages, system
/// updates, community sharing, and app actions.
extension AppState {

    // MARK: Preferences

    func persistPreferences() {
        do {
            try preferencesStore.save(preferences)
            preferencesError = nil
        } catch {
            preferencesError = "app_preferences.json save failed: " + String(describing: error)
        }
    }

    func resetPreferences() {
        preferences = AppPreferences()
        persistPreferences()
        applyAppearance()
        consoleLog.setMaxEntries(preferences.maxLogEntries)
        lastActionMessage = "Preferences reset to defaults."
    }

    func applyAppearance() {
        _ = NSApplication.shared
        switch preferences.appearance {
        case .auto:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }

    // MARK: Ignore / skip store

    func loadIgnoreEntries() async {
        do {
            ignoreEntries = try ignoreStore.load()
            ignoreError = nil
        } catch {
            ignoreEntries = []
            ignoreError = String(describing: error)
        }
        applyHomebrewIgnoreFlags()
    }

    func applyHomebrewIgnoreFlags() {
        guard let snapshot = homebrewSnapshot else { return }
        homebrewSnapshot = snapshot.applying(ignoreEntries: ignoreEntries)
    }

    func addIgnore(
        kind: IgnoreKind,
        target: String,
        version: String? = nil,
        durationSeconds: TimeInterval? = nil
    ) async {
        let expires = durationSeconds.map { Date().addingTimeInterval($0) }
        do {
            ignoreEntries = try ignoreStore.add(IgnoreEntry(
                kind: kind,
                target: target,
                version: version,
                expiresAt: expires))
            ignoreError = nil
            lastActionMessage = kind.title + " for " + target
        } catch {
            ignoreError = String(describing: error)
        }
        applyHomebrewIgnoreFlags()
    }

    func removeIgnore(id: String) async {
        do {
            ignoreEntries = try ignoreStore.remove(id: id)
            ignoreError = nil
        } catch {
            ignoreError = String(describing: error)
        }
        applyHomebrewIgnoreFlags()
    }

    func clearIgnored(kind: IgnoreKind) async {
        do {
            ignoreEntries = try ignoreStore.removeAll(kind: kind)
            ignoreError = nil
        } catch {
            ignoreError = String(describing: error)
        }
        applyHomebrewIgnoreFlags()
    }

    func categoryContext() -> AppCategoryContext {
        let manual = (try? manualSourceStore.pins()) ?? []
        let pinnedCasks = Set((homebrewSnapshot?.casks ?? []).filter(\.isPinned).map(\.name))
        let pinnedFormulae = Set((homebrewSnapshot?.formulae ?? []).filter(\.isPinned).map(\.name))
        let homebrewBundleIDs = Set(list.rows.filter { isInstalledViaHomebrew($0) }.map(\.app.bundleIdentifier))
        return AppCategoryContext(
            ignoreEntries: ignoreEntries,
            manualBundleIDs: Set(manual.map(\.bundleID)),
            apiBundleIDs: [],
            pinnedCasks: pinnedCasks,
            pinnedFormulae: pinnedFormulae,
            homebrewBundleIDs: homebrewBundleIDs,
            now: Date())
    }

    func isRowIgnored(_ row: AppRow) -> Bool {
        row.isIgnored(in: categoryContext())
    }

    func isRowSkipped(_ row: AppRow) -> Bool {
        row.isSkipped(in: categoryContext())
    }

    // MARK: Notes

    func loadNotes() async {
        appNotes = notesStore.load()
    }

    func noteText(for bundleID: String) -> String {
        appNotes[bundleID]?.text ?? ""
    }

    func setNote(bundleID: String, text: String) async {
        do {
            appNotes = try notesStore.setNote(bundleID: bundleID, text: text)
            notesError = nil
        } catch {
            notesError = String(describing: error)
        }
    }

    // MARK: Console

    func log(_ message: String, level: ConsoleLogLevel = .info) {
        consoleLog.append(message, level: level)
        consoleRevision += 1
    }

    func clearConsole() {
        consoleLog.clear()
        consoleRevision += 1
    }

    func copyConsoleLog() {
        copyToPasteboard(consoleLog.text())
        lastActionMessage = "Console log copied to clipboard."
    }

    func saveConsoleLog(to url: URL) {
        do {
            try consoleLog.startSaving(to: url)
            consoleSaving = true
            consoleLogURL = url
            lastActionMessage = "Saving console logs to " + url.path
        } catch {
            lastActionMessage = "Could not save console logs: " + String(describing: error)
        }
    }

    func stopSavingConsoleLog() {
        consoleLog.stopSaving()
        consoleSaving = false
        consoleLogURL = nil
        lastActionMessage = "Stopped saving console logs."
    }

    // MARK: Launch at login

    func refreshLaunchAtLoginStatus() async {
        launchAtLoginStatus = launchAtLoginService.status()
    }

    func setLaunchAtLogin(_ enabled: Bool) async {
        do {
            if enabled {
                try launchAtLoginService.enable()
            } else {
                try launchAtLoginService.disable()
            }
            launchAtLoginStatus = launchAtLoginService.status()
            preferences.launchAtLogin = enabled
            persistPreferences()
            lastActionMessage = enabled ? "Launch at login enabled." : "Launch at login disabled."
        } catch {
            lastActionMessage = "Launch at login change failed: " + String(describing: error)
        }
    }

    // MARK: GitHub token

    func refreshGitHubTokenStatus() async {
        let token = (try? githubTokenStore.load()) ?? nil
        hasGitHubToken = !(token ?? "").isEmpty
    }

    func saveGitHubToken(_ token: String) async {
        let validation = await githubTokenStore.validate(token, session: proxySession.session)
        switch validation {
        case .valid(let login):
            do {
                try githubTokenStore.save(token)
                hasGitHubToken = true
                githubTokenStatus = login.map { "GitHub token saved in Keychain (signed in as " + $0 + ")." }
                    ?? "GitHub token saved in Keychain."
            } catch {
                githubTokenStatus = "GitHub accepted this token, but it could not be saved in your Keychain: " + String(describing: error)
            }
        case .invalid:
            githubTokenStatus = "GitHub did not accept this token. Check it was copied in full and has not expired."
        case .unreachable(let reason):
            githubTokenStatus = "Could not reach GitHub to check this token: " + reason
        }
    }

    func deleteGitHubToken() async {
        do {
            try githubTokenStore.delete()
            hasGitHubToken = false
            githubTokenStatus = "GitHub token removed from Keychain."
        } catch {
            githubTokenStatus = "Could not remove the token from your Keychain: " + String(describing: error)
        }
    }

    // MARK: Sudo Touch ID

    func refreshSudoTouchIDStatus() async {
        sudoTouchIDStatus = sudoTouchIDService.status()
    }

    func copySudoTouchIDCommand(enable: Bool) {
        copyToPasteboard(sudoTouchIDService.stagedCommand(enable: enable))
        sudoTouchIDMessage = enable
            ? "Enable command copied. Run it in Terminal; macOS will ask for your administrator password."
            : "Disable command copied. Run it in Terminal; macOS will ask for your administrator password."
    }

    // MARK: Homebrew packages

    func loadHomebrewPackages() async {
        if let existing = homebrewLoadTask {
            await existing.value
            return
        }
        homebrewLoading = true
        let service = homebrewService
        let entries = ignoreEntries
        let task = Task { [weak self] in
            let snapshot = await service.snapshot()
            guard let self else { return }
            self.homebrewSnapshot = snapshot.applying(ignoreEntries: entries)
            self.homebrewCheckedAt = Date()
            self.homebrewError = snapshot.errors.isEmpty ? nil : snapshot.errors.joined(separator: "\n")
            self.updateDockBadge()
            self.log("Homebrew packages refreshed: " + String(snapshot.formulae.count) + " formulae, "
                + String(snapshot.casks.count) + " casks, " + String(snapshot.outdated.count) + " outdated.")
            self.homebrewLoading = false
            self.homebrewLoadTask = nil
        }
        homebrewLoadTask = task
        await task.value
    }

    func runHomebrewAction(_ action: HomebrewAction, package: HomebrewPackage? = nil) async {
        guard homebrewActionInFlight == nil else { return }
        if let package, package.hasManualInstaller, action == .update {
            if let raw = package.downloadURL, let url = URL(string: raw) {
                openURL(url)
                lastActionMessage = "Homebrew can't update this cask because it only provides an installer you run yourself. Opened the download page."
            } else {
                lastActionMessage = "Homebrew can't update this cask because it only provides an installer you run yourself. Download and run this update's installer."
            }
            return
        }
        if let package, package.requiresSudo,
           [.update, .reinstall, .uninstall, .adopt, .unadopt, .sync, .repair].contains(action) {
            let command = homebrewService.commandPreview(for: action, package: package)
            copyToPasteboard(command)
            lastInstallCommand = command
            lastInstallPackageID = package.id
            lastActionMessage = "This Homebrew update needs your administrator password — the command was copied to the clipboard."
            return
        }
        homebrewActionInFlight = package?.id ?? action.rawValue
        defer { homebrewActionInFlight = nil }
        let result = await homebrewService.execute(action, package: package)
        homebrewOutput = result
        if result.succeeded {
            homebrewError = nil
            lastActionMessage = "Homebrew: " + result.command + " completed."
            log("Homebrew command succeeded: " + result.command)
        } else {
            homebrewError = result.output.isEmpty ? "Homebrew command failed: " + result.command : result.output
            log("Homebrew command failed: " + result.command + " — " + result.output, level: .error)
        }
        await loadHomebrewPackages()
    }

    /// Stages one combined `brew upgrade` command for a batch of packages
    /// that need the administrator password (Updatest asks for it once).
    func stageHomebrewBatchUpdate(_ packages: [HomebrewPackage]) {
        guard !packages.isEmpty else { return }
        let command = homebrewService.batchUpdateCommand(for: packages)
        copyToPasteboard(command)
        lastInstallCommand = command
        lastInstallPackageID = nil
        lastActionMessage = "These updates need your administrator password. You'll only be asked for it once. The command was copied to the clipboard."
    }

    func runHomebrewCleanup() async {
        await runHomebrewAction(.cleanup)
    }

    func runHomebrewDoctor() async {
        await runHomebrewAction(.doctor)
    }

    func runHomebrewUpdate() async {
        await runHomebrewAction(.updateHomebrew)
    }

    func exportBrewfile() async {
        guard homebrewActionInFlight == nil else { return }
        homebrewActionInFlight = HomebrewAction.exportBrewfile.rawValue
        defer { homebrewActionInFlight = nil }
        let result = await homebrewService.execute(.exportBrewfile)
        homebrewOutput = result
        if result.succeeded {
            copyToPasteboard(result.stdout)
            lastActionMessage = "Brewfile copied to clipboard."
        } else {
            homebrewError = result.output.isEmpty ? "Brewfile export failed." : result.output
        }
    }

    // MARK: System updates

    func loadSystemUpdates() async {
        guard !systemLoading else { return }
        systemLoading = true
        defer { systemLoading = false }
        let report = await systemUpdateService.check()
        systemSnapshot = report
        systemCheckedAt = Date()
        systemError = report.errors.isEmpty ? nil : report.errors.joined(separator: "\n")
        updateDockBadge()
        log("System updates checked: " + String(report.entries.count) + " item(s).")
    }

    func runSystemUpdate(_ entry: SystemUpdateEntry) async {
        if entry.canExecuteInApp {
            guard systemActionInFlight == nil else { return }
            systemActionInFlight = entry.id
            defer { systemActionInFlight = nil }
            let result = await systemUpdateService.executeHomebrewSelfUpdate()
            homebrewOutput = result
            if result.succeeded {
                homebrewSelfUpdateAt = Date()
                homebrewSelfUpdateVersion = entry.version ?? entry.installedVersion
                lastActionMessage = "Homebrew updated."
                log("Homebrew self-update succeeded.")
            } else {
                systemError = result.output.isEmpty ? "Homebrew update failed." : result.output
                log("Homebrew self-update failed: " + result.output, level: .error)
            }
            await loadSystemUpdates()
        } else {
            copyToPasteboard(entry.installCommand)
            lastActionMessage = "Install command copied. Run it in Terminal."
        }
    }

    func copySystemCommand(_ entry: SystemUpdateEntry) {
        copyToPasteboard(entry.installCommand)
        lastActionMessage = "Command copied to clipboard."
    }

    func openSoftwareUpdateSettings() {
        if let url = systemUpdateService.openSoftwareUpdateSettingsURL() {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Community sharing

    func shareCommunityVersions() async {
        guard preferences.communityShareEnabled else {
            communityShareStatus = "Turn on anonymous version sharing first."
            return
        }
        guard let endpoint = URL(string: preferences.communityShareEndpoint),
              endpoint.scheme?.lowercased() == "https" else {
            communityShareStatus = "Set an HTTPS sharing endpoint first."
            return
        }
        guard !communityShareInFlight else { return }
        communityShareInFlight = true
        defer { communityShareInFlight = false }
        let apps = list.rows.compactMap { row -> CommunitySharePayload.AppVersion? in
            guard let version = row.app.shortVersion, !version.isEmpty else { return nil }
            return CommunitySharePayload.AppVersion(
                bundleIdentifier: row.app.bundleIdentifier,
                version: version,
                build: row.app.bundleVersion)
        }
        let payload = CommunitySharePayload(apps: apps)
        do {
            let status = try await CommunityVersionSharer(session: proxySession.session)
                .share(payload: payload, endpoint: endpoint)
            communityShareStatus = "Shared " + String(apps.count) + " anonymous app versions (HTTP " + String(status) + ")."
            log("Community version sharing succeeded: " + String(apps.count) + " apps.")
        } catch {
            communityShareStatus = "Share failed: " + String(describing: error)
            log("Community version sharing failed: " + String(describing: error), level: .error)
        }
    }

    // MARK: App actions

    func copyToPasteboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    func stageCommand(_ command: String, bundleID: String? = nil) {
        copyToPasteboard(command)
        lastInstallCommand = command
        if let bundleID { lastInstallBundleID = bundleID }
        lastActionMessage = "Command copied to clipboard. Run it in Terminal."
    }

    func openURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func openApp(path: String) {
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: path),
            configuration: NSWorkspace.OpenConfiguration())
    }

    func runInTerminal(_ command: String, bundleID: String? = nil) {
        lastInstallCommand = command
        if let bundleID { lastInstallBundleID = bundleID }
        if let error = terminalTypingError(for: command) {
            setActionError(error)
        } else {
            lastActionMessage = "Opened Terminal with the command."
        }
    }

    func caskToken(for row: AppRow) -> String? {
        if let token = row.check?.resolved?.caskToken, !token.isEmpty { return token }
        return row.check?.candidates.compactMap(\.caskToken).first { !$0.isEmpty }
    }

    /// The installed Homebrew cask backing this app, matched by artifact path
    /// first and cask token second (including channel-suffixed tokens).
    func installedHomebrewCask(for row: AppRow) -> HomebrewPackage? {
        guard let snapshot = homebrewSnapshot else { return nil }
        let appFile = (row.app.path as NSString).lastPathComponent.lowercased()
        if let byPath = snapshot.casks.first(where: { package in
            package.appPaths.contains { ($0 as NSString).lastPathComponent.lowercased() == appFile }
        }) {
            return byPath
        }
        if let token = caskToken(for: row)?.lowercased() {
            if let exact = snapshot.casks.first(where: { $0.name.lowercased() == token }) { return exact }
            let base = token.split(separator: "@").first.map(String.init) ?? token
            if let byToken = snapshot.casks.first(where: { package in
                let name = package.name.lowercased()
                return name == base || name.hasPrefix(base + "@")
            }) {
                return byToken
            }
        }
        let appName = row.app.name.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !appName.isEmpty else { return nil }
        return snapshot.casks.first { package in
            let base = package.name.lowercased().split(separator: "@").first.map(String.init) ?? package.name.lowercased()
            let normalized = base.filter { $0.isLetter || $0.isNumber }
            return !normalized.isEmpty && normalized == appName
        }
    }

    func isInstalledViaHomebrew(_ row: AppRow) -> Bool {
        installedHomebrewCask(for: row) != nil
    }

    /// True when the matched cask only ships an installer the user runs
    /// themselves (Updatest's manual-installer warning).
    func isManualInstallerCask(for row: AppRow) -> Bool {
        if installedHomebrewCask(for: row)?.hasManualInstaller == true { return true }
        return row.check?.candidates.contains { $0.hasManualInstaller == true } == true
    }

    /// Shared adoption confirmation copy, including Updatest's manual-installer
    /// warning when the cask installs with its own installer.
    func adoptionConfirmationMessage(for row: AppRow?) -> String {
        let name = row?.app.name ?? "this app"
        var message = "Homebrew has a cask for " + name
            + ". Adopting it with that cask lets Homebrew manage the app, and AppUpdater updates it through Homebrew from then on.\n\n"
            + "Adopting won't install " + name + ". Update first to get it now.\n\n"
            + "Make sure this is the cask for " + name
            + ", or adopting may fail or install a second copy."
        if let row, isManualInstallerCask(for: row) {
            message += "\n\n" + name + " installs with its own installer. Unadopt it to stop Homebrew managing it."
        }
        return message
    }

    /// A non-Homebrew app that a cask can adopt (Updatest's Adopt... pill).
    func isAdoptable(_ row: AppRow) -> Bool {
        row.isAdoptable && !isInstalledViaHomebrew(row)
    }

    /// The token Updatest shows under the app name: the installed Homebrew
    /// cask (including channel suffixes like `1password@nightly`) when the app
    /// is Homebrew-managed, else the matched catalog token.
    func displayCaskToken(for row: AppRow) -> String? {
        if let installed = installedHomebrewCask(for: row)?.name, !installed.isEmpty { return installed }
        return caskToken(for: row)
    }

    func appStoreID(for row: AppRow) -> Int? {
        row.check?.resolved?.appStoreID
    }

    func permissions(for row: AppRow) -> [AppPermission] {
        PermissionsService.permissions(forAppAt: row.app.path)
    }

    func versionExplanation(for row: AppRow) -> VersionComparisonExplanation {
        VersionExplanationService.explain(
            installed: row.app.shortVersion,
            latest: row.check?.resolved?.newestShortVersion)
    }

    func managedUpdater(for row: AppRow) -> ManagedUpdaterInfo? {
        ManagedUpdaterDetector.detect(app: row.app, update: row.check?.resolved)
    }

    func debugInfo(for row: AppRow) -> String {
        var lines: [String] = []
        lines.append("App: " + row.app.name)
        lines.append("Bundle ID: " + row.app.bundleIdentifier)
        lines.append("Path: " + row.app.path)
        lines.append("Installed: " + VersionText.installed(row.app))
        if let resolved = row.check?.resolved {
            lines.append("Latest: " + VersionText.newest(resolved) + " (" + resolved.source.rawValue + ")")
        }
        lines.append("Verdict: " + (row.check?.verdict ?? "not checked"))
        lines.append("Sources: " + (row.answeringSourcesText ?? "none"))
        if let team = row.app.signatureTeamID { lines.append("Team ID: " + team) }
        if let feed = row.app.sparkleFeedURL { lines.append("Sparkle feed: " + feed) }
        if let token = caskToken(for: row) { lines.append("Cask: " + token) }
        if let id = appStoreID(for: row) { lines.append("App Store ID: " + String(id)) }
        return lines.joined(separator: "\n")
    }

    func copyDebugInfo(for row: AppRow) {
        copyToPasteboard(debugInfo(for: row))
        lastActionMessage = "Debug info copied to clipboard."
    }

    func requestAdoptAny(row: AppRow, force: Bool = false) async {
        if row.app.isMacAppStore {
            await requestAdopt(bundleID: row.app.bundleIdentifier, force: force)
            return
        }
        guard let token = caskToken(for: row) else {
            lastActionMessage = "No Homebrew cask matched this app."
            return
        }
        if let caskVersion = row.check?.candidates.first(where: { $0.source == .cask })?.newestShortVersion,
           let installed = row.app.shortVersion,
           !installed.isEmpty, !caskVersion.isEmpty {
            let order = VersionOracle().compare(installed, caskVersion)
            if order == .greater {
                lastActionMessage = "Homebrew can't adopt this version yet: it's newer than Homebrew's cask ("
                    + caskVersion + "). Try again once the cask is updated."
                return
            }
            if order == .less {
                lastActionMessage = "Homebrew can't adopt this version. Update it to " + caskVersion
                    + ", the version Homebrew's cask installs, then try again."
                return
            }
        }
        let action = AppActionPlanner.adoptCommand(caskToken: token, force: force)
        stageCommand(action.command ?? "")
        lastActionMessage = action.note
    }

    func requestUnadopt(row: AppRow) async {
        guard let token = caskToken(for: row) else {
            lastActionMessage = "No Homebrew cask matched this app."
            return
        }
        stageCommand(AppActionPlanner.unadoptCommand(caskToken: token).command ?? "")
    }

    func requestSync(row: AppRow) async {
        guard let token = caskToken(for: row) else {
            lastActionMessage = "No Homebrew cask matched this app."
            return
        }
        stageCommand(AppActionPlanner.syncCommand(caskToken: token).command ?? "")
    }

    func requestRepair(row: AppRow) async {
        guard let token = caskToken(for: row) else {
            lastActionMessage = "No Homebrew cask matched this app."
            return
        }
        stageCommand(AppActionPlanner.repairCommand(caskToken: token).command ?? "")
    }

    func requestUninstall(row: AppRow) async {
        let action = AppActionPlanner.uninstallCommand(
            for: row.app,
            caskToken: caskToken(for: row),
            appStoreID: appStoreID(for: row),
            masPath: preferences.customMasPath)
        stageCommand(action.command ?? "", bundleID: row.app.bundleIdentifier)
        lastActionMessage = action.note
    }

    func updateViaHomebrew(row: AppRow) async {
        guard let token = caskToken(for: row) else {
            lastActionMessage = "No Homebrew cask matched this app."
            return
        }
        let package = installedHomebrewCask(for: row) ?? HomebrewPackage(name: token, kind: .cask)
        if package.hasManualInstaller {
            if let raw = package.downloadURL, let url = URL(string: raw) {
                openURL(url)
                lastActionMessage = "Homebrew can't update this app because its cask only provides an installer you run yourself. Opened the download page."
            } else {
                lastActionMessage = "Homebrew can't update this app because its cask only provides an installer you run yourself. Download and run this update's installer."
            }
            return
        }
        if package.requiresSudo {
            stageCommand("brew upgrade --cask " + token)
            lastActionMessage = "This Homebrew update needs your administrator password — the command was copied to the clipboard."
            return
        }
        let terminator = AppTerminator()
        let wasRunning = row.isRunning
        if wasRunning {
            do {
                _ = try await terminator.quit(
                    bundleIdentifier: row.app.bundleIdentifier,
                    timeout: 10,
                    allowForceQuit: forceQuitRunningApps)
            } catch {
                lastActionMessage = "Could not close " + row.app.name + ": " + String(describing: error)
                return
            }
        }
        await runHomebrewAction(.update, package: package)
        if homebrewError == nil {
            if wasRunning {
                _ = try? await terminator.opener(URL(fileURLWithPath: row.app.path))
            }
            await list.refresh()
        }
    }

    func updateViaMAS(row: AppRow) async {
        let id = appStoreID(for: row)
        let mas = AppActionPlanner.masCLIPath(customPath: preferences.customMasPath)
        let mode = MASUpdatePlanner.plan(
            appStoreID: id,
            masPath: mas,
            showTerminalOptions: preferences.showAppStoreOptionsForTerminal,
            suppressTerminalAlert: preferences.suppressTerminalAlert)
        switch mode {
        case .runInTerminal(let command):
            runInTerminal(command, bundleID: row.app.bundleIdentifier)
        case .confirm(let command):
            pendingTerminalAction = PendingTerminalAction(
                title: "Update " + row.app.name + " via Terminal?",
                message: "This will open Terminal and run the update command. If it needs your administrator password, Terminal will ask for it. You can also copy the command and run it yourself.",
                command: command,
                bundleID: row.app.bundleIdentifier,
                appName: row.app.name)
        case .openAppStore(let id):
            if let url = URL(string: "macappstore://apps.apple.com/app/id" + String(id)) {
                openURL(url)
            }
        case .unavailable:
            lastActionMessage = "No App Store ID is known for this app."
        }
    }

    /// True when the row's update comes from the app's own Sparkle feed.
    func isSparkleManagedUpdate(_ row: AppRow) -> Bool {
        guard row.updateAvailable, !row.app.isMacAppStore, row.app.sparkleFeedURL != nil else { return false }
        if row.check?.resolved?.source == .sparkle { return true }
        return managedUpdater(for: row)?.kind == .sparkle
    }

    /// Triggers the target app's own Sparkle updater (click-driven only).
    @discardableResult
    func triggerSparkleUpdate(for row: AppRow) async -> Bool {
        setActionError(nil)
        do {
            try sparkleTrigger.trigger(appURL: URL(fileURLWithPath: row.app.path))
            lastActionMessage = "Started Sparkle update for " + row.app.name + "."
            return true
        } catch {
            let message = error.localizedDescription
            lastActionMessage = message
            setActionError(message)
            return false
        }
    }

    func openManagedUpdater(for row: AppRow) {
        guard let info = managedUpdater(for: row), let url = info.actionURL else { return }
        if info.kind == .sparkle {
            Task { await triggerSparkleUpdate(for: row) }
            return
        }
        if url.isFileURL {
            openApp(path: url.path)
        } else {
            openURL(url)
        }
    }

    func openAppManagementSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") {
            openURL(url)
        }
    }

    func openLogsFolder() {
        let url = appSupportDirectory.appendingPathComponent("logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }

    // MARK: Settings sheet, auto-apply, and rule mutators

    func requestSettingsSheet(_ which: SettingsSheet = .settings) {
        requestedSettingsSheet = which
    }

    /// Loads the persisted auto-apply consent state into the UI surface.
    func loadAutoApplySettings() async {
        do {
            autoApplySettings = try await autoApplySettingsStore.load()
            setAutoApplyError(nil)
        } catch {
            setAutoApplyError("auto-apply settings unreadable: \(error)")
        }
    }

    /// Persists the global master switch (default OFF; explicit user action).
    func setAutoApplyEnabled(_ enabled: Bool) async {
        var settings = autoApplySettings
        settings.autoApplyEnabled = enabled
        await saveAutoApplySettings(settings)
    }

    /// Persists one app's opt-in flag (absent = OFF).
    func setPerAppOptIn(bundleID: String, _ optedIn: Bool) async {
        var settings = autoApplySettings
        settings.perAppOptIn[bundleID] = optedIn
        await saveAutoApplySettings(settings)
    }

    private func saveAutoApplySettings(_ settings: AutoApplySettings) async {
        do {
            try await autoApplySettingsStore.save(settings)
            autoApplySettings = settings
            setAutoApplyError(nil)
        } catch {
            setAutoApplyError("auto-apply settings save failed: \(error)")
        }
    }

    /// The per-use consent surface: the click delegates to the Decision-14
    /// extension and any refusal/failure lands verbatim in the action banner.
    func typeStagedCommandInTerminal(_ command: String) {
        if let error = terminalTypingError(for: command) {
            setActionError(error)
        }
    }

    /// The rule mutator behind the VM's ignore seams: persist the rule,
    /// return re-evaluated rows over the LAST known pipeline outputs so the
    /// decision is visible immediately without a full re-check.
    func applyRule(
        _ kind: RuleKind, _ bundleID: String, _ version: String?
    ) async throws -> [AppRow] {
        // First-ever rule press before any scan ran: populate the inventory
        // so the returned rows are real rows, not an empty artifact.
        if lastApps.isEmpty {
            lastApps = try await ProductionAppScanner().scan(directoryURLs: effectiveScanDirectories())
        }
        switch kind {
        case .ignoreBundle:
            try await rules.ignoreBundle(bundleID)
        case .ignoreVersion:
            guard let version, !version.isEmpty else {
                throw ActionFailure.ignoreVersionNeedsClaim
            }
            try await rules.ignoreVersion(bundleID, version: version)
        case .autoCheck:
            try await rules.setAutoCheck(bundleID, true)
        case .noAutoCheck:
            try await rules.setAutoCheck(bundleID, false)
        }
        return await rules.evaluate(apps: lastApps, checks: lastChecks)
    }

    /// Per-app automatic-check opt-in/out (window detail toggle). The VM
    /// exposes no two-direction autoCheck seam (its mutator creates rules),
    /// so the window calls HERE for this one; failures surface through
    /// `actionError` — never swallowed silently.
    func setAutoCheck(_ bundleID: String, _ enabled: Bool) async {
        do {
            try await rules.setAutoCheck(bundleID, enabled)
            setActionError(nil)
            await list.setRows(await rules.evaluate(apps: lastApps, checks: lastChecks))
        } catch {
            setActionError("auto-check toggle failed — \(error)")
        }
    }

    /// Un-ignores everything for one bundle (evaluate → fresh rows).
    func removeRules(for bundleID: String) async {
        do {
            try await rules.removeBundleRules(bundleID)
            setActionError(nil)
            await list.setRows(await rules.evaluate(apps: lastApps, checks: lastChecks))
        } catch {
            setActionError("rule cleanup failed — \(error)")
        }
    }
}


/// A MAS/terminal command awaiting the owner's Run-in-Terminal vs Copy choice.
struct PendingTerminalAction: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let message: String
    let command: String
    let bundleID: String?
    let appName: String?
}
