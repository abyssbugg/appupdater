import SwiftUI
import AppKit
import AppUpdaterCore

/// Updatest's Source menu: All, one entry per source kind, No Source.
enum SourceFilter: Hashable {
    case all
    case appStore
    case homebrew
    case homebrewCatalog
    case sparkle
    case github
    case electron
    case managedUpdater
    case community
    case manual
    case noSource

    var title: String {
        switch self {
        case .all: return "All"
        case .appStore: return "App Store"
        case .homebrew: return "Homebrew"
        case .homebrewCatalog: return "Homebrew Catalog"
        case .sparkle: return "Sparkle"
        case .github: return "GitHub"
        case .electron: return "Electron"
        case .managedUpdater: return "Managed Updater"
        case .community: return "Community"
        case .manual: return "Manual"
        case .noSource: return "No Local Source"
        }
    }
}

/// Left pane: Updatest's Apps table. Header "Apps" + subtitle, refresh and
/// Update All, column headers App / Installed / Available / Source, rows with
/// a blue Update pill or gray Open... pill, and the bottom status bar.
struct AppListPane: View {
    @EnvironmentObject private var appState: AppState
    @Binding var category: AppCategory
    let isRefreshing: Bool
    let lastWindowCheckAt: Date?
    let onRefresh: () -> Void
    @Binding var showDetail: Bool

    @State private var sourceFilter: SourceFilter = .all
    @State private var excludeOtherSources = false
    @State private var confirmUpdateAll = false
    @State private var confirmAdoptRow: AppRow?
    @State private var tagFilter: String?
    @State private var showNewTagAlert = false
    @State private var newTagName = ""
    @State private var tagTargetBundleID: String?

    private var list: ListViewModel { appState.list }

    private var allAppRows: [AppRow] {
        list.rows.filter { !$0.app.isSystemApp }
    }

    private var categoryRows: [AppRow] {
        let context = appState.categoryContext()
        var rows = list.filteredRows.filter {
            AppCategoryFilter.admits($0, category: category, context: context)
        }
        if let tagFilter {
            rows = rows.filter { row in
                appState.tags(for: row.app.bundleIdentifier)
                    .contains { $0.lowercased() == tagFilter }
            }
        }
        rows = rows.filter { row in
            guard let info = row.check?.resolved else { return true }
            if info.isVersionMismatch == true {
                switch appState.unverifiedPreference(for: row.app.bundleIdentifier) {
                case .neverShow: return false
                case .alwaysShow: break
                case .useGlobalSetting:
                    if !appState.preferences.showUnverifiedUpdates { return false }
                }
            }
            let installedIsPrerelease = isPrereleaseVersion(row.app.shortVersion)
            if info.source == .community {
                if info.isPrerelease == true
                    && !appState.preferences.showAPIPreReleaseUpdates
                    && !appState.preferences.showBetaUpdates
                    && !installedIsPrerelease { return false }
                if info.confidence == .low
                    && !appState.preferences.showLowConfidenceAPIUpdates
                    && !appState.preferences.showLessVerifiedUpdates { return false }
                return true
            }
            if info.isPrerelease == true
                && !appState.preferences.showBetaUpdates
                && !installedIsPrerelease { return false }
            if info.source == .cask
                && isPrereleaseVersion(info.newestShortVersion)
                && !appState.preferences.showHomebrewPreReleaseUpdates
                && !installedIsPrerelease { return false }
            if requiresNewerOS(info) && !appState.preferences.showIncompatibleOSUpdates { return false }
            return true
        }
        return rows
    }

    private func isPrereleaseVersion(_ version: String?) -> Bool {
        guard let lower = version?.lowercased() else { return false }
        return lower.contains("beta") || lower.contains("alpha") || lower.contains("nightly")
            || lower.contains("preview") || lower.contains("rc") || lower.contains("-dev")
    }

    private func requiresNewerOS(_ info: UpdateInfo) -> Bool {
        guard let minimum = info.minimumSystemVersion?.trimmingCharacters(in: .whitespacesAndNewlines),
              !minimum.isEmpty else { return false }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let current = String(os.majorVersion) + "." + String(os.minorVersion) + "." + String(os.patchVersion)
        return AppVersion(minimum).compare(to: AppVersion(current)) == .greater
    }

