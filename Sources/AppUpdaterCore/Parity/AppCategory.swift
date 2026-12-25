import Foundation

/// Updatest-style sidebar categories for the Apps list.
public enum AppCategory: String, CaseIterable, Codable, Sendable {
    case all
    case updates
    case adoptable
    case skipped
    case outOfSync
    case ignored
    case ignoredByYou
    case ignoredSetapp
    case ignoredTestFlight
    case ignoredAdoption
    case ignoredAPI
    case ignoredPinned
    case missingApp
    case warningHomebrew
    case warningSparkle
    case deprecatedHomebrew
    case disabledHomebrew
    case noLocalSource
    case manual
    case api
    case managedUpdater
    case electron
    case gitHub
    case homebrewCatalog
    case sparkle
    case appStore
    case homebrewCask
    case testFlight
    case setapp
    case iosApp
    case systemApp

    public var title: String {
        switch self {
        case .all: return "All"
        case .updates: return "Updates"
        case .adoptable: return "Adoptable"
        case .skipped: return "Skipped"
        case .outOfSync: return "Out of Sync"
        case .ignored: return "Ignored"
        case .ignoredByYou: return "Ignored by You"
        case .ignoredSetapp: return "Ignored Setapp"
        case .ignoredTestFlight: return "Ignored TestFlight"
        case .ignoredAdoption: return "Adoption Ignored"
        case .ignoredAPI: return "Community Ignored"
        case .ignoredPinned: return "Pinned"
        case .missingApp: return "Missing App"
        case .warningHomebrew: return "Homebrew Warnings"
        case .warningSparkle: return "Sparkle Warnings"
        case .deprecatedHomebrew: return "Deprecated in Homebrew"
        case .disabledHomebrew: return "Disabled in Homebrew"
        case .noLocalSource: return "No Local Source"
        case .manual: return "Manual Sources"
        case .api: return "Community"
        case .managedUpdater: return "Managed Updaters"
        case .electron: return "Electron"
        case .gitHub: return "GitHub"
        case .homebrewCatalog: return "Homebrew Catalog"
        case .sparkle: return "Sparkle"
        case .appStore: return "App Store"
        case .homebrewCask: return "Homebrew Casks"
        case .testFlight: return "TestFlight"
        case .setapp: return "Setapp"
        case .iosApp: return "iOS Apps"
        case .systemApp: return "System Apps"
        }
    }

    public var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .updates: return "arrow.down.circle"
        case .adoptable: return "shippingbox.and.arrow.backward"
        case .skipped: return "forward.end"
        case .outOfSync: return "arrow.triangle.2.circlepath"
        case .ignored: return "eye.slash"
        case .ignoredByYou: return "person.crop.circle.badge.xmark"
        case .ignoredSetapp: return "square.stack.3d.up"
        case .ignoredTestFlight: return "airplane"
        case .ignoredAdoption: return "shippingbox"
        case .ignoredAPI: return "dot.radiowaves.left.and.right"
        case .ignoredPinned: return "pin"
        case .missingApp: return "questionmark.app"
        case .warningHomebrew: return "exclamationmark.triangle"
        case .warningSparkle: return "sparkle"
        case .deprecatedHomebrew: return "exclamationmark.octagon"
        case .disabledHomebrew: return "xmark.octagon"
        case .noLocalSource: return "questionmark.app.dashed"
        case .manual: return "hand.point.up.left"
        case .api: return "dot.radiowaves.left.and.right"
        case .managedUpdater: return "gearshape.2"
        case .electron: return "atom"
        case .gitHub: return "chevron.left.forwardslash.chevron.right"
        case .homebrewCatalog: return "shippingbox"
        case .sparkle: return "sparkles"
        case .appStore: return "app.badge"
        case .homebrewCask: return "shippingbox.fill"
        case .testFlight: return "airplane"
        case .setapp: return "square.stack.3d.up.fill"
        case .iosApp: return "iphone"
        case .systemApp: return "gearshape"
        }
    }

    /// Categories shown in the Apps sidebar (Updatest order).
    public static let appsSidebar: [AppCategory] = [
        .all, .updates, .adoptable, .skipped, .outOfSync, .ignored,
        .ignoredByYou, .ignoredSetapp, .ignoredTestFlight, .ignoredAdoption,
        .ignoredAPI, .ignoredPinned, .missingApp, .warningHomebrew,
        .warningSparkle, .deprecatedHomebrew, .disabledHomebrew,
        .noLocalSource, .manual, .api, .managedUpdater, .electron,
        .gitHub, .homebrewCatalog, .sparkle, .appStore, .homebrewCask,
        .testFlight, .setapp, .iosApp, .systemApp,
    ]
}

