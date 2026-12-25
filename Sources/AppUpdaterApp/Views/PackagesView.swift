import SwiftUI
import AppKit
import AppUpdaterCore

private enum PackageFilter: String, CaseIterable, Identifiable {
    case all, updatesOnly, skippedUpdates, outOfSync, homebrewWarning, deprecated, ignoredByYou, pinned
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "All"
        case .updatesOnly: return "Updates Only"
        case .skippedUpdates: return "Skipped Updates"
        case .outOfSync: return "Out of Sync"
        case .homebrewWarning: return "Homebrew Warning"
        case .deprecated: return "Deprecated"
        case .ignoredByYou: return "Ignored: By You"
        case .pinned: return "Pinned"
        }
    }
}

private enum PackageKindFilter: String, CaseIterable, Identifiable {
    case all, formula, cask
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "All"
        case .formula: return "Formula"
        case .cask: return "Cask"
        }
    }
}

private enum PackageSourceFilter: String, CaseIterable, Identifiable {
    case all, homebrew, dependency
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "All"
        case .homebrew: return "Homebrew"
        case .dependency: return "Dependency"
        }
    }
}

private enum PackageSort: String, CaseIterable, Identifiable {
    case updatesFirst, nameAZ, nameZA
    var id: String { rawValue }
    var title: String {
        switch self {
        case .updatesFirst: return "Updates First"
        case .nameAZ: return "Name: A–Z"
        case .nameZA: return "Name: Z–A"
        }
    }
}

