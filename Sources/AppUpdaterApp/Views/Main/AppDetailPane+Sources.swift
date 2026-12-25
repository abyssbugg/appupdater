import SwiftUI
import Foundation
import AppUpdaterCore

extension AppDetailContent {
    var showAllSourcesDisclosure: some View {
        DisclosureGroup(isExpanded: $showAllSourcesExpanded) {
            DetailCard {
                ForEach(allSourceRows) { sourceRow in
                    Divider().overlay(UpdatestTheme.divider)
                    DetailRow(
                        label: sourceRow.label,
                        value: sourceRow.value,
                        valueColor: sourceRow.value == "Unavailable" || sourceRow.value == "Off"
                            ? UpdatestTheme.secondaryText
                            : UpdatestTheme.primaryText,
                        info: sourceRow.info)
                }
            }
            .padding(.top, 8)
        } label: {
            Text(showAllSourcesExpanded ? "Show Fewer Sources" : "Show All Sources")
                .font(.system(size: 13))
                .foregroundStyle(UpdatestTheme.primaryText)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

    var allSourcesCard: some View {
        DetailCard {
            DetailRow(label: "Installed", value: VersionText.installedDetailed(row.app))
            ForEach(allSourceRows) { sourceRow in
                Divider().overlay(UpdatestTheme.divider)
                DetailRow(
                    label: sourceRow.label,
                    value: sourceRow.value,
                    valueColor: sourceRow.value == "Unavailable" || sourceRow.value == "Off"
                        ? UpdatestTheme.secondaryText
                        : UpdatestTheme.primaryText,
                    info: sourceRow.info)
            }
            if row.check == nil {
                Divider().overlay(UpdatestTheme.divider)
                DetailRow(label: "Status", value: "Not checked yet", valueColor: UpdatestTheme.secondaryText)
            } else if row.check?.verdict == "failed" {
                Divider().overlay(UpdatestTheme.divider)
                DetailRow(label: "Status", value: "Sources could not answer", valueColor: UpdatestTheme.secondaryText)
            }
        }
    }

    struct SourceRowModel: Identifiable {
        let id: String
        let label: String
        let value: String
        let info: String?
    }

    var allSourceRows: [SourceRowModel] {
        var rows: [SourceRowModel] = []
        var seen = Set<SourceKind>()
        let homebrewInstalled = appState.isInstalledViaHomebrew(row)
        if homebrewInstalled, let cask = appState.installedHomebrewCask(for: row) {
            rows.append(SourceRowModel(
                id: "homebrew",
                label: "Homebrew",
                value: cask.latestVersionText ?? cask.installedVersionText ?? "latest",
                info: sourceHelp(.cask)))
        }
        for info in row.check?.candidates ?? [] {
            if info.source == .cask && homebrewInstalled { continue }
            if seen.contains(info.source) { continue }
            seen.insert(info.source)
            rows.append(SourceRowModel(
                id: info.source.rawValue,
                label: shortSourceLabel(info),
                value: VersionText.newest(info),
                info: sourceHelp(info.source)))
        }
        if row.isElectron && !seen.contains(.unknown) {
            rows.append(SourceRowModel(
                id: "electron",
                label: "Electron",
                value: "Unavailable",
                info: sourceHelp(.unknown)))
        }
        if let resolved = row.check?.resolved,
           resolved.source == .unknown,
           resolved.gitHubOwner != nil,
           resolved.gitHubRepo != nil,
           !seen.contains(.github) {
            seen.insert(.github)
            rows.append(SourceRowModel(
                id: "github",
                label: "GitHub",
                value: VersionText.newest(resolved),
                info: sourceHelp(.github)))
        }
        let hasSparkleFramework = FileManager.default.fileExists(
            atPath: row.app.path + "/Contents/Frameworks/Sparkle.framework")
        if !seen.contains(.sparkle),
           row.app.sparkleFeedURL != nil || hasSparkleFramework {
            rows.append(SourceRowModel(
                id: "sparkle",
                label: "Sparkle",
                value: "Unavailable",
                info: sourceHelp(.sparkle)))
        }
        if row.app.isMacAppStore && !seen.contains(.mas) {
            rows.append(SourceRowModel(
                id: "mas",
                label: "App Store",
                value: "Unavailable",
                info: sourceHelp(.mas)))
        }
        if !seen.contains(.community) {
            let configured = !appState.preferences.communityFeedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            rows.append(SourceRowModel(
                id: "community",
                label: "Community",
                value: configured ? "Unavailable" : "Off",
                info: sourceHelp(.community)))
        }
        if rows.isEmpty {
            rows.append(SourceRowModel(id: "none", label: "No Local Source", value: "Unavailable", info: nil))
        }
        return rows
    }

    var secondaryEntries: [UpdateInfo] {
        guard let resolved = row.check?.resolved else { return [] }
        var seen: Set<SourceKind> = [resolved.source]
        var result: [UpdateInfo] = []
        for info in row.check?.candidates ?? [] {
            if seen.contains(info.source) { continue }
            seen.insert(info.source)
            result.append(info)
        }
        if resolved.source == .unknown,
           let owner = resolved.gitHubOwner,
           let repo = resolved.gitHubRepo,
           !seen.contains(.github) {
            result.append(UpdateInfo(
                source: .github,
                newestShortVersion: resolved.newestShortVersion,
                downloadURL: resolved.downloadURL,
                releaseNotes: resolved.releaseNotes,
                releaseNotesURL: resolved.releaseNotesURL,
                gitHubOwner: owner,
                gitHubRepo: repo,
                confidence: .medium,
                sourceDetail: "GitHub release " + owner + "/" + repo))
        }
        return result
    }

    func guidanceText(for info: UpdateInfo) -> String? {
        switch info.source {
        case .unknown:
            return "AppUpdater can't install this update directly. Open the app to check for updates, or use the Direct Download link."
        case .sparkle:
            return "The app updates itself: open it to install this update."
        case .github:
            return "Download it from its GitHub release page."
        case .mas:
            return "Instead of the App Store, you can install this update in Terminal with mas, the App Store's command-line tool. Terminal will ask for your administrator password."
        case .cask:
            if info.hasManualInstaller == true {
                return "Homebrew can't update this app because its cask only provides an installer you run yourself. Download and run this update's installer."
            }
            if info.isVersionMismatch == true {
                return "Homebrew can't compare this app's version, so updating reinstalls the cask."
            }
            if info.isPackage == true || info.adoptionRequiresSudo == true {
                return "To install this update, you'll need to provide your administrator password."
            }
            return nil
        case .vendor, .community:
            return nil
        }
    }

    func primarySourceCard(_ info: UpdateInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(sourceLabel(info))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                DetailInfoIcon(help: sourceHelp(info.source))
                Spacer(minLength: 8)
                Text(VersionText.newest(info))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .textSelection(.enabled)
            }
            if let token = appState.displayCaskToken(for: row) ?? info.caskToken, !token.isEmpty {
                Button {
                    if let url = URL(string: "https://formulae.brew.sh/cask/" + token) {
                        appState.openURL(url)
                    }
                } label: {
                    Text(token)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(UpdatestTheme.accent)
                }
                .buttonStyle(.plain)
            } else if let owner = info.gitHubOwner, let repo = info.gitHubRepo {
                Button {
                    if let url = URL(string: "https://github.com/" + owner + "/" + repo) {
                        appState.openURL(url)
                    }
                } label: {
                    Text(owner + "/" + repo)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(UpdatestTheme.accent)
                }
                .buttonStyle(.plain)
            }
            if let guidance = guidanceText(for: info) {
                Text(guidance)
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider().overlay(UpdatestTheme.divider)
            HStack(alignment: .firstTextBaseline) {
                Text("Compatibility")
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                Spacer(minLength: 8)
                Text(compatibilityText(info))
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                    .multilineTextAlignment(.trailing)
            }
            if row.isElectron && info.source != .unknown {
                Divider().overlay(UpdatestTheme.divider)
                HStack(alignment: .firstTextBaseline) {
                    Text("Electron")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                    DetailInfoIcon(help: sourceHelp(.unknown))
                    Spacer(minLength: 8)
                    Text("Unavailable")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                }
            }
            Divider().overlay(UpdatestTheme.divider)
            Text("Direct Download")
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.secondaryText)
            if let url = info.downloadURL {
                HStack(spacing: 8) {
                    Button {
                        appState.openURL(url)
                    } label: {
                        Text(url.absoluteString)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(UpdatestTheme.accent)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .buttonStyle(.plain)
                    Spacer(minLength: 4)
                    Button {
                        appState.copyToPasteboard(url.absoluteString)
                    } label: {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 12))
                            .foregroundStyle(UpdatestTheme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help("Copy download URL")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.18)))
            } else {
                Text("Not provided")
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.secondaryText)
            }
            if info.source != .unknown, let detail = sourceDetailText(info), !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if info.source == .community {
                HStack {
                    Spacer()
                    communityActionsMenu
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.selectedCardBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(UpdatestTheme.accent, lineWidth: 1.5))
    }

