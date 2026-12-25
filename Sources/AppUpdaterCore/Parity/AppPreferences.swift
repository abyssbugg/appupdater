import Foundation
import os

/// User-facing appearance choice (Updatest General settings).
public enum AppAppearance: String, Codable, CaseIterable, Sendable {
    case auto
    case light
    case dark

    public var title: String {
        switch self {
        case .auto: return "Auto"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

/// List presentation mode (Updatest list/box layouts).
public enum AppListLayoutMode: String, Codable, CaseIterable, Sendable {
    case list
    case box

    public var title: String {
        switch self {
        case .list: return "List"
        case .box: return "Box"
        }
    }
}

/// Automatic refresh cadence (Updatest General settings).
public enum AppRefreshCadence: String, Codable, CaseIterable, Sendable {
    case manual
    case daily
    case weekly
    case monthly

    public var title: String {
        switch self {
        case .manual: return "Manually"
        case .daily: return "Daily"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        }
    }
}

/// Per-app override for Homebrew updates whose versions cannot be compared
/// (Updatest's "Show Updates Like This" menu on the Version Mismatch notice).
public enum UnverifiedUpdatePreference: String, Codable, CaseIterable, Sendable {
    case useGlobalSetting
    case alwaysShow
    case neverShow

    public var title: String {
        switch self {
        case .useGlobalSetting: return "Use Global Setting"
        case .alwaysShow: return "Always Show"
        case .neverShow: return "Never Show"
        }
    }
}

/// Persisted app preferences (Updatest parity: General, Discovery, Installation,
/// Advanced, Network). Every field has a default so a missing or older file
/// decodes cleanly; unknown keys are ignored by Codable.
public struct AppPreferences: Codable, Hashable, Sendable {
    // General
    public var appearance: AppAppearance = .auto
    public var launchAtLogin: Bool = false
    public var showDockBadge: Bool = true
    public var compactListMode: Bool = false
    public var listLayout: AppListLayoutMode = .list
    public var showsListReleaseNotes: Bool = true
    public var showNotes: Bool = true
    public var showSecurityInfo: Bool = true
    public var showsSecurityDetails: Bool = true
    public var showUnverifiedUpdates: Bool = true
    /// Per-bundle overrides for Homebrew version-mismatch updates. Missing
    /// entries mean `.useGlobalSetting`.
    public var unverifiedUpdatePreferences: [String: UnverifiedUpdatePreference] = [:]
    public var showIncompatibleOSUpdates: Bool = false
    public var showHomebrewPreReleaseUpdates: Bool = false
    public var includesAPIUpdatesInBadgeCount: Bool = true
    public var showAPIPreReleaseUpdates: Bool = true
    public var showLowConfidenceAPIUpdates: Bool = false
    public var showAllSparkleUpdates: Bool = true
    public var showBetaUpdates: Bool = true
    public var showLessVerifiedUpdates: Bool = false
    public var autoRefreshCadence: AppRefreshCadence = .daily
    public var autoRefreshIntervalMinutes: Int = 240
    public var autoRefreshTimeMinutes: Int = 11 * 60
    public var autoCheckOnOpen: Bool = true
    public var autoCheckOnRefresh: Bool = true

    // Discovery
    public var enableMASUpdates: Bool = true
    public var enableElectronUpdates: Bool = true
    public var enableGitHubUpdates: Bool = true
    public var showBrewAdoption: Bool = true
    public var disableMASAdoption: Bool = false
    public var showsNoUpdateSourceNotice: Bool = true
    public var hiddenNoUpdateSourceNoticeApps: [String] = []
    public var customBrewPath: String = ""
    public var customMasPath: String = ""
    public var showCompatibleBadge: Bool = true
    public var showIgnoredInAllFilter: Bool = false
    public var showSkippedInAllFilter: Bool = false

    // Installation
    public var showAppStoreOptionsForTerminal: Bool = true
    public var enableInAppUpdates: Bool = true
    public var useBrewForceUpgrade: Bool = false
    public var defaultTerminalBundleID: String = "com.apple.Terminal"
    public var suppressTerminalAlert: Bool = false
    public var suppressManualAdoptionAlert: Bool = false
    public var suppressManualSourceAlert: Bool = false
    public var suppressManualSourceRemovalAlert: Bool = false
    public var suppressUpdateAllAlert: Bool = false
    public var suppressOpenAppsAlert: Bool = false
    public var suppressSingleOpenAppAlert: Bool = false

    // Advanced
    public var brewCheckIntervalMinutes: Int = 60
    public var cacheValidityMinutes: Int = 60
    public var maxLogEntries: Int = 2000
    public var showBrewOutput: Bool = true
    public var showOnlyLeaves: Bool = false

    // Network (serverless community version reports; no proprietary data)
    public var communityFeedURL: String = ""
    public var communityShareEnabled: Bool = false
    public var communityShareEndpoint: String = ""

    // Onboarding / permissions
    public var hasCompletedWelcomeTour: Bool = false
    public var welcomeTourCompletedVersion: Int = 0
    public var termsAcceptedVersion: Int = 0
    public var hasAppManagementPermission: Bool = false

    // Filters / navigation
    public var selectedSidebarCategory: String = "all"
    public var selectedContentCategory: String = "apps"
    public var formulaeFilterMode: String = "all"
    public var packagesFilterMode: String = "all"
    public var systemFilterMode: String = "all"

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appearance = try c.decodeIfPresent(AppAppearance.self, forKey: .appearance) ?? .auto
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        showDockBadge = try c.decodeIfPresent(Bool.self, forKey: .showDockBadge) ?? true
        compactListMode = try c.decodeIfPresent(Bool.self, forKey: .compactListMode) ?? false
        listLayout = try c.decodeIfPresent(AppListLayoutMode.self, forKey: .listLayout) ?? .list
        showsListReleaseNotes = try c.decodeIfPresent(Bool.self, forKey: .showsListReleaseNotes) ?? true
        showNotes = try c.decodeIfPresent(Bool.self, forKey: .showNotes) ?? true
        showSecurityInfo = try c.decodeIfPresent(Bool.self, forKey: .showSecurityInfo) ?? true
        showsSecurityDetails = try c.decodeIfPresent(Bool.self, forKey: .showsSecurityDetails) ?? true
        showUnverifiedUpdates = try c.decodeIfPresent(Bool.self, forKey: .showUnverifiedUpdates) ?? true
        unverifiedUpdatePreferences = try c.decodeIfPresent([String: UnverifiedUpdatePreference].self, forKey: .unverifiedUpdatePreferences) ?? [:]
        showIncompatibleOSUpdates = try c.decodeIfPresent(Bool.self, forKey: .showIncompatibleOSUpdates) ?? false
        showHomebrewPreReleaseUpdates = try c.decodeIfPresent(Bool.self, forKey: .showHomebrewPreReleaseUpdates) ?? false
        includesAPIUpdatesInBadgeCount = try c.decodeIfPresent(Bool.self, forKey: .includesAPIUpdatesInBadgeCount) ?? true
        showAPIPreReleaseUpdates = try c.decodeIfPresent(Bool.self, forKey: .showAPIPreReleaseUpdates) ?? true
        showLowConfidenceAPIUpdates = try c.decodeIfPresent(Bool.self, forKey: .showLowConfidenceAPIUpdates) ?? false
        showAllSparkleUpdates = try c.decodeIfPresent(Bool.self, forKey: .showAllSparkleUpdates) ?? true
        showBetaUpdates = try c.decodeIfPresent(Bool.self, forKey: .showBetaUpdates) ?? true
        showLessVerifiedUpdates = try c.decodeIfPresent(Bool.self, forKey: .showLessVerifiedUpdates) ?? false
        autoRefreshCadence = try c.decodeIfPresent(AppRefreshCadence.self, forKey: .autoRefreshCadence) ?? .daily
        autoRefreshIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .autoRefreshIntervalMinutes) ?? 240
        autoRefreshTimeMinutes = try c.decodeIfPresent(Int.self, forKey: .autoRefreshTimeMinutes) ?? 11 * 60
        autoCheckOnOpen = try c.decodeIfPresent(Bool.self, forKey: .autoCheckOnOpen) ?? true
        autoCheckOnRefresh = try c.decodeIfPresent(Bool.self, forKey: .autoCheckOnRefresh) ?? true
        enableMASUpdates = try c.decodeIfPresent(Bool.self, forKey: .enableMASUpdates) ?? true
        enableElectronUpdates = try c.decodeIfPresent(Bool.self, forKey: .enableElectronUpdates) ?? true
        enableGitHubUpdates = try c.decodeIfPresent(Bool.self, forKey: .enableGitHubUpdates) ?? true
        showBrewAdoption = try c.decodeIfPresent(Bool.self, forKey: .showBrewAdoption) ?? true
        disableMASAdoption = try c.decodeIfPresent(Bool.self, forKey: .disableMASAdoption) ?? false
        showsNoUpdateSourceNotice = try c.decodeIfPresent(Bool.self, forKey: .showsNoUpdateSourceNotice) ?? true
        hiddenNoUpdateSourceNoticeApps = try c.decodeIfPresent([String].self, forKey: .hiddenNoUpdateSourceNoticeApps) ?? []
        customBrewPath = try c.decodeIfPresent(String.self, forKey: .customBrewPath) ?? ""
        customMasPath = try c.decodeIfPresent(String.self, forKey: .customMasPath) ?? ""
        showCompatibleBadge = try c.decodeIfPresent(Bool.self, forKey: .showCompatibleBadge) ?? true
        showIgnoredInAllFilter = try c.decodeIfPresent(Bool.self, forKey: .showIgnoredInAllFilter) ?? false
        showSkippedInAllFilter = try c.decodeIfPresent(Bool.self, forKey: .showSkippedInAllFilter) ?? false
        showAppStoreOptionsForTerminal = try c.decodeIfPresent(Bool.self, forKey: .showAppStoreOptionsForTerminal) ?? true
        enableInAppUpdates = try c.decodeIfPresent(Bool.self, forKey: .enableInAppUpdates) ?? true
        useBrewForceUpgrade = try c.decodeIfPresent(Bool.self, forKey: .useBrewForceUpgrade) ?? false
        defaultTerminalBundleID = try c.decodeIfPresent(String.self, forKey: .defaultTerminalBundleID) ?? "com.apple.Terminal"
        suppressTerminalAlert = try c.decodeIfPresent(Bool.self, forKey: .suppressTerminalAlert) ?? false
        suppressManualAdoptionAlert = try c.decodeIfPresent(Bool.self, forKey: .suppressManualAdoptionAlert) ?? false
        suppressManualSourceAlert = try c.decodeIfPresent(Bool.self, forKey: .suppressManualSourceAlert) ?? false
        suppressManualSourceRemovalAlert = try c.decodeIfPresent(Bool.self, forKey: .suppressManualSourceRemovalAlert) ?? false
        suppressUpdateAllAlert = try c.decodeIfPresent(Bool.self, forKey: .suppressUpdateAllAlert) ?? false
        suppressOpenAppsAlert = try c.decodeIfPresent(Bool.self, forKey: .suppressOpenAppsAlert) ?? false
        suppressSingleOpenAppAlert = try c.decodeIfPresent(Bool.self, forKey: .suppressSingleOpenAppAlert) ?? false
        brewCheckIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .brewCheckIntervalMinutes) ?? 60
        cacheValidityMinutes = try c.decodeIfPresent(Int.self, forKey: .cacheValidityMinutes) ?? 60
        maxLogEntries = try c.decodeIfPresent(Int.self, forKey: .maxLogEntries) ?? 2000
        showBrewOutput = try c.decodeIfPresent(Bool.self, forKey: .showBrewOutput) ?? true
        showOnlyLeaves = try c.decodeIfPresent(Bool.self, forKey: .showOnlyLeaves) ?? false
        communityFeedURL = try c.decodeIfPresent(String.self, forKey: .communityFeedURL) ?? ""
        communityShareEnabled = try c.decodeIfPresent(Bool.self, forKey: .communityShareEnabled) ?? false
        communityShareEndpoint = try c.decodeIfPresent(String.self, forKey: .communityShareEndpoint) ?? ""
        hasCompletedWelcomeTour = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedWelcomeTour) ?? false
        welcomeTourCompletedVersion = try c.decodeIfPresent(Int.self, forKey: .welcomeTourCompletedVersion) ?? 0
        termsAcceptedVersion = try c.decodeIfPresent(Int.self, forKey: .termsAcceptedVersion) ?? 0
        hasAppManagementPermission = try c.decodeIfPresent(Bool.self, forKey: .hasAppManagementPermission) ?? false
        selectedSidebarCategory = try c.decodeIfPresent(String.self, forKey: .selectedSidebarCategory) ?? "all"
        selectedContentCategory = try c.decodeIfPresent(String.self, forKey: .selectedContentCategory) ?? "apps"
        formulaeFilterMode = try c.decodeIfPresent(String.self, forKey: .formulaeFilterMode) ?? "all"
        packagesFilterMode = try c.decodeIfPresent(String.self, forKey: .packagesFilterMode) ?? "all"
        systemFilterMode = try c.decodeIfPresent(String.self, forKey: .systemFilterMode) ?? "all"
    }

    public func unverifiedPreference(for bundleIdentifier: String) -> UnverifiedUpdatePreference {
        unverifiedUpdatePreferences[bundleIdentifier] ?? .useGlobalSetting
    }

    public mutating func setUnverifiedPreference(
        _ preference: UnverifiedUpdatePreference,
        for bundleIdentifier: String
    ) {
        if preference == .useGlobalSetting {
            unverifiedUpdatePreferences.removeValue(forKey: bundleIdentifier)
        } else {
            unverifiedUpdatePreferences[bundleIdentifier] = preference
        }
    }
}