    private var visibleRows: [AppRow] {
        var rows = categoryRows
        if sourceFilter != .all {
            rows = rows.filter { sourceMatches($0, sourceFilter) }
        }
        if excludeOtherSources {
            rows = rows.filter {
                $0.sourceLabels(homebrewInstalled: appState.isInstalledViaHomebrew($0)).count <= 1
            }
        }
        return rows
    }

    private func isInstalledViaHomebrew(_ row: AppRow) -> Bool {
        appState.isInstalledViaHomebrew(row)
    }

    private func sourceMatches(_ row: AppRow, _ filter: SourceFilter) -> Bool {
        switch filter {
        case .all: return true
        case .appStore: return row.app.isMacAppStore
        case .homebrew: return isInstalledViaHomebrew(row)
        case .homebrewCatalog: return !isInstalledViaHomebrew(row) && (row.check?.resolved?.source == .cask || row.isAdoptable)
        case .sparkle:
            return row.app.sparkleFeedURL != nil
                || row.app.sparklePublicEDKey != nil
                || row.answeringSources.contains(.sparkle)
        case .github: return row.answeringSources.contains(.github)
        case .electron: return !row.app.isMacAppStore && row.isElectron
        case .managedUpdater: return row.isManagedUpdater
        case .community: return row.answeringSources.contains(.community)
        case .manual: return appState.categoryContext().manualBundleIDs.contains(row.app.bundleIdentifier)
        case .noSource: return row.answeringSources.isEmpty
        }
    }

    private func sourceCount(_ filter: SourceFilter) -> Int {
        categoryRows.filter { sourceMatches($0, filter) }.count
    }

    private var updatesCount: Int {
        allAppRows.filter(\.updateAvailable).count
    }

    private var needHelpCount: Int {
        allAppRows.filter { $0.updateAvailable && !appState.canUpdate($0) }.count
    }

    private var updatableRows: [AppRow] {
        allAppRows.filter { appState.canUpdate($0) }
    }

    private func categoryCount(_ item: AppCategory) -> Int {
        let context = appState.categoryContext()
        return allAppRows.filter { AppCategoryFilter.admits($0, category: item, context: context) }.count
    }

    private var runningUpdatableRows: [AppRow] {
        updatableRows.filter(\.isRunning)
    }

    private var updateAllDisabled: Bool {
        if appState.isChecking { return true }
        if appState.homebrewActionInFlight != nil { return true }
        if !appState.preferences.hasAppManagementPermission { return true }
        return updatableRows.isEmpty
    }

    private var updateAllHelp: String {
        if appState.isChecking { return "Available once update checks finish" }
        if let inFlight = appState.homebrewActionInFlight {
            if inFlight.contains("uninstall") { return "Available once the uninstall finishes" }
            return "Available once package updates finish"
        }
        if updatesCount == 0 { return "No app updates available" }
        if !appState.preferences.hasAppManagementPermission {
            return "AppUpdater needs App Management permission to update apps"
        }
        if updatableRows.isEmpty {
            if needHelpCount == updatesCount {
                return "Each of these updates needs your input, so there's nothing to update all at once"
            }
            return "These updates need their app reinstalled or an installer run, so update them one at a time"
        }
        return "Update every app that can update in place"
    }

    private func runUpdateAll() {
        for row in updatableRows {
            if appState.isHomebrewManagedUpdate(row) {
                appState.enqueueHomebrewUpdate(row: row)
            } else {
                appState.enqueueInstall(bundleID: row.app.bundleIdentifier)
            }
        }
    }

    private func performUpdate(_ row: AppRow) {
        if appState.isHomebrewManagedUpdate(row) {
            appState.enqueueHomebrewUpdate(row: row)
        } else {
            Task { await appState.requestInstall(bundleID: row.app.bundleIdentifier) }
        }
    }