    var communityActionsMenu: some View {
        Menu {
            if let claim = row.check?.resolved?.newestShortVersion {
                Button("Skip Update") {
                    Task { await appState.list.ignoreVersion(row.app.bundleIdentifier, claim) }
                }
                Menu("Skip Update Temporarily") {
                    Button("1 Day") {
                        Task {
                            await appState.addIgnore(
                                kind: .versionSkipTemporary,
                                target: row.app.bundleIdentifier,
                                version: claim,
                                durationSeconds: 86400)
                        }
                    }
                    Button("1 Week") {
                        Task {
                            await appState.addIgnore(
                                kind: .versionSkipTemporary,
                                target: row.app.bundleIdentifier,
                                version: claim,
                                durationSeconds: 7 * 86400)
                        }
                    }
                    Button("1 Month") {
                        Task {
                            await appState.addIgnore(
                                kind: .versionSkipTemporary,
                                target: row.app.bundleIdentifier,
                                version: claim,
                                durationSeconds: 30 * 86400)
                        }
                    }
                }
            }
            Button("Stop Sharing with Community Feed") {
                Task { await appState.addIgnore(kind: .api, target: row.app.bundleIdentifier) }
            }
            Button("Community Feed Settings…") {
                appState.requestSettingsSheet(.network)
            }
        } label: {
            HStack(spacing: 4) {
                Text("Actions")
                    .font(.system(size: 12, weight: .medium))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(UpdatestTheme.primaryText)
            .padding(.horizontal, 12)
            .frame(height: 24)
            .background(Capsule().fill(UpdatestTheme.buttonBackground))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    func secondarySourceCard(_ info: UpdateInfo) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(sourceLabel(info))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(UpdatestTheme.primaryText)
            DetailInfoIcon(help: sourceHelp(info.source))
            Spacer(minLength: 8)
            Text(VersionText.newest(info))
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.secondaryText)
                .textSelection(.enabled)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

    var communityStatusCard: some View {
        let configured = !appState.preferences.communityFeedURL
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("Community")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(UpdatestTheme.primaryText)
            DetailInfoIcon(help: sourceHelp(.community))
            Spacer(minLength: 8)
            Text(configured ? "Unavailable" : "Off")
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.secondaryText)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

    var storeNotice: some View {
        Label("Mac App Store app — updates normally happen in the App Store. AppUpdater can also stage an optional Homebrew adoption below; you run the command.",
              systemImage: "app.badge.fill")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    var lastChecked: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            if let checked = row.app.checkedAt {
                Text("Last checked: " + RelativeText.string(for: checked, relativeTo: context.date))
                    .font(.system(size: 11))
                    .foregroundStyle(UpdatestTheme.tertiaryText)
            }
        }
    }

    // MARK: - Metadata

    var websiteURL: URL? {
        if let resolved = row.check?.resolved, let url = homepageURL(from: resolved) { return url }
        for info in row.check?.candidates ?? [] {
            if let url = homepageURL(from: info) { return url }
        }
        if let token = appState.displayCaskToken(for: row) {
            return URL(string: "https://formulae.brew.sh/cask/" + token)
        }
        if let id = appState.appStoreID(for: row) {
            return URL(string: "https://apps.apple.com/app/id" + String(id))
        }
        return nil
    }

    func homepageURL(from info: UpdateInfo) -> URL? {
        if info.source == .cask, let notes = info.releaseNotes,
           let url = URL(string: notes), let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return url
        }
        if let owner = info.gitHubOwner, let repo = info.gitHubRepo, !owner.isEmpty, !repo.isEmpty {
            return URL(string: "https://github.com/" + owner + "/" + repo)
        }
        if info.source == .mas, let id = info.appStoreID {
            return URL(string: "https://apps.apple.com/app/id" + String(id))
        }
        return nil
    }

