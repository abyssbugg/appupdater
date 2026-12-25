import SwiftUI
import AppKit
import AppUpdaterCore

// MARK: - Shared visual language (Updatest-parity main window)

/// Real app icon from disk (also used by the menu-bar rows).
struct AppIconView: View {
    let path: String
    var size: CGFloat = 36

    @MainActor private static let iconCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 400
        return cache
    }()

    @MainActor private static func cachedIcon(for path: String) -> NSImage {
        let key = path as NSString
        if let cached = iconCache.object(forKey: key) { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        iconCache.setObject(image, forKey: key)
        return image
    }

    var body: some View {
        Image(nsImage: Self.cachedIcon(for: path))
            .resizable()
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
    }
}

/// One source kind → one user-facing name, everywhere (Updatest captions:
/// "Homebrew Catalog", "Sparkle", "App Store", "GitHub"). `.unknown` carries the
/// least-trusted claims (Electron / derived feeds — LOCKED decision 12).
enum SourceStyle {
    static func label(for kind: SourceKind) -> String {
        switch kind {
        case .vendor: return "Vendor API"
        case .cask: return "Homebrew Catalog"
        case .sparkle: return "Sparkle"
        case .mas: return "App Store"
        case .github: return "GitHub"
        case .community: return "Community"
        case .unknown: return "Electron"
        }
    }

    /// Plain sentence for the "Discovered via …" card. User sentences only —
    /// engine provenance notes never render (UI parity sprint rule).
    static func discoverySentence(for kind: SourceKind) -> String {
        switch kind {
        case .vendor:
            return "The newest version was found in the vendor's public release feed."
        case .cask:
            return "The newest version was found in the public Homebrew cask index."
        case .sparkle:
            return "The newest version was found in the app's own Sparkle update feed."
        case .mas:
            return "The newest version was found through the Mac App Store lookup."
        case .github:
            return "The newest version was found in the project's GitHub Releases."
        case .community:
            return "The newest version was reported by the optional community version feed."
        case .unknown:
            return "The newest version came from the app's Electron update metadata; it is shown for information only."
        }
    }

    /// Order used by the Source filter menu.
    static let menuOrder: [SourceKind] = [.mas, .cask, .vendor, .sparkle, .github, .community, .unknown]
}

/// Version strings the Updatest way: "short (build)" when a distinct build exists.
enum VersionText {
    static func installed(_ app: InstalledApp) -> String {
        let short = app.shortVersion ?? "?"
        if short.contains("-") { return short }
        if let build = app.bundleVersion, !build.isEmpty, build != short {
            return "\(short) (\(build))"
        }
        return short
    }

    /// Detail-pane spelling: always includes the build when it differs from
    /// the short version, even for hyphenated versions (Updatest shows
    /// "6.7.0-demo (42.6320128)" in the Installed card).
    static func installedDetailed(_ app: InstalledApp) -> String {
        let short = app.shortVersion ?? "?"
        if let build = app.bundleVersion, !build.isEmpty, build != short {
            return "\(short) (\(build))"
        }
        return short
    }

    static func newest(_ info: UpdateInfo) -> String {
        if let build = info.newestBuild ?? info.newestBundleVersion,
           !build.isEmpty, build != info.newestShortVersion {
            return "\(info.newestShortVersion) (\(build))"
        }
        return info.newestShortVersion
    }
}

/// "9 mins ago" / "in 7 hours" — the Updatest footer phrasing.
enum RelativeText {
    static func string(for date: Date, relativeTo now: Date = Date()) -> String {
        let delta = date.timeIntervalSince(now)
        let seconds = Int(abs(delta))
        if seconds < 60 {
            return delta <= 0 ? "just now" : "in under a minute"
        }
        func unit(_ value: Int, _ singular: String, _ plural: String) -> String {
            value == 1 ? singular : plural
        }
        if seconds < 3600 {
            let minutes = max(1, seconds / 60)
            let text = String(minutes) + " " + unit(minutes, "min", "mins")
            return delta <= 0 ? text + " ago" : "in " + text
        }
        if seconds < 86400 {
            let hours = seconds / 3600
            let text = String(hours) + " " + unit(hours, "hour", "hours")
            return delta <= 0 ? text + " ago" : "in " + text
        }
        let days = seconds / 86400
        let text = String(days) + " " + unit(days, "day", "days")
        return delta <= 0 ? text + " ago" : "in " + text
    }
}

