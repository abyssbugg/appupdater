import Testing
import Foundation
@testable import AppUpdaterCore

@Suite struct ParityServicesTests {

    private func tempDir(_ name: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-parity-" + name + "-" + UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeApp(
        bundleID: String = "com.example.app",
        name: String = "Example App",
        path: String = "/Applications/Example App.app",
        shortVersion: String = "1.0",
        isMAS: Bool = false
    ) -> InstalledApp {
        InstalledApp(
            bundleIdentifier: bundleID,
            name: name,
            path: path,
            shortVersion: shortVersion,
            isMacAppStore: isMAS)
    }

    private func makeRow(
        app: InstalledApp,
        candidates: [UpdateInfo] = [],
        resolved: UpdateInfo? = nil,
        failures: [CheckSourceFailure] = []
    ) -> AppRow {
        let check = UpdateCheck(app: app, candidates: candidates, failures: failures, resolved: resolved)
        return AppRow(app: app, check: check, decision: RuleDecision())
    }

    // MARK: - AppPreferences

    @Test func preferencesRoundTripAndDefaults() throws {
        let dir = tempDir("prefs")
        let store = AppPreferencesStore(directory: dir)
        var prefs = store.load()
        #expect(prefs.appearance == .auto)
        #expect(prefs.enableInAppUpdates)
        #expect(prefs.autoRefreshCadence == .daily)
        prefs.appearance = .dark
        prefs.communityFeedURL = "https://example.com/feed.json"
        prefs.showDockBadge = false
        prefs.brewCheckIntervalMinutes = 120
        try store.save(prefs)
        let loaded = store.load()
        #expect(loaded.appearance == .dark)
        #expect(loaded.communityFeedURL == "https://example.com/feed.json")
        #expect(!loaded.showDockBadge)
        #expect(loaded.brewCheckIntervalMinutes == 120)
        try store.reset()
        #expect(store.load().appearance == .auto)
    }

    @Test func preferencesPerAppUnverifiedOverrideRoundTrip() throws {
        let dir = tempDir("prefs-unverified")
        let store = AppPreferencesStore(directory: dir)
        var prefs = store.load()
        #expect(prefs.unverifiedPreference(for: "com.example.app") == .useGlobalSetting)
        prefs.setUnverifiedPreference(.alwaysShow, for: "com.example.app")
        prefs.setUnverifiedPreference(.neverShow, for: "com.example.other")
        try store.save(prefs)
        let loaded = store.load()
        #expect(loaded.unverifiedPreference(for: "com.example.app") == .alwaysShow)
        #expect(loaded.unverifiedPreference(for: "com.example.other") == .neverShow)
        var cleared = loaded
        cleared.setUnverifiedPreference(.useGlobalSetting, for: "com.example.app")
        #expect(cleared.unverifiedPreference(for: "com.example.app") == .useGlobalSetting)
        #expect(cleared.unverifiedUpdatePreferences["com.example.app"] == nil)
    }

    @Test func homebrewInstalledSourceEmitsVersionMismatch() async throws {
        let app = makeApp(name: "Example App", shortVersion: "2.0")
        let mismatchPackage = HomebrewPackage(
            name: "example-app",
            kind: .cask,
            installedVersions: ["1.0"],
            latestVersion: "1.0",
            isOutdated: true,
            appPaths: ["Example App.app"])
        let mismatchSource = HomebrewInstalledSource(
            snapshot: HomebrewPackagesSnapshot(casks: [mismatchPackage]))
        let mismatch = try await mismatchSource.fetchUpdateInfo(for: app)
        #expect(mismatch?.isVersionMismatch == true)
        #expect(mismatch?.homebrewInstalledVersion == "1.0")
        #expect(mismatch?.confidence == .low)

        let newerPackage = HomebrewPackage(
            name: "example-app",
            kind: .cask,
            installedVersions: ["2.0"],
            latestVersion: "3.0",
            isOutdated: true,
            appPaths: ["Example App.app"])
        let newerSource = HomebrewInstalledSource(
            snapshot: HomebrewPackagesSnapshot(casks: [newerPackage]))
        let newer = try await newerSource.fetchUpdateInfo(for: app)
        #expect(newer?.isVersionMismatch == nil)
        #expect(newer?.newestShortVersion == "3.0")
    }