    func sourceLabel(_ info: UpdateInfo) -> String {
        if info.source == .unknown && row.isElectron { return "Electron" }
        if info.source == .cask && appState.isInstalledViaHomebrew(row) { return "Homebrew" }
        return SourceStyle.label(for: info.source)
    }

    func shortSourceLabel(_ info: UpdateInfo) -> String {
        if info.source == .unknown && row.isElectron { return "Electron" }
        if info.source == .cask { return "Homebrew Catalog" }
        return SourceStyle.label(for: info.source)
    }

    func sourceHelp(_ source: SourceKind) -> String {
        switch source {
        case .vendor: return "The vendor's public release feed."
        case .cask: return "Public Homebrew cask index. Self-attested metadata; verified before install."
        case .sparkle: return "The app's own Sparkle update feed."
        case .mas: return "Mac App Store lookup."
        case .github: return "GitHub Releases."
        case .community: return "Optional serverless community version feed. Off by default; no proprietary Updatest Network data is used."
        case .unknown: return "Electron's built-in updater feed is least-trusted and only consulted when no other source answers."
        }
    }

    func compatibilityText(_ info: UpdateInfo) -> String {
        if let minimum = info.minimumSystemVersion, !minimum.isEmpty {
            return "Requires macOS " + minimum + " or later"
        }
        if info.requiresAppleSilicon == true {
            return "Requires Apple silicon"
        }
        return "Not specified"
    }