extension AppRow {
    /// True when the app is running right now (Updatest's dot under the icon).
    @MainActor var isRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == app.bundleIdentifier
        }
    }

    /// Sources that ANSWERED for this app: the resolved claim's source, else
    /// every distinct candidate source (a "current" verdict has candidates but
    /// no resolved claim — showing it as "No Source" was a live honesty bug).
    var answeringSources: [SourceKind] {
        if let source = check?.resolved?.source { return [source] }
        var seen: [SourceKind] = []
        for candidate in check?.candidates ?? [] where !seen.contains(candidate.source) {
            seen.append(candidate.source)
        }
        return seen
    }

    /// "Homebrew, Sparkle" — Updatest's sources caption.
    var answeringSourcesText: String? {
        let sources = answeringSources
        return sources.isEmpty ? nil : sources.map(SourceStyle.label(for:)).joined(separator: ", ")
    }

    /// Every source Updatest would count for this app: installed Homebrew cask,
    /// Electron metadata, Sparkle feed/framework, and any candidate sources.
    /// The first label is the primary source shown in the Source column.
    func sourceLabels(homebrewInstalled: Bool) -> [String] {
        var labels: [String] = []
        var handled = Set<SourceKind>()
        func add(_ label: String) {
            if !labels.contains(label) { labels.append(label) }
        }
        if homebrewInstalled {
            add("Homebrew")
            handled.insert(.cask)
        } else if let resolved = check?.resolved {
            add(SourceStyle.label(for: resolved.source))
            handled.insert(resolved.source)
        }
        if !app.isMacAppStore && isElectron && !homebrewInstalled {
            add("Electron")
            handled.insert(.unknown)
        }
        let sparkleCandidate = check?.candidates.first { $0.source == .sparkle }
        let sparkleNewer: Bool = {
            guard let candidate = sparkleCandidate, let installed = app.shortVersion else { return false }
            return VersionOracle().compare(candidate.newestShortVersion, installed) == .greater
        }()
        let hasSparkleFramework = FileManager.default.fileExists(
            atPath: app.path + "/Contents/Frameworks/Sparkle.framework")
        if !app.isMacAppStore,
           app.sparkleFeedURL != nil || hasSparkleFramework || sparkleCandidate != nil {
            let resolvedIsCask = check?.resolved?.source == .cask
            if !(resolvedIsCask && !sparkleNewer) {
                add("Sparkle")
            }
        }
        handled.insert(.sparkle)
        if app.isMacAppStore {
            add("App Store")
            handled.insert(.mas)
        }
        for candidate in check?.candidates ?? [] where !handled.contains(candidate.source) {
            add(SourceStyle.label(for: candidate.source))
        }
        return labels
    }

    /// "Homebrew, +2 more" — Updatest's Source column caption.
    func sourceSummary(homebrewInstalled: Bool) -> String {
        let labels = sourceLabels(homebrewInstalled: homebrewInstalled)
        guard let first = labels.first else { return "No Local Source" }
        if labels.count == 1 { return first }
        return first + ", +" + String(labels.count - 1) + " more"
    }

    /// A rules-muted update: the source claims newer, a rule hides it.
    var isMutedUpdate: Bool { check?.verdict == "update" && !updateAvailable }

    /// Planner-derived installability for the resolved claim (nil when there
    /// is no update to install). The UI uses this to disable/annotate Update…
    /// with the exact refusal reason instead of offering a dead button.
    var installability: InstallPlanner.Installability? {
        guard updateAvailable, let update = check?.resolved else { return nil }
        return InstallPlanner.installability(app: app, update: update)
    }

    /// The row can run the in-app verified update chain.
    var canUpdateInApp: Bool {
        guard updateAvailable, !app.isMacAppStore else { return false }
        return installability == .installable
    }

    /// Why Update… is unavailable for an otherwise-updatable row.
    var installabilityReason: String? {
        guard updateAvailable, !app.isMacAppStore else { return nil }
        if case .refused(let reason) = installability { return reason }
        return nil
    }

    /// Installed demo/trial build with a newer release: label as a paid upgrade.
    var isPaidUpgrade: Bool {
        updateAvailable && UpgradePolicy.isPaidUpgradeCandidate(installedVersion: app.shortVersion)
    }

    var updateActionLabel: String {
        UpgradePolicy.actionLabel(installedVersion: app.shortVersion)
    }
}

/// Updatest's soft gray capsule buttons (Update…, Open App, Adopt…).
struct CapsuleButtonStyle: ButtonStyle {
    var large = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(large ? .body.weight(.semibold) : .callout.weight(.medium))
            .padding(.horizontal, large ? 16 : 13)
            .padding(.vertical, large ? 7 : 5)
            .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.22 : 0.12)))
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.45)
    }
}

/// A menu that looks like Updatest's "Options ⌄" / "Actions ⌄" capsules.
struct CapsuleMenu<Content: View>: View {
    let title: String
    var large = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        // macOS draws a Menu label's image BEFORE its text; the chevron is
        // drawn beside the menu instead so it reads "Options ⌄" like Updatest.
        HStack(spacing: 6) {
            Menu(content: content) { Text(title) }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            Image(systemName: "chevron.down")
                .font(.caption.weight(.semibold))
                .allowsHitTesting(false)
        }
        .font(large ? .body.weight(.medium) : .callout.weight(.medium))
        .padding(.horizontal, large ? 16 : 13)
        .padding(.vertical, large ? 7 : 5)
        .background(Capsule().fill(Color.primary.opacity(0.12)))
    }
}