    @Test func homebrewInstalledSourceMatchesByReceiptAppName() async throws {
        let app = makeApp(name: "Visual Studio Code", shortVersion: "1.0")
        let package = HomebrewPackage(
            name: "vscode-token",
            kind: .cask,
            installedVersions: ["1.0"],
            latestVersion: "2.0",
            isOutdated: true,
            receiptAppNames: ["Visual Studio Code.app"],
            receiptVersion: "1.0")
        let source = HomebrewInstalledSource(snapshot: HomebrewPackagesSnapshot(casks: [package]))
        let info = try await source.fetchUpdateInfo(for: app)
        #expect(info?.caskToken == "vscode-token")
        #expect(info?.newestShortVersion == "2.0")
    }

    @Test func homebrewBatchUpdateCommandCombinesKinds() {
        let service = HomebrewPackageService(runner: BrewProcessRunner { _, _, _ in
            BrewProcessRun(stdout: "", stderr: "", exitStatus: 0)
        })
        let casks = [
            HomebrewPackage(name: "factory", kind: .cask),
            HomebrewPackage(name: "grok-bot", kind: .cask),
        ]
        #expect(service.batchUpdateCommand(for: casks) == "brew upgrade --cask factory grok-bot")
        let mixed = casks + [HomebrewPackage(name: "wget", kind: .formula)]
        #expect(service.batchUpdateCommand(for: mixed)
            == "brew upgrade --cask factory grok-bot && brew upgrade --formula wget")
    }

    @Test func preferencesDecodeUnknownAndMissingFields() throws {
        let dir = tempDir("prefs-decode")
        let store = AppPreferencesStore(directory: dir)
        let json = "{\"appearance\":\"light\",\"futureField\":true}"
        try Data(json.utf8).write(to: store.fileURL)
        let loaded = store.load()
        #expect(loaded.appearance == .light)
        #expect(loaded.enableInAppUpdates)
    }

    // MARK: - IgnoreStore

    @Test func ignoreStoreAddExpireAndRemove() throws {
        let dir = tempDir("ignore")
        let store = IgnoreStore(directory: dir)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let temporary = IgnoreEntry(
            kind: .appTemporary,
            target: "com.example.app",
            createdAt: now,
            expiresAt: now.addingTimeInterval(3600))
        _ = try store.add(temporary)
        #expect(try store.isIgnored(bundleID: "com.example.app", at: now))
        #expect(!(try store.isIgnored(bundleID: "com.example.app", at: now.addingTimeInterval(7200))))
        #expect(try store.active(at: now).count == 1)
        #expect(try store.active(at: now.addingTimeInterval(7200)).isEmpty)
        _ = try store.add(IgnoreEntry(kind: .versionSkip, target: "com.example.app", version: "2.0", createdAt: now))
        #expect(try store.isSkipped(bundleID: "com.example.app", version: "2.0", at: now))
        #expect(!(try store.isSkipped(bundleID: "com.example.app", version: "2.1", at: now)))
        _ = try store.removeAll(kind: .appTemporary)
        #expect(try store.load().count == 1)
        _ = try store.removeAll(target: "com.example.app")
        #expect(try store.load().isEmpty)
    }

    @Test func temporaryDomainIgnoresMatchBaseKindAndExpire() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let app = makeApp()
        let claim = UpdateInfo(source: .cask, newestShortVersion: "2.0")
        let row = makeRow(app: app, candidates: [claim], resolved: claim)
        let temp = IgnoreEntry(
            kind: .adoptionTemporary,
            target: app.bundleIdentifier,
            createdAt: now,
            expiresAt: now.addingTimeInterval(3600))
        let context = AppCategoryContext(ignoreEntries: [temp], now: now)
        #expect(AppCategoryFilter.admits(row, category: .ignoredAdoption, context: context))
        #expect(!AppCategoryFilter.admits(
            row, category: .ignoredAdoption,
            context: AppCategoryContext(ignoreEntries: [temp], now: now.addingTimeInterval(7200))))
        #expect(IgnoreKind.adoptionTemporary.baseKind == .adoption)
        #expect(IgnoreKind.adoptionTemporary.isTemporary)
        #expect(!IgnoreKind.adoption.isTemporary)
        let dir = tempDir("ignore-domain")
        let store = IgnoreStore(directory: dir)
        _ = try store.add(temp)
        #expect(try store.isIgnored(kind: .adoption, target: app.bundleIdentifier, at: now))
        #expect(!(try store.isIgnored(kind: .adoption, target: app.bundleIdentifier, at: now.addingTimeInterval(7200))))
    }

    // MARK: - UpdateQueue

    @Test func updateQueueDedupesActiveAndReplacesFinished() {
        var queue = UpdateQueue()
        let first = UpdateQueueItem(id: "app|com.example.app", kind: .app, targetID: "com.example.app", name: "Example")
        queue.enqueue(first)
        queue.enqueue(first)
        #expect(queue.items.count == 1)
        #expect(queue.nextQueued?.id == first.id)
        queue.markRunning(id: first.id)
        #expect(queue.isRunning)
        #expect(queue.nextQueued == nil)
        queue.finish(id: first.id, state: .completed, message: "Updated")
        #expect(queue.items.first?.isFinished == true)
        queue.enqueue(first)
        #expect(queue.items.count == 1)
        #expect(queue.items.first?.state == .queued)
        queue.clearFinished()
        #expect(queue.items.count == 1)
        queue.finish(id: first.id, state: .failed, message: "boom")
        queue.clearFinished()
        #expect(queue.isEmpty)
    }

    @Test func updateQueueIsFIFOAndKeepsFinishedItems() {
        var queue = UpdateQueue()
        let one = UpdateQueueItem(id: "app|one", kind: .app, targetID: "one", name: "One")
        let two = UpdateQueueItem(id: "app|two", kind: .app, targetID: "two", name: "Two")
        queue.enqueue(one)
        queue.enqueue(two)
        #expect(queue.nextQueued?.id == one.id)
        queue.markRunning(id: one.id)
        queue.finish(id: one.id, state: .completed, message: "Updated")
        #expect(queue.nextQueued?.id == two.id)
        #expect(queue.items.count == 2)
        #expect(queue.items[0].isFinished)
        #expect(!queue.items[1].isFinished)
    }

    // MARK: - AppCategory

    @Test func categoryFilterAdmitsExpectedRows() {
        let app = makeApp()
        let claim = UpdateInfo(source: .cask, newestShortVersion: "2.0")
        let row = makeRow(app: app, candidates: [claim], resolved: claim)
        let context = AppCategoryContext(now: Date())
        #expect(AppCategoryFilter.admits(row, category: .all, context: context))
        #expect(AppCategoryFilter.admits(row, category: .updates, context: context))
        #expect(AppCategoryFilter.admits(row, category: .adoptable, context: context))
        #expect(AppCategoryFilter.admits(row, category: .homebrewCatalog, context: context))
        #expect(!AppCategoryFilter.admits(row, category: .ignored, context: context))
        let ignoredContext = AppCategoryContext(
            ignoreEntries: [IgnoreEntry(kind: .appPermanent, target: app.bundleIdentifier)],
            now: Date())
        #expect(AppCategoryFilter.admits(row, category: .ignored, context: ignoredContext))
        #expect(AppCategoryFilter.admits(row, category: .ignoredByYou, context: ignoredContext))
        let skippedContext = AppCategoryContext(
            ignoreEntries: [IgnoreEntry(kind: .versionSkip, target: app.bundleIdentifier, version: "2.0")],
            now: Date())
        #expect(AppCategoryFilter.admits(row, category: .skipped, context: skippedContext))
    }

    @Test func categoryAllExcludesSystemApps() {
        let safari = makeApp(
            bundleID: "com.apple.Safari",
            name: "Safari",
            path: "/Applications/Safari.app",
            shortVersion: "27.4")
        let row = makeRow(app: safari)
        let context = AppCategoryContext(now: Date())
        #expect(!AppCategoryFilter.admits(row, category: .all, context: context))
        #expect(AppCategoryFilter.admits(row, category: .systemApp, context: context))
    }

    @Test func categoryOutOfSyncAndMissingApp() {
        let app = makeApp(path: "/Applications/DoesNotExist-" + UUID().uuidString + ".app", shortVersion: "3.0")
        let claim = UpdateInfo(source: .cask, newestShortVersion: "2.0")
        let row = makeRow(app: app, candidates: [claim], resolved: nil)
        #expect(row.isOutOfSync)
        #expect(row.isMissingApp)
        #expect(AppCategoryFilter.admits(row, category: .outOfSync, context: AppCategoryContext()))
        #expect(AppCategoryFilter.admits(row, category: .missingApp, context: AppCategoryContext()))
    }

    // MARK: - HomebrewPackageService

    @Test func homebrewCommandPreviews() {
        let service = HomebrewPackageService(runner: BrewProcessRunner { _, _, _ in
            BrewProcessRun(stdout: "", stderr: "", exitStatus: 0)
        }, forceUpgrade: true)
        let formula = HomebrewPackage(name: "jq", kind: .formula)
        let cask = HomebrewPackage(name: "firefox", kind: .cask)
        #expect(service.commandPreview(for: .update, package: formula) == "brew upgrade --formula --force jq")
        #expect(service.commandPreview(for: .update, package: cask) == "brew upgrade --cask --force firefox")
        #expect(service.commandPreview(for: .uninstall, package: cask) == "brew uninstall --cask firefox")
        #expect(service.commandPreview(for: .pin, package: formula) == "brew pin jq")
        #expect(service.commandPreview(for: .unpin, package: formula) == "brew unpin jq")
        #expect(service.commandPreview(for: .adopt, package: cask) == "brew install --cask --adopt firefox")
        #expect(service.commandPreview(for: .cleanup) == "brew cleanup --prune=all")
        #expect(service.commandPreview(for: .doctor) == "brew doctor")
        #expect(service.commandPreview(for: .exportBrewfile) == "brew bundle dump --file=- --force")
        #expect(HomebrewPackageService.arguments(from: "brew upgrade --cask firefox") == ["upgrade", "--cask", "firefox"])
    }

    @Test func homebrewSnapshotParsesFormulaAndCaskJSON() async {
        let formulaJSON = "{\"formulae\":[{\"name\":\"jq\",\"desc\":\"JSON processor\","
            + "\"homepage\":\"https://jqlang.github.io/jq/\",\"license\":\"MIT\","
            + "\"versions\":{\"stable\":\"1.7\"},"
            + "\"installed\":[{\"version\":\"1.6\",\"installed_on_request\":true,"
            + "\"runtime_dependencies\":[{\"full_name\":\"pcre2\",\"version\":\"10.44\"}]}],"
            + "\"outdated\":true,\"pinned\":true,\"dependencies\":[\"oniguruma\"]}],\"casks\":[]}"
        let caskJSON = "{\"formulae\":[],\"casks\":[{\"token\":\"firefox\",\"desc\":\"Web browser\","
            + "\"homepage\":\"https://www.mozilla.org/firefox/\",\"url\":\"https://example.com/firefox.dmg\","
            + "\"version\":\"130.0\",\"installed\":\"129.0\",\"outdated\":true,\"pinned\":false,"
            + "\"deprecated\":false,\"disabled\":false,\"artifacts\":[{\"app\":[\"Firefox.app\"]}],"
            + "\"depends_on\":{\"formula\":[],\"cask\":[]}}]}"
        let runner = BrewProcessRunner { _, arguments, _ in
            if arguments.contains("--cask") {
                return BrewProcessRun(stdout: caskJSON, stderr: "", exitStatus: 0)
            }
            return BrewProcessRun(stdout: formulaJSON, stderr: "", exitStatus: 0)
        }
        let service = HomebrewPackageService(runner: runner)
        let snapshot = await service.snapshot()
        #expect(snapshot.errors.isEmpty)
        #expect(snapshot.formulae.count == 1)
        #expect(snapshot.formulae.first?.name == "jq")
        #expect(snapshot.formulae.first?.isOutdated == true)
        #expect(snapshot.formulae.first?.isPinned == true)
        #expect(snapshot.formulae.first?.installedVersionText == "1.6")
        #expect(snapshot.formulae.first?.latestVersion == "1.7")
        #expect(snapshot.formulae.first?.dependencies == ["oniguruma", "pcre2"])
        #expect(snapshot.casks.count == 1)
        #expect(snapshot.casks.first?.name == "firefox")
        #expect(snapshot.casks.first?.appPaths == ["Firefox.app"])
        #expect(snapshot.outdated.count == 2)
    }

    @Test func homebrewSnapshotAppliesIgnoreSkipAndOutOfSyncFlags() throws {
        let dir = tempDir("brewflags")
        let appURL = dir.appendingPathComponent("Example.app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.brewflags",
            "CFBundleShortVersionString": "1.0",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))

        let ignored = HomebrewPackage(name: "jq", kind: .formula, latestVersion: "1.7", isOutdated: true)
        let skipped = HomebrewPackage(name: "node", kind: .formula, latestVersion: "22.0", isOutdated: true)
        let missing = HomebrewPackage(
            name: "missing-cask", kind: .cask, installedVersions: ["1.0"], latestVersion: "1.0",
            appPaths: ["/Applications/DoesNotExist-" + UUID().uuidString + ".app"])
        let outOfSync = HomebrewPackage(
            name: "example-cask", kind: .cask, installedVersions: ["2.0"], latestVersion: "2.0",
            appPaths: [appURL.path])
        let snapshot = HomebrewPackagesSnapshot(
            formulae: [ignored, skipped],
            casks: [missing, outOfSync])
        let entries = [
            IgnoreEntry(kind: .package, target: "jq"),
            IgnoreEntry(kind: .versionSkip, target: "node", version: "22.0"),
        ]
        let enriched = snapshot.applying(ignoreEntries: entries)
        #expect(enriched.formulae.first { $0.name == "jq" }?.isIgnored == true)
        #expect(enriched.formulae.first { $0.name == "node" }?.isSkipped == true)
        #expect(enriched.casks.first { $0.name == "missing-cask" }?.isMissingApp == true)
        #expect(enriched.casks.first { $0.name == "example-cask" }?.isOutOfSync == true)
    }

    @Test func homebrewExecuteReportsTimeoutAndOutput() async {
        let runner = BrewProcessRunner { _, arguments, _ in
            if arguments.contains("doctor") {
                return BrewProcessRun(stdout: "", stderr: "boom", exitStatus: 124)
            }
            return BrewProcessRun(stdout: "ok", stderr: "", exitStatus: 0)
        }
        let service = HomebrewPackageService(runner: runner)
        let doctor = await service.execute(.doctor)
        #expect(doctor.timedOut)
        #expect(!doctor.succeeded)
        #expect(doctor.command == "brew doctor")
        let cleanup = await service.execute(.cleanup)
        #expect(cleanup.succeeded)
        #expect(cleanup.output == "ok")
    }

    // MARK: - SystemUpdateService

    @Test func systemUpdateServiceStagesHomebrewSelfUpdate() async {
        let runner = BrewProcessRunner { _, _, _ in
            BrewProcessRun(stdout: "updated", stderr: "", exitStatus: 0)
        }
        let service = SystemUpdateService(runner: runner)
        let result = await service.executeHomebrewSelfUpdate()
        #expect(result.succeeded)
        #expect(result.command == "brew update")
        #expect(service.openSoftwareUpdateSettingsURL() != nil)
    }

    // MARK: - ManagedUpdaterDetector

    @Test func managedUpdaterDetectsStoreSetappAndMicrosoft() {
        let mas = makeApp(bundleID: "com.apple.Pages", name: "Pages", isMAS: true)
        let masInfo = ManagedUpdaterDetector.detect(app: mas, update: UpdateInfo(source: .mas, newestShortVersion: "14.0", appStoreID: 409201541))
        #expect(masInfo?.kind == .appStore)
        #expect(masInfo?.actionURL?.absoluteString.contains("id409201541") == true)

        let setapp = makeApp(bundleID: "com.example.setappapp", name: "Setapp App", path: "/Applications/Setapp/Example.app")
        #expect(ManagedUpdaterDetector.detect(app: setapp)?.kind == .setapp)

        let ms = makeApp(bundleID: "com.microsoft.autoupdate2", name: "Microsoft AutoUpdate", path: "/Applications/Microsoft AutoUpdate.app")
        #expect(ManagedUpdaterDetector.detect(app: ms)?.kind == .microsoftAutoUpdate)

        let sparkle = makeApp(bundleID: "com.example.sparkle", name: "Sparkle App")
        let sparkleInfo = ManagedUpdaterDetector.detect(app: sparkle, update: UpdateInfo(source: .sparkle, newestShortVersion: "2.0"))
        #expect(sparkleInfo?.kind == .sparkle)
        #expect(sparkleInfo?.actionTitle == "Trigger Sparkle Update")
    }

    // MARK: - CommunityVersionSource

    @Test func communityClaimAndCache() throws {
        let app = makeApp(bundleID: "com.example.community", shortVersion: "1.0")
        let report = CommunityVersionReport(
            bundleIdentifier: "com.example.community",
            latestVersion: "2.0",
            build: "200",
            confidence: .medium,
            deviceCount: 12,
            percentage: 42.5)
        let feed = CommunityVersionFeed(schemaVersion: 1, apps: [report])
        let claim = CommunityVersionSource.claim(for: app, in: feed)
        #expect(claim?.source == .community)
        #expect(claim?.newestShortVersion == "2.0")
        #expect(claim?.communityDeviceCount == 12)
        #expect(claim?.communityPercentage == 42.5)
        #expect(claim?.confidence == .medium)

        let dir = tempDir("community")
        let cache = CommunityVersionCache(directory: dir)
        cache.save(feed)
        let loaded = cache.load()
        #expect(loaded?.apps.count == 1)
        #expect(loaded?.apps.first?.latestVersion == "2.0")
    }

    @Test func communityClaimIgnoresOlderOrEqualVersions() {
        let app = makeApp(bundleID: "com.example.community", shortVersion: "2.0")
        let equal = CommunityVersionFeed(apps: [CommunityVersionReport(bundleIdentifier: "com.example.community", latestVersion: "2.0")])
        #expect(CommunityVersionSource.claim(for: app, in: equal) == nil)
        let older = CommunityVersionFeed(apps: [CommunityVersionReport(bundleIdentifier: "com.example.community", latestVersion: "1.0")])
        #expect(CommunityVersionSource.claim(for: app, in: older) == nil)
    }

    // MARK: - ReleaseNotesResolver

    @Test func releaseNotesResolverHandlesInlineAndNonHTTPS() async {
        let resolver = ReleaseNotesResolver()
        let text = await resolver.resolve(notes: "Plain notes")
        #expect(text == .text("Plain notes"))
        let html = await resolver.resolve(notes: "<p>Hello</p>")
        #expect(html == .html("<p>Hello</p>"))
        let empty = await resolver.resolve(notes: "  ")
        #expect(empty == .none(reason: nil))
        let insecure = await resolver.resolve(notes: nil, releaseNotesURL: URL(string: "http://example.com/notes"))
        if case .none(let reason) = insecure {
            #expect(reason?.contains("not HTTPS") == true)
        } else {
            Issue.record("expected non-HTTPS refusal")
        }
    }

    // MARK: - PermissionsService

    @Test func permissionsReadsUsageDescriptions() throws {
        let dir = tempDir("permissions")
        let appURL = dir.appendingPathComponent("Example.app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.permissions",
            "CFBundleName": "Example",
            "NSCameraUsageDescription": "Camera access for scanning.",
            "NSMicrophoneUsageDescription": "Microphone access for recording.",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
        let permissions = PermissionsService.permissions(forAppAt: appURL.path)
        #expect(permissions.count == 2)
        #expect(permissions.map(\.id).contains("camera"))
        #expect(permissions.map(\.id).contains("microphone"))
        #expect(permissions.first?.detail.isEmpty == false)
    }

    @Test func permissionsMapEntitlementsToFriendlyTitles() {
        let permissions = PermissionsService.entitlementPermissions(keys: [
            "com.apple.security.automation.apple-events",
            "com.apple.security.device.camera",
            "com.apple.security.files.downloads.read-write",
            "com.apple.security.files.user-selected.read-write",
            "com.apple.security.network.client",
        ])
        #expect(permissions.map { $0.title } == ["Automation", "Camera", "Downloads Folder", "User Selected Files"])
        #expect(permissions.map { $0.id } == ["appleEvents", "camera", "downloadsFolder", "userSelectedFiles"])
    }

    // MARK: - VersionExplanationService

    @Test func versionExplanationExplainsComparison() {
        let update = VersionExplanationService.explain(installed: "1.2.3", latest: "1.3.0")
        #expect(update.verdict == .updateAvailable)
        #expect(update.firstDifferenceIndex == 1)
        #expect(update.installedComponent == "2")
        #expect(update.latestComponent == "3")
        let equal = VersionExplanationService.explain(installed: "1.2", latest: "1.2.0")
        #expect(equal.verdict == .equivalent)
        let higher = VersionExplanationService.explain(installed: "2.0", latest: "1.9")
        #expect(higher.verdict == .installedHigher)
        let indeterminate = VersionExplanationService.explain(installed: nil, latest: "1.0")
        #expect(indeterminate.verdict == .indeterminate)
    }

    // MARK: - AppNotesStore

    @Test func appNotesStoreRoundTripAndRemove() throws {
        let dir = tempDir("notes")
        let store = AppNotesStore(directory: dir)
        #expect(store.load().isEmpty)
        _ = try store.setNote(bundleID: "com.example.app", text: "License key: ABC")
        #expect(store.note(for: "com.example.app")?.text == "License key: ABC")
        _ = try store.setNote(bundleID: "com.example.app", text: "   ")
        #expect(store.note(for: "com.example.app") == nil)
    }

    // MARK: - ConsoleLogStore

    @Test func consoleLogStoreAppendClearAndSave() throws {
        let store = ConsoleLogStore(maxEntries: 3)
        store.append("one", level: .info)
        store.append("two", level: .warn)
        store.append("three", level: .error)
        store.append("four", level: .debug)
        let entries = store.snapshot()
        #expect(entries.count == 3)
        #expect(entries.first?.message == "two")
        #expect(store.text().contains("three"))
        let dir = tempDir("console")
        let url = dir.appendingPathComponent("console.log")
        try store.startSaving(to: url)
        store.append("saved line", level: .info)
        #expect(store.isSaving)
        store.stopSaving()
        #expect(!store.isSaving)
        let saved = try String(contentsOf: url, encoding: .utf8)
        #expect(saved.contains("saved line"))
        store.clear()
        #expect(store.snapshot().isEmpty)
    }

    // MARK: - LaunchAtLoginService

    @Test func launchAtLoginServiceCallsSeams() throws {
        final class Box: @unchecked Sendable {
            var status: LaunchAtLoginStatus = .disabled
            var registered = false
            var unregistered = false
        }
        let box = Box()
        let service = LaunchAtLoginService(
            status: { box.status },
            register: { box.registered = true; box.status = .enabled },
            unregister: { box.unregistered = true; box.status = .disabled })
        #expect(service.status() == .disabled)
        try service.enable()
        #expect(box.registered)
        #expect(service.status() == .enabled)
        try service.disable()
        #expect(box.unregistered)
        #expect(service.status() == .disabled)
    }

    // MARK: - GitHubTokenStore

    @Test func githubTokenStoreRoundTripWithFakeKeychain() throws {
        final class FakeKeychain: KeychainStoring, @unchecked Sendable {
            var storage: [String: String] = [:]
            func savePassword(service: String, account: String, password: String) throws {
                storage[service + "|" + account] = password
            }
            func loadPassword(service: String, account: String) throws -> String? {
                storage[service + "|" + account]
            }
            func deletePassword(service: String, account: String) throws {
                storage.removeValue(forKey: service + "|" + account)
            }
        }
        let fake = FakeKeychain()
        let store = GitHubTokenStore(store: fake)
        #expect(try store.load() == nil)
        try store.save("ghp_example_token")
        #expect(try store.load() == "ghp_example_token")
        try store.delete()
        #expect(try store.load() == nil)
    }

    // MARK: - SudoTouchIDService

    @Test func sudoTouchIDStatusAndStagedCommands() throws {
        let dir = tempDir("sudo")
        let path = dir.appendingPathComponent("sudo_local").path
        let service = SudoTouchIDService(path: path)
        #expect(service.status() == .unavailable)
        try "auth       sufficient     pam_tid.so\n".write(toFile: path, atomically: true, encoding: .utf8)
        #expect(service.status() == .enabled)
        try "#auth       sufficient     pam_tid.so\n".write(toFile: path, atomically: true, encoding: .utf8)
        #expect(service.status() == .disabled)
        #expect(service.stagedCommand(enable: true).contains("pam_tid.so"))
        #expect(service.stagedCommand(enable: false).contains("sed"))
    }

    // MARK: - AppActionPlanner

    @Test func appActionPlannerCommands() {
        let app = makeApp(bundleID: "com.example.app", name: "Example App")
        let claim = UpdateInfo(source: .cask, newestShortVersion: "2.0", caskToken: "example-app")
        let row = makeRow(app: app, candidates: [claim], resolved: claim)
        let adopt = AppActionPlanner.adoptCommand(caskToken: "example-app")
        #expect(adopt.command == "brew install --cask --adopt example-app")
        #expect(AppActionPlanner.adoptCommand(caskToken: "example-app", force: true).command?.contains("--force") == true)
        #expect(AppActionPlanner.unadoptCommand(caskToken: "example-app").command == "brew uninstall --cask example-app")
        #expect(AppActionPlanner.syncCommand(caskToken: "example-app").command == "brew reinstall --cask example-app")
        #expect(AppActionPlanner.repairCommand(caskToken: "example-app").command == "brew reinstall --cask example-app")
        let uninstall = AppActionPlanner.uninstallCommand(for: app, caskToken: "example-app", appStoreID: nil)
        #expect(uninstall.command == "brew uninstall --cask example-app")
        let actions = AppActionPlanner.actions(for: row, caskToken: "example-app")
        #expect(!actions.isEmpty)
    }

    @Test func homebrewPackageDecodesLegacyPayloadWithoutReceiptFields() throws {
        let legacy: [String: Any] = [
            "name": "example",
            "kind": "cask",
            "installedVersions": ["1.0"],
            "isOutdated": false,
            "isPinned": false,
            "isIgnored": false,
            "isSkipped": false,
            "isDependency": false,
            "isInstalledOnRequest": true,
            "isOutOfSync": false,
            "isMissingApp": false,
            "isMissingReceipt": false,
            "isDeprecated": false,
            "isDisabled": false,
            "dependencies": [],
            "appPaths": [],
            "requiresSudo": false,
            "hasManualInstaller": false,
        ]
        let data = try JSONSerialization.data(withJSONObject: legacy)
        let package = try JSONDecoder().decode(HomebrewPackage.self, from: data)
        #expect(package.name == "example")
        #expect(package.receiptAppNames.isEmpty)
        #expect(package.receiptVersion == nil)
    }
}