/// Packages tab — Updatest table layout: Package / Installed / Available /
/// Source columns, blue Update All, and a package detail pane.
struct PackagesView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var glue: GluePanelsModel
    @Binding var showDetail: Bool

    @State private var query = ""
    @State private var filter: PackageFilter = .all
    @State private var kindFilter: PackageKindFilter = .all
    @State private var sourceFilter: PackageSourceFilter = .all
    @State private var sort: PackageSort = .updatesFirst
    @State private var selectedID: String?
    @State private var confirmUninstall: HomebrewPackage?
    @State private var confirmUpdateAll = false

    private var snapshot: HomebrewPackagesSnapshot? { appState.homebrewSnapshot }

    private var filtered: [HomebrewPackage] {
        guard let snapshot else { return [] }
        var packages: [HomebrewPackage]
        switch kindFilter {
        case .all: packages = snapshot.all
        case .formula: packages = snapshot.formulae
        case .cask: packages = snapshot.casks
        }
        switch sourceFilter {
        case .all: break
        case .homebrew: packages = packages.filter { !$0.isDependency }
        case .dependency: packages = packages.filter(\.isDependency)
        }
        switch filter {
        case .all: break
        case .updatesOnly: packages = packages.filter(\.isOutdated)
        case .skippedUpdates: packages = packages.filter(\.isSkipped)
        case .outOfSync: packages = packages.filter(\.isOutOfSync)
        case .homebrewWarning:
            packages = packages.filter { $0.isDeprecated || $0.isDisabled || $0.isMissingApp || $0.isOutOfSync }
        case .deprecated: packages = packages.filter(\.isDeprecated)
        case .ignoredByYou: packages = packages.filter(\.isIgnored)
        case .pinned: packages = packages.filter(\.isPinned)
        }
        if !query.isEmpty {
            packages = packages.filter {
                $0.name.localizedCaseInsensitiveContains(query)
                    || ($0.description?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }
        switch sort {
        case .updatesFirst:
            return packages.sorted {
                if $0.isOutdated != $1.isOutdated { return $0.isOutdated }
                return $0.name.lowercased() < $1.name.lowercased()
            }
        case .nameAZ:
            return packages.sorted { $0.name.lowercased() < $1.name.lowercased() }
        case .nameZA:
            return packages.sorted { $0.name.lowercased() > $1.name.lowercased() }
        }
    }

    private var allCount: Int { snapshot?.all.count ?? 0 }
    private var homebrewCount: Int { snapshot?.all.filter { !$0.isDependency }.count ?? 0 }
    private var dependencyCount: Int { snapshot?.all.filter(\.isDependency).count ?? 0 }
    private var updatesOnlyCount: Int { snapshot?.all.filter(\.isOutdated).count ?? 0 }
    private var skippedCount: Int { snapshot?.all.filter(\.isSkipped).count ?? 0 }
    private var outOfSyncCount: Int { snapshot?.all.filter(\.isOutOfSync).count ?? 0 }
    private var deprecatedCount: Int { snapshot?.all.filter(\.isDeprecated).count ?? 0 }
    private var ignoredCount: Int { snapshot?.all.filter(\.isIgnored).count ?? 0 }
    private var pinnedCount: Int { snapshot?.all.filter(\.isPinned).count ?? 0 }
    private var formulaCount: Int { snapshot?.formulae.count ?? 0 }
    private var caskCount: Int { snapshot?.casks.count ?? 0 }

    private var outdated: [HomebrewPackage] {
        snapshot?.outdated ?? []
    }

    private var updatablePackages: [HomebrewPackage] {
        outdated.filter { !$0.hasManualInstaller }
    }

    private var updateAllDisabled: Bool {
        if appState.isChecking { return true }
        if appState.homebrewActionInFlight != nil { return true }
        return updatablePackages.isEmpty
    }

    private var updateAllHelp: String {
        if appState.isChecking { return "Available once update checks finish" }
        if let inFlight = appState.homebrewActionInFlight {
            if inFlight.contains("uninstall") { return "Available once the uninstall finishes" }
            return "Available once package updates finish"
        }
        if outdated.isEmpty { return "No package updates available" }
        if updatablePackages.isEmpty {
            return "These updates need their app reinstalled or an installer run, so update them one at a time"
        }
        return "Update every package that can update in place"
    }

    private func runUpdateAll() {
        let packages = updatablePackages
        let sudoPackages = packages.filter(\.requiresSudo)
        let normalPackages = packages.filter { !$0.requiresSudo }
        if !sudoPackages.isEmpty {
            appState.stageHomebrewBatchUpdate(sudoPackages)
        }
        for package in normalPackages {
            appState.enqueueHomebrewPackageUpdate(package)
        }
    }

    private var selectedPackage: HomebrewPackage? {
        guard let selectedID else { return nil }
        return snapshot?.all.first { $0.id == selectedID }
    }

    private func restoreNavigation() {
        let nav = appState.navigationState
        query = nav.packagesQuery
        filter = PackageFilter(rawValue: nav.packagesFilter) ?? .all
        kindFilter = PackageKindFilter(rawValue: nav.packagesKind) ?? .all
        sourceFilter = PackageSourceFilter(rawValue: nav.packagesSource) ?? .all
        sort = PackageSort(rawValue: nav.packagesSort) ?? .updatesFirst
        selectedID = nav.selectedPackageName
    }

    private func applyRequestedPackage() {
        guard let requested = appState.requestedPackageID else { return }
        selectedID = requested
        appState.requestedPackageID = nil
    }

    private var subtitle: String {
        guard let snapshot else { return "Homebrew formulae and casks" }
        return String(snapshot.formulae.count) + " formulae · "
            + String(snapshot.casks.count) + " casks · "
            + String(snapshot.outdated.count) + " outdated"
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                tableHeader
                Divider()
                if filtered.isEmpty {
                    emptyState
                } else {
                    rowsList
                }
                if let command = appState.lastInstallCommand, appState.lastInstallPackageID == nil {
                    stagedBatchCard(command)
                }
                UpdatestFooter(
                    isRefreshing: appState.homebrewLoading,
                    lastWindowCheckAt: nil,
                    secondaryText: "On next refresh",
                    onRefresh: { Task { await appState.loadHomebrewPackages() } },
                    showDetail: $showDetail)
            }
            .background(UpdatestTheme.listBackground)
            if showDetail {
                Rectangle().fill(UpdatestTheme.divider).frame(width: 1)
                PackageDetailPane(package: selectedPackage)
                    .frame(width: UpdatestTheme.detailWidth)
                    .background(UpdatestTheme.detailBackground)
            }
        }
        .onAppear { restoreNavigation() }
        .task {
            if appState.homebrewSnapshot == nil { await appState.loadHomebrewPackages() }
            await glue.refreshBrewPins()
            applyRequestedPackage()
        }
        .onChange(of: appState.requestedPackageID) { _, _ in
            applyRequestedPackage()
        }
        .onChange(of: query) { _, new in
            appState.updateNavigation { $0.packagesQuery = new }
        }
        .onChange(of: filter) { _, new in
            appState.updateNavigation { $0.packagesFilter = new.rawValue }
        }
        .onChange(of: kindFilter) { _, new in
            appState.updateNavigation { $0.packagesKind = new.rawValue }
        }
        .onChange(of: sourceFilter) { _, new in
            appState.updateNavigation { $0.packagesSource = new.rawValue }
        }
        .onChange(of: sort) { _, new in
            appState.updateNavigation { $0.packagesSort = new.rawValue }
        }
        .onChange(of: selectedID) { _, new in
            appState.updateNavigation { $0.selectedPackageName = new }
        }
        .confirmationDialog(
            "Uninstall " + (confirmUninstall?.name ?? "") + "?",
            isPresented: Binding(
                get: { confirmUninstall != nil },
                set: { if !$0 { confirmUninstall = nil } }),
            titleVisibility: .visible
        ) {
            Button("Uninstall", role: .destructive) {
                if let package = confirmUninstall {
                    Task { await appState.runHomebrewAction(.uninstall, package: package) }
                }
                confirmUninstall = nil
            }
            Button("Cancel", role: .cancel) { confirmUninstall = nil }
        } message: {
            Text("Runs brew uninstall for this package. AppUpdater shows the verbatim brew output.")
        }
        .confirmationDialog(
            "Update " + String(updatablePackages.count) + " packages?",
            isPresented: $confirmUpdateAll,
            titleVisibility: .visible
        ) {
            Button("Update All") {
                runUpdateAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Runs brew upgrade for each outdated package, one at a time. Output is shown verbatim.")
        }
    }

    private func stagedBatchCard(_ command: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("These updates need your administrator password. You'll only be asked for it once.")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(UpdatestTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(command)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(UpdatestTheme.primaryText)
                .textSelection(.enabled)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(UpdatestTheme.cardBackground))
            HStack(spacing: 8) {
                Label("Copied to the clipboard — nothing has run.", systemImage: "lock.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                Spacer(minLength: 8)
                Button("Open in Terminal...") { appState.runInTerminal(command) }
                    .buttonStyle(SettingsGrayButtonStyle())
                Button("Copy Command") { appState.copyToPasteboard(command) }
                    .buttonStyle(SettingsGrayButtonStyle())
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(UpdatestTheme.footerBackground)
    }

    // MARK: header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("Packages")
                .font(.system(size: 14.5, weight: .bold))
                .foregroundStyle(UpdatestTheme.primaryText)
                .offset(y: 1)
            Spacer(minLength: 8)
            HStack(spacing: 8) {
                Button {
                    Task { await appState.loadHomebrewPackages() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(UpdatestTheme.primaryText)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(UpdatestTheme.refreshBackground))
                }
                .buttonStyle(.plain)
                .disabled(appState.homebrewLoading)
                .help("Refresh installed Homebrew packages")

                Button {
                    if appState.preferences.suppressUpdateAllAlert {
                        runUpdateAll()
                    } else {
                        confirmUpdateAll = true
                    }
                } label: {
                    Text("Update All")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11.5)
                        .padding(.vertical, 10.5)
                        .background(Capsule().fill(UpdatestTheme.updateAllBlue))
                }
                .buttonStyle(.plain)
                .disabled(updateAllDisabled)
                .opacity(updateAllDisabled ? 0.45 : 1)
                .help(updateAllHelp)
            }
            .offset(y: -8)
        }
        .padding(.leading, 13)
        .padding(.trailing, 6)
        .padding(.top, 16)
        .padding(.bottom, 0)
        .background(UpdatestTheme.headerBackground)
    }

    private func filterButton(_ item: PackageFilter, title: String) -> some View {
        Button {
            filter = item
        } label: {
            if filter == item {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }

    private var tableHeader: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 60, height: 1)
            HStack(spacing: 4) {
                Menu {
                    Section("Filter") {
                        filterButton(.all, title: "All (" + String(allCount) + ")")
                        filterButton(.updatesOnly, title: "Updates Only (" + String(updatesOnlyCount) + ")")
                        filterButton(.skippedUpdates, title: "Skipped Updates (" + String(skippedCount) + ")")
                        filterButton(.outOfSync, title: "Out of Sync (" + String(outOfSyncCount) + ")")
                        filterButton(.homebrewWarning, title: "Homebrew Warning")
                        filterButton(.deprecated, title: "Deprecated (" + String(deprecatedCount) + ")")
                        Menu("Ignored") {
                            filterButton(.ignoredByYou, title: "By You (" + String(ignoredCount) + ")")
                        }
                        filterButton(.pinned, title: "Pinned (" + String(pinnedCount) + ")")
                    }
                    Section("Type") {
                        Picker("Type", selection: $kindFilter) {
                            Text("All (" + String(allCount) + ")").tag(PackageKindFilter.all)
                            Text("Formula (" + String(formulaCount) + ")").tag(PackageKindFilter.formula)
                            Text("Cask (" + String(caskCount) + ")").tag(PackageKindFilter.cask)
                        }
                        .pickerStyle(.inline)
                    }
                    Section("Sort") {
                        Picker("Sort", selection: $sort) {
                            ForEach(PackageSort.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.inline)
                    }
                } label: {
                    Text("Package")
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
                    Picker("Source", selection: $sourceFilter) {
                        Text("All (" + String(allCount) + ")").tag(PackageSourceFilter.all)
                        Text("Homebrew (" + String(homebrewCount) + ")").tag(PackageSourceFilter.homebrew)
                        Text("Dependency (" + String(dependencyCount) + ")").tag(PackageSourceFilter.dependency)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Text("Source")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .frame(width: 170, alignment: .leading)
            Color.clear.frame(width: 22, height: 1)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(UpdatestTheme.secondaryText)
        .padding(.bottom, 6)
        .background(UpdatestTheme.headerBackground)
    }

    // MARK: rows

    private var rowsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(filtered.enumerated()), id: \.element.id) { index, package in
                    PackageTableRow(
                        package: package,
                        selected: selectedID == package.id,
                        alternate: index % 2 == 1,
                        onSelect: { selectedID = package.id },
                        onUninstall: { confirmUninstall = package })
                }
            }
            .padding(.top, 10)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "shippingbox")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
            Text(snapshot == nil ? "No Packages Loaded" : "No Packages Match")
                .font(.title3.weight(.semibold))
            Text(snapshot == nil
                 ? "Press Refresh to read installed Homebrew formulae and casks."
                 : "Nothing matches the current filter.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Package row

struct PackageTableRow: View {
    let package: HomebrewPackage
    let selected: Bool
    var alternate: Bool = false
    let onSelect: () -> Void
    let onUninstall: () -> Void
    @EnvironmentObject private var appState: AppState

    private var primary: Color { selected ? .white : UpdatestTheme.primaryText }
    private var secondary: Color { selected ? Color.white.opacity(0.82) : UpdatestTheme.secondaryText }

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 19, height: 1)
            VStack(spacing: 2) {
                iconView
                    .frame(width: 30, height: 30)
                Circle()
                    .fill(isRunning ? (selected ? Color.white : UpdatestTheme.secondaryText) : Color.clear)
                    .frame(width: 4, height: 4)
            }
            .frame(width: 30)
            Color.clear.frame(width: 15, height: 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(package.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(primary)
                    .lineLimit(1)
                if package.isPinned || package.isDeprecated || package.isDisabled {
                    HStack(spacing: 4) {
                        if package.isPinned { Text("pinned") }
                        if package.isDeprecated { Text("deprecated") }
                        if package.isDisabled { Text("disabled") }
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(secondary)
                }
            }
            .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Text(installedListText)
                .font(.system(size: 12))
                .foregroundStyle(secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 115, alignment: .leading)

            Text(availableListText)
                .font(.system(size: 12, weight: package.isOutdated ? .medium : .regular))
                .foregroundStyle(package.isOutdated ? primary : secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 116, alignment: .leading)

            Text(package.isDependency ? "Dependency" : "Homebrew")
                .font(.system(size: 12))
                .foregroundStyle(secondary)
                .lineLimit(1)
                .frame(width: 170, alignment: .leading)
            Color.clear.frame(width: 22, height: 1)
        }
        .frame(height: UpdatestTheme.rowHeight)
        .background(selected ? UpdatestTheme.selectedRow : (alternate ? UpdatestTheme.rowAlternate : UpdatestTheme.listBackground))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .contextMenu {
            Button("Refresh") { Task { await appState.loadHomebrewPackages() } }
            Divider()
            Button("Ignore") {
                Task { await appState.addIgnore(kind: .package, target: package.name) }
            }
            Menu("Ignore Temporarily") {
                Button("1 Hour") {
                    Task { await appState.addIgnore(kind: .packageTemporary, target: package.name, durationSeconds: 3600) }
                }
                Button("24 Hours") {
                    Task { await appState.addIgnore(kind: .packageTemporary, target: package.name, durationSeconds: 86400) }
                }
                Button("7 Days") {
                    Task { await appState.addIgnore(kind: .packageTemporary, target: package.name, durationSeconds: 604800) }
                }
            }
            Divider()
            Button("Show in Finder") { revealInFinder() }
            Divider()
            Button("Uninstall " + package.name + "…", role: .destructive) { onUninstall() }
        }
        .disabled(appState.homebrewActionInFlight != nil)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityLabel(package.name)
        .accessibilityAction { onSelect() }
    }

    @ViewBuilder
    private var iconView: some View {
        if package.kind == .cask, let appPath = resolvedAppPath {
            AppIconView(path: appPath, size: 30)
        } else {
            Image(systemName: package.kind == .cask ? "shippingbox.fill" : "shippingbox")
                .font(.system(size: 18))
                .foregroundStyle(secondary)
                .frame(width: 30, height: 30)
        }
    }

    private var resolvedAppPath: String? {
        let fm = FileManager.default
        for raw in package.appPaths {
            if raw.hasPrefix("/"), fm.fileExists(atPath: raw) { return raw }
            let candidates = [
                "/Applications/" + raw,
                NSHomeDirectory() + "/Applications/" + raw,
            ]
            for candidate in candidates where fm.fileExists(atPath: candidate) {
                return candidate
            }
        }
        guard package.kind == .cask else { return nil }
        let base = package.name.lowercased().split(separator: "@").first.map(String.init) ?? package.name.lowercased()
        let normalized = base.filter { $0.isLetter || $0.isNumber }
        guard !normalized.isEmpty else { return nil }
        return appState.list.rows.first { row in
            let name = row.app.name.lowercased().filter { $0.isLetter || $0.isNumber }
            return name == normalized && fm.fileExists(atPath: row.app.path)
        }?.app.path
    }

    private var isRunning: Bool {
        guard let appPath = resolvedAppPath else { return false }
        let target = URL(fileURLWithPath: appPath).standardizedFileURL.path
        return NSWorkspace.shared.runningApplications.contains { app in
            app.bundleURL?.standardizedFileURL.path == target
        }
    }

    private func revealInFinder() {
        if let path = resolvedAppPath ?? package.cellarPath {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
    }

    private var installedListText: String {
        let versions = package.installedVersions.map { raw -> String in
            let base = raw.split(separator: ",", maxSplits: 1).first.map(String.init) ?? raw
            return base
        }
        return versions.isEmpty ? "—" : versions.joined(separator: ", ")
    }

    private var availableListText: String {
        guard package.isOutdated, let latest = package.latestVersion else { return "" }
        return latest.split(separator: ",", maxSplits: 1).first.map(String.init) ?? latest
    }
}

// MARK: - Package detail

struct PackageDetailPane: View {
    let package: HomebrewPackage?
    @EnvironmentObject private var appState: AppState

    var body: some View {
        if let package {
            PackageDetailContent(package: package)
                .id(package.id)
        } else {
            VStack(spacing: 8) {
                Text("No Package Selected")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