    func sourceDetailText(_ info: UpdateInfo) -> String? {
        if info.source == .community, let count = info.communityDeviceCount {
            var text = "Reported by " + String(count) + " Macs"
            if let pct = info.communityPercentage {
                text += " (" + String(format: "%.0f", pct) + "%)"
            }
            text += ". This update may not be available for your Mac yet."
            return text
        }
        if info.source == .cask { return nil }
        return info.sourceDetail
    }

    func versionMismatchNotice(_ info: UpdateInfo) -> some View {
        let bundleID = row.app.bundleIdentifier
        let current = appState.unverifiedPreference(for: bundleID)
        let appVersion = row.app.shortVersion ?? "unknown"
        let latest = info.newestShortVersion
        let explanation: String
        switch current {
        case .alwaysShow:
            explanation = "You're seeing it because this app is set to Always Show these updates. Choose Never Show from this notice's menu to hide them."
        case .neverShow:
            explanation = "You're seeing it because this notice is still open. Choose Use Global Setting to follow Settings again."
        case .useGlobalSetting:
            explanation = "You're seeing it because Show all Homebrew updates is on in Settings → Discovery. To stop seeing updates like this for this app, choose Never Show from this notice's menu."
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Version Mismatch")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(UpdatestTheme.primaryText)
            Text("Homebrew says version " + latest + " is available, but the app itself says it's on "
                + appVersion + ", and AppUpdater can't confirm " + latest + " is actually newer.")
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text("Often the app has already updated itself, or it numbers its versions differently from Homebrew, so this may not be a real update.")
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(explanation)
                .font(.system(size: 11))
                .foregroundStyle(UpdatestTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            Menu {
                ForEach(UnverifiedUpdatePreference.allCases, id: \.self) { choice in
                    Button((current == choice ? "✓ " : "") + choice.title) {
                        appState.setUnverifiedPreference(choice, for: bundleID)
                    }
                }
            } label: {
                Text("Show Updates Like This")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(UpdatestTheme.accent)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

    var appManagementNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AppUpdater needs App Management permission to update apps.")
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Settings to allow AppUpdater to update apps") {
                appState.openAppManagementSettings()
            }
            .buttonStyle(SettingsGrayButtonStyle())
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

}
