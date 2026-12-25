import Foundation

/// Managed/third-party updater families Updatest recognizes.
public enum ManagedUpdaterKind: String, Codable, CaseIterable, Sendable {
    case microsoftAutoUpdate
    case adobeCreativeCloud
    case setapp
    case testFlight
    case iOSApp
    case appStore
    case homebrew
    case sparkle
    case electron
    case gitHub
    case manual
    case community
    case unknown

    public var displayName: String {
        switch self {
        case .microsoftAutoUpdate: return "Microsoft AutoUpdate"
        case .adobeCreativeCloud: return "Adobe Creative Cloud"
        case .setapp: return "Setapp"
        case .testFlight: return "TestFlight"
        case .iOSApp: return "iOS App on Mac"
        case .appStore: return "Mac App Store"
        case .homebrew: return "Homebrew"
        case .sparkle: return "Sparkle"
        case .electron: return "Electron"
        case .gitHub: return "GitHub Releases"
        case .manual: return "Manual Source"
        case .community: return "Community Version Feed"
        case .unknown: return "Unknown"
        }
    }
}

/// Detection result with the action the UI should offer.
public struct ManagedUpdaterInfo: Codable, Hashable, Sendable {
    public var kind: ManagedUpdaterKind
    public var displayName: String
    public var actionTitle: String
    public var actionURL: URL?
    public var note: String
    public var bundleIdentifier: String?

    public init(
        kind: ManagedUpdaterKind,
        displayName: String,
        actionTitle: String,
        actionURL: URL? = nil,
        note: String,
        bundleIdentifier: String? = nil
    ) {
        self.kind = kind
        self.displayName = displayName
        self.actionTitle = actionTitle
        self.actionURL = actionURL
        self.note = note
        self.bundleIdentifier = bundleIdentifier
    }
}

/// Pure-ish detector over the installed app bundle and its check result.
public enum ManagedUpdaterDetector {
    public static func detect(app: InstalledApp, update: UpdateInfo? = nil) -> ManagedUpdaterInfo? {
        microsoftAutoUpdate(app: app)
            ?? adobeCreativeCloud(app: app)
            ?? setapp(app: app)
            ?? testFlight(app: app)
            ?? appStore(app: app, update: update)
            ?? updateSource(app: app, update: update)
            ?? sparkleFeed(app: app)
            ?? electron(app: app)
    }

    private static func microsoftAutoUpdate(app: InstalledApp) -> ManagedUpdaterInfo? {
        let id = app.bundleIdentifier.lowercased()
        let path = app.path.lowercased()
        guard id == "com.microsoft.autoupdate2" || path.contains("microsoft autoupdate") else {
            return nil
        }
        return ManagedUpdaterInfo(
            kind: .microsoftAutoUpdate,
            displayName: "Microsoft AutoUpdate",
            actionTitle: "Open Microsoft AutoUpdate",
            actionURL: URL(fileURLWithPath: "/Applications/Microsoft AutoUpdate.app"),
            note: "Microsoft apps update through Microsoft AutoUpdate.",
            bundleIdentifier: app.bundleIdentifier)
    }