/// Context needed to classify rows without inventing facts.
public struct AppCategoryContext: Sendable {
    public var ignoreEntries: [IgnoreEntry]
    public var manualBundleIDs: Set<String>
    public var apiBundleIDs: Set<String>
    public var pinnedCasks: Set<String>
    public var pinnedFormulae: Set<String>
    public var homebrewBundleIDs: Set<String>
    public var now: Date

    public init(
        ignoreEntries: [IgnoreEntry] = [],
        manualBundleIDs: Set<String> = [],
        apiBundleIDs: Set<String> = [],
        pinnedCasks: Set<String> = [],
        pinnedFormulae: Set<String> = [],
        homebrewBundleIDs: Set<String> = [],
        now: Date = Date()
    ) {
        self.ignoreEntries = ignoreEntries
        self.manualBundleIDs = manualBundleIDs
        self.apiBundleIDs = apiBundleIDs
        self.pinnedCasks = pinnedCasks
        self.pinnedFormulae = pinnedFormulae
        self.homebrewBundleIDs = homebrewBundleIDs
        self.now = now
    }
}

/// Pure category predicate over an AppRow + context.
public enum AppCategoryFilter {
    public static func admits(_ row: AppRow, category: AppCategory, context: AppCategoryContext) -> Bool {
        switch category {
        case .all: return !row.app.isSystemApp
        case .updates: return row.updateAvailable
        case .adoptable: return row.isAdoptable && !context.homebrewBundleIDs.contains(row.app.bundleIdentifier)
        case .skipped: return row.isSkipped(in: context)
        case .outOfSync: return row.isOutOfSync
        case .ignored: return row.isIgnored(in: context)
        case .ignoredByYou: return row.isIgnoredByUser(in: context)
        case .ignoredSetapp: return row.isIgnored(kind: .setapp, in: context)
        case .ignoredTestFlight: return row.isIgnored(kind: .testFlight, in: context)
        case .ignoredAdoption: return row.isIgnored(kind: .adoption, in: context)
        case .ignoredAPI: return row.isIgnored(kind: .api, in: context)
        case .ignoredPinned: return row.isIgnored(kind: .pinned, in: context) || row.isPinned(in: context)
        case .missingApp: return row.isMissingApp
        case .warningHomebrew: return row.hasHomebrewWarning
        case .warningSparkle: return row.hasSparkleWarning
        case .deprecatedHomebrew: return row.isDeprecatedHomebrew
        case .disabledHomebrew: return row.isDisabledHomebrew
        case .noLocalSource: return row.isNoLocalSource
        case .manual: return context.manualBundleIDs.contains(row.app.bundleIdentifier)
        case .api: return context.apiBundleIDs.contains(row.app.bundleIdentifier) || row.categorySources.contains(.community)
        case .managedUpdater: return row.isManagedUpdater
        case .electron: return row.isElectron
        case .gitHub: return row.categorySources.contains(.github)
        case .homebrewCatalog: return row.categorySources.contains(.cask)
        case .sparkle: return row.categorySources.contains(.sparkle) || row.app.sparkleFeedURL != nil
        case .appStore: return row.app.isMacAppStore
        case .homebrewCask: return row.isHomebrewCask || context.homebrewBundleIDs.contains(row.app.bundleIdentifier)
        case .testFlight: return row.isTestFlight
        case .setapp: return row.isSetapp
        case .iosApp: return row.isIOSApp
        case .systemApp: return row.app.isSystemApp
        }
    }
}

public extension AppRow {
    /// Sources that answered for this row (resolved claim first, else candidates).
    var categorySources: [SourceKind] {
        if let source = check?.resolved?.source { return [source] }
        var seen: [SourceKind] = []
        for candidate in check?.candidates ?? [] where !seen.contains(candidate.source) {
            seen.append(candidate.source)
        }
        return seen
    }

    /// True when the user ignored the app (permanent rule or ignore store).
    func isIgnored(in context: AppCategoryContext) -> Bool {
        decision.ignoredBundle || decision.ignoredVersion || isIgnoredByUser(in: context)
    }

    func isIgnoredByUser(in context: AppCategoryContext) -> Bool {
        if decision.ignoredBundle || decision.ignoredVersion { return true }
        return context.ignoreEntries.contains { entry in
            guard !entry.isExpired(at: context.now) else { return false }
            return (entry.kind == .appTemporary || entry.kind == .appPermanent)
                && entry.target == app.bundleIdentifier
        }
    }