    private var subtitle: String {
        if updatesCount == 0 {
            return allAppRows.isEmpty ? "No apps found" : "All apps are up to date"
        }
        let updateWord = updatesCount == 1 ? "update" : "updates"
        if needHelpCount == 0 {
            return String(updatesCount) + " " + updateWord + " available"
        }
        return String(updatesCount) + " " + updateWord + " available, "
            + String(needHelpCount) + " need your help"
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            tableHeader
            Divider()
            if visibleRows.isEmpty {
                emptyState
            } else {
                rowsList
            }
            UpdateQueuePanel()
            if appState.showConsole {
                ConsolePanelView()
            }
            UpdatestFooter(
                isRefreshing: isRefreshing,
                lastWindowCheckAt: lastWindowCheckAt,
                onRefresh: onRefresh,
                showDetail: $showDetail)
        }
        .alert("New Tag", isPresented: $showNewTagAlert) {
            TextField("Tag name", text: $newTagName)
            Button("Add") {
                let tag = newTagName
                newTagName = ""
                guard let bundleID = tagTargetBundleID else { return }
                Task { await appState.setTag(bundleID: bundleID, tag: tag) }
            }
            Button("Cancel", role: .cancel) { newTagName = "" }
        } message: {
            Text("Tags are local organization labels; they never change update checks or installs.")
        }
        .onChange(of: appState.pendingTagTarget) { _, target in
            guard let target else { return }
            tagTargetBundleID = target
            appState.pendingTagTarget = nil
            showNewTagAlert = true
        }
        .confirmationDialog(
            runningUpdatableRows.isEmpty
                ? "Update " + String(updatableRows.count) + " apps?"
                : "Some apps you're updating are open",
            isPresented: $confirmUpdateAll,
            titleVisibility: .visible
        ) {
            Button(runningUpdatableRows.isEmpty ? "Update All" : "Close and Update All") {
                runUpdateAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if !runningUpdatableRows.isEmpty && !appState.preferences.suppressOpenAppsAlert {
                Text("Open apps should be closed before updating. They'll be reopened once they're updated. Any unsaved work may be lost.")
            } else {
                Text("Each app is downloaded, verified, backed up and replaced one at a time. "
                    + "You can cancel by quitting; receipts show exactly what happened.")
            }
        }
        .confirmationDialog(
            "Adopt " + (confirmAdoptRow?.app.name ?? "") + " with Homebrew's Version?",
            isPresented: Binding(
                get: { confirmAdoptRow != nil },
                set: { if !$0 { confirmAdoptRow = nil } }),
            titleVisibility: .visible
        ) {
            Button("Adopt with Homebrew") {
                if let row = confirmAdoptRow {
                    Task { await appState.requestAdoptAny(row: row) }
                }
                confirmAdoptRow = nil
            }
            Button("Cancel", role: .cancel) { confirmAdoptRow = nil }
        } message: {
            Text("Homebrew has a cask for " + (confirmAdoptRow?.app.name ?? "this app")
                + ". Adopting it with that cask lets Homebrew manage the app, and AppUpdater updates it through Homebrew from then on.\n\n"
                + "Adopting won't install " + (confirmAdoptRow?.app.name ?? "the app")
                + ". Update first to get it now.\n\n"
                + "Make sure this is the cask for " + (confirmAdoptRow?.app.name ?? "this app")
                + ", or adopting may fail or install a second copy.")
        }
    }