    private static func adobeCreativeCloud(app: InstalledApp) -> ManagedUpdaterInfo? {
        let id = app.bundleIdentifier.lowercased()
        let path = app.path.lowercased()
        guard id.hasPrefix("com.adobe.") || path.contains("adobe creative cloud") || path.contains("/adobe ") else {
            return nil
        }
        let candidates = [
            "/Applications/Adobe Creative Cloud/Adobe Creative Cloud.app",
            "/Applications/Utilities/Adobe Creative Cloud/ACC/Creative Cloud.app",
            "/Applications/Adobe Creative Cloud/ACC/Creative Cloud.app",
        ]
        let url = candidates.first { FileManager.default.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
        return ManagedUpdaterInfo(
            kind: .adobeCreativeCloud,
            displayName: "Adobe Creative Cloud",
            actionTitle: "Open Adobe Creative Cloud",
            actionURL: url,
            note: "Adobe apps update through Adobe Creative Cloud.",
            bundleIdentifier: app.bundleIdentifier)
    }

    private static func setapp(app: InstalledApp) -> ManagedUpdaterInfo? {
        let id = app.bundleIdentifier.lowercased()
        let path = app.path.lowercased()
        guard path.contains("/setapp/") || id.contains("setapp") else { return nil }
        return ManagedUpdaterInfo(
            kind: .setapp,
            displayName: "Setapp",
            actionTitle: "Open Setapp",
            actionURL: URL(fileURLWithPath: "/Applications/Setapp.app"),
            note: "Setapp keeps this app up to date.",
            bundleIdentifier: app.bundleIdentifier)
    }

    private static func testFlight(app: InstalledApp) -> ManagedUpdaterInfo? {
        let id = app.bundleIdentifier.lowercased()
        let path = app.path.lowercased()
        guard id.contains("testflight") || path.contains("testflight") else { return nil }
        return ManagedUpdaterInfo(
            kind: .testFlight,
            displayName: "TestFlight",
            actionTitle: "Open TestFlight",
            actionURL: URL(fileURLWithPath: "/Applications/TestFlight.app"),
            note: "TestFlight keeps this beta app up to date.",
            bundleIdentifier: app.bundleIdentifier)
    }

    private static func appStore(app: InstalledApp, update: UpdateInfo?) -> ManagedUpdaterInfo? {
        guard app.isMacAppStore else { return nil }
        let url: URL?
        if let storeID = update?.appStoreID {
            url = URL(string: "macappstore://apps.apple.com/app/id" + String(storeID))
        } else {
            url = URL(string: "macappstore://apps.apple.com/")
        }
        return ManagedUpdaterInfo(
            kind: .appStore,
            displayName: "Mac App Store",
            actionTitle: "Open in App Store",
            actionURL: url,
            note: "The App Store keeps this app up to date.",
            bundleIdentifier: app.bundleIdentifier)
    }

    private static func updateSource(app: InstalledApp, update: UpdateInfo?) -> ManagedUpdaterInfo? {
        guard let update else { return nil }
        switch update.source {
        case .cask:
            return ManagedUpdaterInfo(
                kind: .homebrew,
                displayName: "Homebrew",
                actionTitle: "Update via Homebrew",
                actionURL: nil,
                note: "Homebrew can manage this app's updates.",
                bundleIdentifier: app.bundleIdentifier)
        case .sparkle:
            return ManagedUpdaterInfo(
                kind: .sparkle,
                displayName: "Sparkle",
                actionTitle: "Trigger Sparkle Update",
                actionURL: URL(fileURLWithPath: app.path),
                note: "The app updates itself through Sparkle.",
                bundleIdentifier: app.bundleIdentifier)
        case .github:
            return ManagedUpdaterInfo(
                kind: .gitHub,
                displayName: "GitHub Releases",
                actionTitle: "Open GitHub Release",
                actionURL: update.downloadURL,
                note: "Updates come from the project's GitHub Releases.",
                bundleIdentifier: app.bundleIdentifier)
        case .community:
            return ManagedUpdaterInfo(
                kind: .community,
                displayName: "Community Version Feed",
                actionTitle: "Open App",
                actionURL: URL(fileURLWithPath: app.path),
                note: "This version was reported by the optional community feed.",
                bundleIdentifier: app.bundleIdentifier)
        case .vendor, .mas, .unknown:
            return nil
        }
    }

    private static func sparkleFeed(app: InstalledApp) -> ManagedUpdaterInfo? {
        guard app.sparkleFeedURL != nil else { return nil }
        return ManagedUpdaterInfo(
            kind: .sparkle,
            displayName: "Sparkle",
            actionTitle: "Trigger Sparkle Update",
            actionURL: URL(fileURLWithPath: app.path),
            note: "The app declares a Sparkle update feed.",
            bundleIdentifier: app.bundleIdentifier)
    }

    private static func electron(app: InstalledApp) -> ManagedUpdaterInfo? {
        guard FrameworkProbe.hasFramework("Electron Framework.framework", inAppPath: app.path) else {
            return nil
        }
        return ManagedUpdaterInfo(
            kind: .electron,
            displayName: "Electron",
            actionTitle: "Open App to Update",
            actionURL: URL(fileURLWithPath: app.path),
            note: "The app uses Electron's built-in updater.",
            bundleIdentifier: app.bundleIdentifier)
    }
}