    func isSkipped(in context: AppCategoryContext) -> Bool {
        if decision.ignoredVersion { return true }
        return context.ignoreEntries.contains { entry in
            guard !entry.isExpired(at: context.now), entry.target == app.bundleIdentifier else { return false }
            switch entry.kind {
            case .versionSkip, .versionSkipTemporary:
                if let entryVersion = entry.version, let claim = check?.resolved?.newestShortVersion {
                    return entryVersion == claim
                }
                return true
            default:
                return false
            }
        }
    }

    func isIgnored(kind: IgnoreKind, in context: AppCategoryContext) -> Bool {
        context.ignoreEntries.contains {
            !$0.isExpired(at: context.now)
                && ($0.kind == kind || $0.kind.baseKind == kind.baseKind)
                && $0.target == app.bundleIdentifier
        }
    }

    func isPinned(in context: AppCategoryContext) -> Bool {
        let tokens = Set(CaskMatching.tokens(from: app.bundleIdentifier))
            .union(Set(CaskMatching.tokens(from: app.name)))
        if context.pinnedCasks.contains(where: { tokens.contains($0.lowercased()) }) { return true }
        return context.pinnedFormulae.contains(where: { tokens.contains($0.lowercased()) })
    }

    /// A cask candidate exists for a non-MAS app that is not already cask-managed.
    var isAdoptable: Bool {
        guard !app.isMacAppStore, !isHomebrewCask else { return false }
        return check?.candidates.contains { candidate in
            guard candidate.source == .cask else { return false }
            if candidate.isDisabled == true { return false }
            if candidate.isDeprecated == true { return false }
            if candidate.sourceDetail?.lowercased().contains("pkg-artifact") == true { return false }
            if let target = candidate.caskInstallTarget {
                let targetName = URL(fileURLWithPath: target).lastPathComponent.lowercased()
                let installedName = URL(fileURLWithPath: app.path).lastPathComponent.lowercased()
                if !targetName.isEmpty, targetName != installedName { return false }
            }
            return true
        } == true
    }

    /// Homebrew's record is older than the installed app (out of sync).
    var isOutOfSync: Bool {
        guard let installed = app.shortVersion,
              let cask = check?.candidates.first(where: { $0.source == .cask })?.newestShortVersion
        else { return false }
        return VersionOracle().compare(installed, cask) == .greater
    }

    var isMissingApp: Bool {
        if let detail = check?.resolved?.sourceDetail?.lowercased(), detail.contains("missing") { return true }
        return !FileManager.default.fileExists(atPath: app.path)
    }

    var hasHomebrewWarning: Bool {
        check?.failures.contains { $0.kind == .cask } == true
            || check?.resolved?.sourceDetail?.lowercased().contains("warning") == true
    }

    var hasSparkleWarning: Bool {
        check?.failures.contains { $0.kind == .sparkle } == true
    }

    var isDeprecatedHomebrew: Bool {
        check?.resolved?.sourceDetail?.lowercased().contains("deprecated") == true
            || check?.candidates.contains { $0.sourceDetail?.lowercased().contains("deprecated") == true } == true
    }

    var isDisabledHomebrew: Bool {
        check?.resolved?.sourceDetail?.lowercased().contains("disabled") == true
            || check?.candidates.contains { $0.sourceDetail?.lowercased().contains("disabled") == true } == true
    }

    var isNoLocalSource: Bool {
        guard let check else { return false }
        return check.candidates.isEmpty && check.failures.isEmpty && check.verdict == "unknown"
    }

    var isManagedUpdater: Bool {
        let id = app.bundleIdentifier.lowercased()
        let path = app.path.lowercased()
        return id == "com.microsoft.autoupdate2"
            || id.hasPrefix("com.adobe.")
            || path.contains("microsoft autoupdate")
            || path.contains("adobe creative cloud")
            || path.contains("/setapp/")
            || path.contains("testflight")
    }

    var isElectron: Bool {
        if check?.candidates.contains(where: { $0.sourceDetail?.lowercased().contains("electron") == true }) == true {
            return true
        }
        return FileManager.default.fileExists(
            atPath: app.path + "/Contents/Frameworks/Electron Framework.framework")
    }

    var isHomebrewCask: Bool {
        app.path.contains("/Caskroom/")
    }

    var isTestFlight: Bool {
        app.bundleIdentifier.lowercased().contains("testflight")
            || app.path.lowercased().contains("testflight")
    }

    var isSetapp: Bool {
        app.path.contains("/Setapp/") || app.bundleIdentifier.lowercased().contains("setapp")
    }

    var isIOSApp: Bool {
        let plist = InfoProbe.infoDictionary(appBundleURL: URL(fileURLWithPath: app.path, isDirectory: true))
        if let families = plist["UIDeviceFamily"] as? [Int] {
            return families.contains(1) || families.contains(2)
        }
        return false
    }
}