/// Atomic JSON persistence for AppPreferences. Missing or corrupt files load
/// defaults (logged); saves stage a sibling temp file and swap atomically.
public struct AppPreferencesStore: Sendable {
    public static let fileName = "app_preferences.json"
    private static let log = Logger(subsystem: "io.appupdater.AppUpdater", category: "app-preferences")
    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private static let decoder = JSONDecoder()

    public let directory: URL
    public var fileURL: URL { directory.appendingPathComponent(Self.fileName) }

    public init(directory: URL) {
        self.directory = directory
    }

    public func load() -> AppPreferences {
        guard let data = try? Data(contentsOf: fileURL) else { return AppPreferences() }
        do {
            return try Self.decoder.decode(AppPreferences.self, from: data)
        } catch {
            Self.log.error("app_preferences.json unparseable (\\(String(describing: error), privacy: .public)) — using defaults")
            return AppPreferences()
        }
    }

    public func save(_ preferences: AppPreferences) throws {
        let data = try Self.encoder.encode(preferences)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let staging = directory.appendingPathComponent(".\\(Self.fileName)-\\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: staging) }
        guard FileManager.default.createFile(atPath: staging.path, contents: data) else {
            throw AppPreferencesError(reason: "could not stage app_preferences.json in \\(directory.path)")
        }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: staging)
        } else {
            try FileManager.default.moveItem(at: staging, to: fileURL)
        }
    }

    public func reset() throws {
        try save(AppPreferences())
    }
}

public struct AppPreferencesError: LocalizedError, Sendable {
    public let reason: String
    public var errorDescription: String? { reason }
    public init(reason: String) { self.reason = reason }
}