    // MARK: header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Apps")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.secondaryText)
            }
            Spacer(minLength: 8)
            HStack(spacing: 12) {
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(UpdatestTheme.primaryText)
                        .frame(width: 35, height: 35)
                        .background(Circle().fill(UpdatestTheme.refreshBackground))
                }
                .buttonStyle(.plain)
                .disabled(isRefreshing)
                .help("Refresh and check all apps now")

                Button {
                    if appState.preferences.suppressUpdateAllAlert
                        && (appState.preferences.suppressOpenAppsAlert || runningUpdatableRows.isEmpty) {
                        runUpdateAll()
                    } else {
                        confirmUpdateAll = true
                    }
                } label: {
                    Text("Update All")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(UpdatestTheme.updateAllBlue))
                }
                .buttonStyle(.plain)
                .disabled(updateAllDisabled)
                .opacity(updateAllDisabled ? 0.45 : 1)
                .help(updateAllHelp)
            }
        }
        .padding(.horizontal, 7)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(UpdatestTheme.headerBackground)
    }

    private var columnTitle: String {
        category == .all ? "App" : "App: " + filterTitle(category)
    }

    private func filterTitle(_ item: AppCategory) -> String {
        switch item {
        case .all: return "All"
        case .updates: return "Updates Only"
        case .adoptable: return "Adoptable"
        case .skipped: return "Skipped Updates"
        case .ignored: return "Ignored"
        case .ignoredByYou: return "By You"
        case .ignoredSetapp: return "Setapp"
        case .ignoredTestFlight: return "TestFlight"
        case .ignoredPinned: return "Pinned"
        case .ignoredAdoption: return "Homebrew Adoption"
        case .ignoredAPI: return "Community"
        default: return item.title
        }
    }

    private func appFilterButton(_ item: AppCategory, title: String, symbol: String) -> some View {
        Button {
            category = item
        } label: {
            Label((category == item ? "✓ " : "") + title, systemImage: symbol)
        }
    }

    private func sortButton(_ key: SortKey, title: String, symbol: String) -> some View {
        Button {
            list.setSort(key)
        } label: {
            Label((list.sort == key ? "✓ " : "") + title, systemImage: symbol)
        }
    }

    private var tableHeader: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 60, height: 1)
            HStack(spacing: 4) {
                Menu {
                    Section("Filter") {
                        appFilterButton(.all, title: "All (" + String(categoryCount(.all)) + ")", symbol: "square.grid.2x2")
                        appFilterButton(.updates, title: "Updates Only (" + String(categoryCount(.updates)) + ")", symbol: "clock")
                        appFilterButton(.adoptable, title: "Adoptable (" + String(categoryCount(.adoptable)) + ")", symbol: "shippingbox")
                        appFilterButton(.skipped, title: "Skipped Updates (" + String(categoryCount(.skipped)) + ")", symbol: "arrow.right")
                    }
                    Section("Ignored") {
                        appFilterButton(.ignored, title: "All (" + String(categoryCount(.ignored)) + ")", symbol: "eye.slash")
                        appFilterButton(.ignoredByYou, title: "By You (" + String(categoryCount(.ignoredByYou)) + ")", symbol: "eye.slash")
                        appFilterButton(.ignoredSetapp, title: "Setapp (" + String(categoryCount(.ignoredSetapp)) + ")", symbol: "square.stack.3d.up")
                        appFilterButton(.ignoredTestFlight, title: "TestFlight (" + String(categoryCount(.ignoredTestFlight)) + ")", symbol: "airplane")
                        appFilterButton(.ignoredPinned, title: "Pinned (" + String(categoryCount(.ignoredPinned)) + ")", symbol: "pin")
                        appFilterButton(.ignoredAdoption, title: "Homebrew Adoption (" + String(categoryCount(.ignoredAdoption)) + ")", symbol: "shippingbox")
                        appFilterButton(.ignoredAPI, title: "Community (" + String(categoryCount(.ignoredAPI)) + ")", symbol: "person.2")
                    }
                    Section("Sort") {
                        sortButton(.updateFirst, title: "Updates First", symbol: "arrow.up.arrow.down")
                        sortButton(.name, title: "Name: A–Z", symbol: "textformat.abc")
                        sortButton(.nameDescending, title: "Name: Z–A", symbol: "textformat.abc")
                    }
                } label: {
                    Text(columnTitle)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Text("Installed")
                .frame(width: 115, alignment: .leading)
            Text("Available")
                .frame(width: 116, alignment: .leading)

            HStack(spacing: 4) {
                Menu {
                    sourceButton(.all, symbol: "square.grid.2x2")
                    sourceButton(.appStore, symbol: "bag")
                    sourceButton(.homebrew, symbol: "shippingbox")
                    sourceButton(.homebrewCatalog, symbol: "shippingbox.and.arrow.backward")
                    sourceButton(.sparkle, symbol: "sparkles")
                    sourceButton(.github, symbol: "chevron.left.forwardslash.chevron.right")
                    sourceButton(.electron, symbol: "atom")
                    sourceButton(.managedUpdater, symbol: "gearshape.2")
                    sourceButton(.community, symbol: "person.2")
                    sourceButton(.manual, symbol: "hand.point.up.left")
                    sourceButton(.noSource, symbol: "questionmark.square")
                    Divider()
                    Toggle("Exclude Apps with Other Sources", isOn: $excludeOtherSources)
                } label: {
                    Text(sourceFilterTitle)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .frame(width: 170, alignment: .leading)

            Color.clear.frame(width: 84, height: 1)
            Color.clear.frame(width: 22, height: 1)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(UpdatestTheme.secondaryText)
        .padding(.bottom, 6)
        .background(UpdatestTheme.headerBackground)
    }

    private var sourceFilterTitle: String {
        sourceFilter == .all ? "Source" : "Source: " + sourceFilter.title
    }

    private func sourceButton(_ item: SourceFilter, symbol: String) -> some View {
        Button {
            sourceFilter = item
        } label: {
            Label((sourceFilter == item ? "✓ " : "") + item.title + " (" + String(sourceCount(item)) + ")", systemImage: symbol)
        }
    }

    // MARK: rows

    private var rowsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(visibleRows.enumerated()), id: \.element.id) { index, row in
                    AppTableRow(
                        row: row,
                        selected: list.selection == row.id,
                        alternate: index % 2 == 1,
                        onSelect: { list.select(row.id) })
                        .contextMenu { RowContextMenu(row: row) }
                }
            }
            .padding(.top, 10)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
            Text(visibleRows.isEmpty ? "No Apps" : "No Updates Available")
                .font(.title3.weight(.semibold))
            Text(visibleRows.isEmpty
                 ? "Check for updates to scan your Applications folders."
                 : "Nothing matches the current category or filter.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Check for Updates", action: onRefresh)
                .padding(.top, 4)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Table row

struct AppTableRow: View {
    let row: AppRow
    let selected: Bool
    var alternate: Bool = false
    let onSelect: () -> Void
    @EnvironmentObject private var appState: AppState
    @State private var confirmRunningUpdate = false
    @State private var confirmAdopt = false

    private var primary: Color { selected ? .white : UpdatestTheme.primaryText }
    private var secondary: Color { selected ? Color.white.opacity(0.82) : UpdatestTheme.secondaryText }

    private var notesSnippet: String? {
        guard appState.preferences.showsListReleaseNotes,
              row.updateAvailable,
              let raw = row.check?.resolved?.releaseNotes?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        let lines = raw.split(separator: "\n").map { line -> String in
            var text = String(line).trimmingCharacters(in: .whitespaces)
            while text.hasPrefix("#") { text.removeFirst() }
            text = text.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("- ") || text.hasPrefix("* ") { text.removeFirst(2) }
            text = text.replacingOccurrences(of: "**", with: "")
            text = text.replacingOccurrences(of: "__", with: "")
            text = text.replacingOccurrences(of: "`", with: "")
            return text
        }.filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }
        return lines.prefix(2).joined(separator: "\n")
    }

    private var rowHeight: CGFloat {
        notesSnippet == nil ? UpdatestTheme.rowHeight : 86
    }

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 19, height: 1)
            VStack(spacing: 2) {
                AppIconView(path: row.app.path, size: 30)
                Circle()
                    .fill(row.isRunning ? (selected ? Color.white : UpdatestTheme.secondaryText) : Color.clear)
                    .frame(width: 4, height: 4)
            }
            .frame(width: 30)
            Color.clear.frame(width: 15, height: 1)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(row.app.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(primary)
                        .lineLimit(1)
                }
                let rowTags = appState.tags(for: row.app.bundleIdentifier)
                if !rowTags.isEmpty {
                    Text(rowTags.joined(separator: ", "))
                        .font(.system(size: 10))
                        .foregroundStyle(secondary)
                        .lineLimit(1)
                }
                if let notesSnippet {
                    Text(notesSnippet)
                        .font(.system(size: 10))
                        .foregroundStyle(secondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("More") { onSelect() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(selected ? Color.white : UpdatestTheme.accent)
                }
            }
            .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Text(VersionText.installed(row.app))
                .font(.system(size: 12))
                .foregroundStyle(secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 115, alignment: .leading)

            availableCell
                .frame(width: 116, alignment: .leading)

            Text(sourceSummary)
                .font(.system(size: 12))
                .foregroundStyle(secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: 170, alignment: .leading)

            actionButton
                .frame(width: 84, alignment: .trailing)
            Color.clear.frame(width: 22, height: 1)
        }
        .frame(height: rowHeight)
        .background(selected ? UpdatestTheme.selectedRow : (alternate ? UpdatestTheme.rowAlternate : UpdatestTheme.listBackground))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityLabel(row.app.name)
        .accessibilityAction { onSelect() }
        .confirmationDialog(
            row.app.name + " is currently open",
            isPresented: $confirmRunningUpdate,
            titleVisibility: .visible
        ) {
            Button("Close and Update") {
                performUpdate(row)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You should close the app before updating. Any unsaved work may be lost.")
        }
        .confirmationDialog(
            "Adopt " + row.app.name + " with Homebrew's Version?",
            isPresented: $confirmAdopt,
            titleVisibility: .visible
        ) {
            Button("Adopt with Homebrew") {
                Task { await appState.requestAdoptAny(row: row) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Homebrew has a cask for " + row.app.name
                + ". Adopting it with that cask lets Homebrew manage the app, and AppUpdater updates it through Homebrew from then on.\n\n"
                + "Adopting won't install " + row.app.name + ". Update first to get it now.\n\n"
                + "Make sure this is the cask for " + row.app.name
                + ", or adopting may fail or install a second copy.")
        }
    }

    @ViewBuilder
    private var availableCell: some View {
        if row.check?.verdict == "update", let info = row.check?.resolved {
            HStack(spacing: 4) {
                if info.source == .community {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(secondary)
                }
                Text(availableVersion(info))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        } else {
            Text("")
        }
    }

    private func availableVersion(_ info: UpdateInfo) -> String {
        if info.source == .community, let build = info.newestBuild, !build.isEmpty {
            return build
        }
        return VersionText.newest(info)
    }

    private var sourceSummary: String {
        row.sourceSummary(homebrewInstalled: appState.isInstalledViaHomebrew(row))
    }

    private func performUpdate(_ row: AppRow) {
        if appState.isHomebrewManagedUpdate(row) {
            Task { await appState.updateViaHomebrew(row: row) }
        } else {
            Task { await appState.requestInstall(bundleID: row.app.bundleIdentifier) }
        }
    }

    private var updateHelp: String {
        appState.isHomebrewManagedUpdate(row)
            ? "Update through Homebrew"
            : "Download, verify, back up, and replace"
    }

    @ViewBuilder
    private var actionButton: some View {
        if appState.canUpdate(row) {
            if appState.installInFlightBundleID == row.app.bundleIdentifier
                || appState.isQueuedOrRunning(bundleID: row.app.bundleIdentifier)
                || appState.homebrewActionInFlight != nil {
                ProgressView().controlSize(.small)
            } else {
                Button {
                    if row.isRunning && !appState.preferences.suppressSingleOpenAppAlert {
                        confirmRunningUpdate = true
                    } else {
                        performUpdate(row)
                    }
                } label: {
                    Text(appState.updateActionTitle(for: row))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selected ? UpdatestTheme.accent : Color.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(width: 84, height: 28)
                        .background(Capsule().fill(selected ? Color.white : UpdatestTheme.accent))
                }
                .buttonStyle(.plain)
                .disabled(appState.homebrewActionInFlight != nil)
                .help(updateHelp)
            }
        } else if appState.isAdoptable(row) && appState.preferences.showBrewAdoption {
            Button {
                confirmAdopt = true
            } label: {
                Text("Adopt...")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? Color.black : UpdatestTheme.primaryText)
                    .frame(width: 84, height: 28)
                    .background(Capsule().fill(selected ? Color.white : UpdatestTheme.pillBackground))
            }
            .buttonStyle(.plain)
            .help("Adopt this app with Homebrew")
        } else {
            Button {
                openRow()
            } label: {
                Text("Open...")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(selected ? Color.black : UpdatestTheme.primaryText)
                    .frame(width: 84, height: 28)
                    .background(Capsule().fill(selected ? Color.white : UpdatestTheme.pillBackground))
            }
            .buttonStyle(.plain)
            .help(row.updateAvailable ? "Open the app or its updater" : "Open the app")
        }
    }

    private func openRow() {
        if row.updateAvailable, row.app.isMacAppStore {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/App Store.app"))
            return
        }
        if let managed = appState.managedUpdater(for: row), managed.kind != .homebrew, managed.kind != .sparkle {
            appState.openManagedUpdater(for: row)
            return
        }
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: row.app.path),
            configuration: NSWorkspace.OpenConfiguration())
    }
}