@Suite(.serialized)
struct MASCLIPathTests {
    @Test func customMasPathIsPreferredWhenExecutable() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-maspath-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let custom = dir.appendingPathComponent("mas")
        try "#!/bin/sh\nexit 0\n".write(to: custom, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: custom.path)

        #expect(AppActionPlanner.masCLIPath(customPath: custom.path) == custom.path)

        let app = InstalledApp(
            bundleIdentifier: "com.example.store",
            name: "Store App",
            path: "/Applications/Store App.app",
            shortVersion: "1.0",
            isMacAppStore: true)
        let claim = UpdateInfo(source: .mas, newestShortVersion: "2.0", appStoreID: 123456)
        let row = AppRow(app: app, check: UpdateCheck(app: app, candidates: [claim], resolved: claim), decision: RuleDecision())
        let update = AppActionPlanner.updateCommand(for: row, masPath: custom.path)
        #expect(update?.command == custom.path + " upgrade 123456")
        let uninstall = AppActionPlanner.uninstallCommand(
            for: app, caskToken: nil, appStoreID: 123456, masPath: custom.path)
        #expect(uninstall.command == "sudo " + custom.path + " uninstall 123456")
    }

    @Test func missingCustomMasPathFallsBackToDefaults() {
        let path = AppActionPlanner.masCLIPath(customPath: "/nonexistent/mas")
        if let path {
            #expect(AppActionPlanner.masPaths.contains(path))
        }
    }
}
