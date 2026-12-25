import SwiftUI
import AppKit
import AppUpdaterCore

private enum SearchSourceKind: String, CaseIterable, Identifiable {
    case appStore, homebrew, homebrewCatalog, sparkle, github, electron, community, noLocalSource

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appStore: return "App Store"
        case .homebrew: return "Homebrew"
        case .homebrewCatalog: return "Homebrew Catalog"
        case .sparkle: return "Sparkle"
        case .github: return "GitHub"
        case .electron: return "Electron"
        case .community: return "Community"
        case .noLocalSource: return "No Local Source"
        }
    }

    var symbol: String {
        switch self {
        case .appStore: return "bag"
        case .homebrew: return "shippingbox"
        case .homebrewCatalog: return "shippingbox.and.arrow.backward"
        case .sparkle: return "sparkles"
        case .github: return "chevron.left.forwardslash.chevron.right"
        case .electron: return "atom"
        case .community: return "person.2"
        case .noLocalSource: return "questionmark.square"
        }
    }
}

/// Updatest's Search destination: a centered search field over a 2x4 grid of
/// source cards, a result list, and a detail pane.
struct UpdatestSearchPane: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var glue: GluePanelsModel
    @Binding var selection: SidebarItem
    @Binding var showDetail: Bool
    @State private var query = ""
    @State private var selectedSource: SearchSourceKind?
    @State private var selectedResultID: String?
    @State private var isRefreshing = false
    @State private var confirmUninstall: HomebrewPackage?
    @FocusState private var searchFocused: Bool

    private var allRows: [AppRow] { appState.list.rows }
    private var searchableRows: [AppRow] { allRows }
    private var allPackages: [HomebrewPackage] { appState.homebrewSnapshot?.all ?? [] }
    private var allSystemEntries: [SystemUpdateEntry] { appState.systemSnapshot?.entries ?? [] }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var results: [AppRow] {
        if !trimmedQuery.isEmpty {
            return searchableRows.filter { row in
                row.app.name.localizedCaseInsensitiveContains(trimmedQuery)
                    || row.app.bundleIdentifier.localizedCaseInsensitiveContains(trimmedQuery)
            }
        }
        if let selectedSource {
            return searchableRows.filter { matches($0, selectedSource) }
        }
        return []
    }

    private var packageResults: [HomebrewPackage] {
        guard !trimmedQuery.isEmpty else { return [] }
        return allPackages.filter { $0.name.localizedCaseInsensitiveContains(trimmedQuery) }
    }

    private var systemResults: [SystemUpdateEntry] {
        guard !trimmedQuery.isEmpty else { return [] }
        return allSystemEntries.filter {
            $0.title.localizedCaseInsensitiveContains(trimmedQuery)
                || $0.label.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    private func appResultID(_ row: AppRow) -> String { "app:" + row.id }
    private func packageResultID(_ package: HomebrewPackage) -> String { "pkg:" + package.id }
    private func systemResultID(_ entry: SystemUpdateEntry) -> String { "sys:" + entry.id }

    private var selectedRow: AppRow? {
        guard let selectedResultID else { return nil }
        return results.first { appResultID($0) == selectedResultID }
    }

    private var selectedPackage: HomebrewPackage? {
        guard let selectedResultID else { return nil }
        return packageResults.first { packageResultID($0) == selectedResultID }
    }

    private var selectedSystem: SystemUpdateEntry? {
        guard let selectedResultID else { return nil }
        return systemResults.first { systemResultID($0) == selectedResultID }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                topBar
                if query.isEmpty && selectedSource == nil {
                    sourceGrid
                } else {
                    resultsList
                }
                UpdatestFooter(
                    isRefreshing: isRefreshing,
                    lastWindowCheckAt: nil,
                    secondaryText: "On next refresh",
                    onRefresh: refresh,
                    showDetail: $showDetail)
            }
            .background(UpdatestTheme.listBackground)
            if showDetail {
                Rectangle().fill(UpdatestTheme.divider).frame(width: 1)
                detailPane
            }
        }
        .onAppear {
            restoreNavigation()
            searchFocused = true
        }
        .onChange(of: query) { _, new in
            appState.updateNavigation { $0.searchQuery = new }
        }
        .onChange(of: selectedSource) { _, new in
            appState.updateNavigation { $0.searchSource = new?.rawValue }
        }
        .onChange(of: selectedResultID) { _, new in
            appState.updateNavigation { $0.selectedSearchResultID = new }
        }
        .task {
            if appState.homebrewSnapshot == nil { await appState.loadHomebrewPackages() }
            if appState.systemSnapshot == nil { await appState.loadSystemUpdates() }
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
    }

    private func restoreNavigation() {
        let nav = appState.navigationState
        query = nav.searchQuery
        if query.isEmpty, let raw = nav.searchSource {
            selectedSource = SearchSourceKind(rawValue: raw)
        }
        selectedResultID = nav.selectedSearchResultID
    }

    // MARK: - Top bar

    private var topBar: some View {
        ZStack {
            searchField
            if selectedSource != nil && query.isEmpty {
                HStack {
                    Button {
                        selectedSource = nil
                        selectedResultID = nil
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(UpdatestTheme.primaryText)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Color(red: 59 / 255, green: 59 / 255, blue: 59 / 255)))
                    }
                    .buttonStyle(.plain)
                    .help("Back to sources")
                    .padding(.leading, 20)
                    Spacer()
                }
            }
        }
        .frame(height: 44)
        .padding(.top, 8)
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(UpdatestTheme.secondaryText)
            if let selectedSource, query.isEmpty {
                Text("Showing results for \"" + selectedSource.title + "\"")
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            } else {
                ZStack(alignment: .leading) {
                    if query.isEmpty {
                        Text("Apps, packages or system software")
                            .font(.system(size: 13))
                            .foregroundStyle(UpdatestTheme.secondaryText)
                    }
                    TextField("", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundStyle(UpdatestTheme.primaryText)
                        .focused($searchFocused)
                        .onChange(of: query) { _, newValue in
                            if !newValue.isEmpty {
                                selectedSource = nil
                                selectedResultID = nil
                            }
                        }
                }
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(UpdatestTheme.secondaryText)
                    }
                    .buttonStyle(.plain)
                    .help("Clear search")
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(width: 332, height: 30)
        .background(Capsule().fill(Color(red: 59 / 255, green: 59 / 255, blue: 59 / 255)))
    }

    // MARK: - Source grid

    private var sourceGrid: some View {
        ScrollView {
            LazyVGrid(
                columns: [
                    GridItem(.fixed(279), spacing: 13),
                    GridItem(.fixed(279), spacing: 13),
                ],
                spacing: 13
            ) {
                ForEach(SearchSourceKind.allCases) { kind in
                    Button {
                        selectedSource = kind
                        selectedResultID = nil
                    } label: {
                        sourceCard(kind)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(kind.title + ", " + String(count(for: kind)) + " apps")
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity)
        }
    }

    private func sourceCard(_ kind: SearchSourceKind) -> some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 51 / 255, green: 51 / 255, blue: 51 / 255))
            Text(String(count(for: kind)))
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Color(red: 184 / 255, green: 184 / 255, blue: 184 / 255))
                .padding(.top, 6)
                .padding(.trailing, 14)
            HStack(spacing: 6) {
                Image(systemName: kind.symbol)
                    .font(.system(size: 14, weight: .medium))
                Text(kind.title)
                    .font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(UpdatestTheme.primaryText)
            .padding(.leading, 14)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(width: 279, height: 106)
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Results list

    private var hasAnyResults: Bool {
        !results.isEmpty || !packageResults.isEmpty || !systemResults.isEmpty
    }

    private var resultsList: some View {
        VStack(spacing: 0) {
            if !hasAnyResults {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 36))
                        .foregroundStyle(UpdatestTheme.tertiaryText)
                    Text("No results match your search.")
                        .font(.system(size: 14))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        if !results.isEmpty {
                            resultSection(
                                title: "Apps (" + String(results.count) + ")",
                                firstColumn: "App",
                                trailingActionWidth: 84
                            ) {
                                ForEach(Array(results.enumerated()), id: \.element.id) { index, row in
                                    AppTableRow(
                                        row: row,
                                        selected: selectedResultID == appResultID(row),
                                        alternate: index % 2 == 1,
                                        onSelect: { selectedResultID = appResultID(row) })
                                        .contextMenu { RowContextMenu(row: row) }
                                }
                            }
                        }
                        if !packageResults.isEmpty {
                            resultSection(
                                title: "Packages (" + String(packageResults.count) + ")",
                                firstColumn: "Package",
                                trailingActionWidth: 0
                            ) {
                                ForEach(Array(packageResults.enumerated()), id: \.element.id) { index, package in
                                    PackageTableRow(
                                        package: package,
                                        selected: selectedResultID == packageResultID(package),
                                        alternate: index % 2 == 1,
                                        onSelect: { selectedResultID = packageResultID(package) },
                                        onUninstall: { confirmUninstall = package })
                                }
                            }
                        }
                        if !systemResults.isEmpty {
                            resultSection(
                                title: "System (" + String(systemResults.count) + ")",
                                firstColumn: "System",
                                trailingActionWidth: 0
                            ) {
                                ForEach(Array(systemResults.enumerated()), id: \.element.id) { index, entry in
                                    SystemTableRow(
                                        entry: entry,
                                        selected: selectedResultID == systemResultID(entry),
                                        alternate: index % 2 == 1,
                                        onSelect: { selectedResultID = systemResultID(entry) })
                                }
                            }
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        }
    }

    private func resultSection<Content: View>(
        title: String,
        firstColumn: String,
        trailingActionWidth: CGFloat,
        @ViewBuilder rows: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 10)
            tableHeader(firstColumn, trailingActionWidth: trailingActionWidth)
            Divider().overlay(UpdatestTheme.divider)
            VStack(spacing: 0) {
                rows()
            }
            .padding(.top, 10)
        }
    }

    private func tableHeader(_ firstColumn: String, trailingActionWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 64, height: 1)
            Text(firstColumn)
                .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
            Text("Installed")
                .frame(width: 115, alignment: .leading)
            Text("Available")
                .frame(width: 116, alignment: .leading)
            Text("Source")
                .frame(width: 170, alignment: .leading)
            if trailingActionWidth > 0 {
                Color.clear.frame(width: trailingActionWidth, height: 1)
            }
            Color.clear.frame(width: 22, height: 1)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(UpdatestTheme.secondaryText)
        .padding(.bottom, 6)
    }

    // MARK: - Detail

    @ViewBuilder
    private var detailPane: some View {
        if let selectedRow {
            AppDetailPane(row: selectedRow)
                .environmentObject(appState)
                .environmentObject(glue)
                .frame(width: UpdatestTheme.detailWidth)
                .background(UpdatestTheme.detailBackground)
        } else if let selectedPackage {
            PackageDetailPane(package: selectedPackage)
                .environmentObject(appState)
                .frame(width: UpdatestTheme.detailWidth)
                .frame(maxHeight: .infinity)
                .background(UpdatestTheme.detailBackground)
        } else if let selectedSystem {
            SystemDetailPane(entry: selectedSystem)
                .environmentObject(appState)
                .frame(width: UpdatestTheme.detailWidth)
                .frame(maxHeight: .infinity)
                .background(UpdatestTheme.detailBackground)
        } else {
            VStack(spacing: 8) {
                Text("No Result Selected")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.secondaryText)
            }
            .frame(width: UpdatestTheme.detailWidth)
            .frame(maxHeight: .infinity)
            .background(UpdatestTheme.detailBackground)
        }
    }

    // MARK: - Matching

    private func count(for kind: SearchSourceKind) -> Int {
        searchableRows.filter { matches($0, kind) }.count
    }

    private func isInstalledViaHomebrew(_ row: AppRow) -> Bool {
        appState.isInstalledViaHomebrew(row)
    }

    private func matches(_ row: AppRow, _ kind: SearchSourceKind) -> Bool {
        switch kind {
        case .appStore:
            return row.app.isMacAppStore
        case .homebrew:
            return isInstalledViaHomebrew(row)
        case .homebrewCatalog:
            return !isInstalledViaHomebrew(row) && (row.check?.resolved?.source == .cask || row.isAdoptable)
        case .sparkle:
            return row.app.sparkleFeedURL != nil
                || row.app.sparklePublicEDKey != nil
                || row.answeringSources.contains(.sparkle)
        case .github:
            return row.answeringSources.contains(.github)
        case .electron:
            return !row.app.isMacAppStore && row.isElectron
        case .community:
            return row.answeringSources.contains(.community)
        case .noLocalSource:
            return row.answeringSources.isEmpty
        }
    }

    private func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        Task {
            await appState.list.refresh()
            isRefreshing = false
        }
    }
}
