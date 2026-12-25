import SwiftUI
import AppKit
import AppUpdaterCore

/// Main window — Updatest layout: narrow left icon rail, table-style app list
/// with Installed / Available / Source columns, Updatest-style detail pane,
/// and the bottom status bar.
struct MainWindowView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var glue: GluePanelsModel

    @State private var sheet: SettingsSheet?
    @State private var errorDismissed = false
    @State private var visibleActionMessage: String?
    @State private var isRefreshing = false
    @State private var sidebarSelection: SidebarItem = .apps
    @State private var selectedCategory: AppCategory = .all
    @State private var showDetail = true
    @State private var didApplyLaunchDefaults = false
    @State private var lastWindowCheckAt: Date?

    private var list: ListViewModel { appState.list }

    private var windowTitle: String {
        switch sidebarSelection {
        case .apps: return "Apps"
        case .packages: return "Packages"
        case .system: return "System"
        case .search: return ""
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            UpdatestSidebar(selection: $sidebarSelection)
            Rectangle()
                .fill(UpdatestTheme.divider)
                .frame(width: 1)
            content
        }
        .background(UpdatestTheme.listBackground)
        .overlay(alignment: .top) { actionMessageBanner }
        .ignoresSafeArea(.container, edges: .top)
        .sheet(item: $sheet) { which in sheetContent(which) }
        .confirmationDialog(
            appState.pendingTerminalAction?.title ?? "Update via Terminal?",
            isPresented: Binding(
                get: { appState.pendingTerminalAction != nil },
                set: { if !$0 { appState.pendingTerminalAction = nil } }),
            titleVisibility: .visible
        ) {
            if let action = appState.pendingTerminalAction {
                Button("Run in Terminal") {
                    appState.runInTerminal(action.command, bundleID: action.bundleID)
                    appState.pendingTerminalAction = nil
                }
                Button("Copy Command") {
                    appState.stageCommand(action.command, bundleID: action.bundleID)
                    appState.pendingTerminalAction = nil
                }
            }
            Button("Cancel", role: .cancel) { appState.pendingTerminalAction = nil }
        } message: {
            if let action = appState.pendingTerminalAction {
                Text(action.message)
            }
        }
        .onChange(of: appState.requestedSettingsSheet) { _, requested in
            guard let requested else { return }
            sheet = requested
            appState.requestedSettingsSheet = nil
        }
        .onChange(of: appState.requestedSidebar) { _, _ in
            applyRequestedSidebar()
        }
        .onChange(of: sidebarSelection) { _, new in
            appState.updateNavigation { $0.selectedTab = new.rawValue }
        }
        .onChange(of: selectedCategory) { _, new in
            appState.updateNavigation { $0.appsCategory = new.rawValue }
        }
        .onChange(of: showDetail) { _, new in
            appState.updateNavigation { $0.showDetail = new }
        }
        .onChange(of: list.sort) { _, new in
            appState.updateNavigation { $0.appsSort = Self.persistedSortName(new) }
        }
        .onChange(of: list.filter) { _, new in
            appState.updateNavigation { $0.appsFilter = Self.persistedFilterName(new) }
        }
        .onChange(of: list.query) { _, new in
            appState.updateNavigation { $0.appsQuery = new }
        }
        .onChange(of: list.selection) { _, new in
            appState.updateNavigation { $0.selectedAppID = new }
        }
        .onChange(of: list.lastError) { _, _ in errorDismissed = false }
        .onChange(of: appState.actionError) { _, _ in errorDismissed = false }
        .onChange(of: appState.lastActionMessage) { _, message in
            guard let message, !message.isEmpty else { return }
            visibleActionMessage = message
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if visibleActionMessage == message { visibleActionMessage = nil }
            }
        }
        .onAppear(perform: applyLaunchDefaults)
        .preferredColorScheme(.dark)
        .navigationTitle(windowTitle)
        .frame(minWidth: 1100, minHeight: 600)
    }

    @ViewBuilder
    private var content: some View {
        switch sidebarSelection {
        case .apps:
            HStack(spacing: 0) {
                AppListPane(
                    category: $selectedCategory,
                    isRefreshing: isRefreshing,
                    lastWindowCheckAt: lastWindowCheckAt,
                    onRefresh: refreshNow,
                    showDetail: $showDetail)
                    .background(UpdatestTheme.listBackground)
                    .overlay(alignment: .top) { errorBanner }
                if showDetail {
                    Rectangle()
                        .fill(UpdatestTheme.divider)
                        .frame(width: 1)
                    AppDetailPane(row: selectedRow)
                        .environmentObject(appState)
                        .environmentObject(glue)
                        .frame(width: UpdatestTheme.detailWidth)
                        .background(UpdatestTheme.detailBackground)
                }
            }
        case .packages:
            PackagesView(showDetail: $showDetail)
                .environmentObject(glue)
        case .system:
            SystemUpdatesView(showDetail: $showDetail)
        case .search:
            UpdatestSearchPane(selection: $sidebarSelection, showDetail: $showDetail)
        }
    }

    private var selectedRow: AppRow? {
        list.selection.flatMap { list.row(for: $0) }
    }

    private func applyLaunchDefaults() {
        if !didApplyLaunchDefaults {
            didApplyLaunchDefaults = true
            let nav = appState.navigationState
            sidebarSelection = SidebarItem(rawValue: nav.selectedTab) ?? .apps
            selectedCategory = AppCategory(rawValue: nav.appsCategory) ?? .all
            showDetail = nav.showDetail
            list.setSort(Self.sortKey(named: nav.appsSort) ?? .updateFirst)
            list.setFilter(Self.listFilter(named: nav.appsFilter) ?? .all)
            list.setQuery(nav.appsQuery)
            list.select(nav.selectedAppID)
        }
        if list.rows.isEmpty { refreshNow() }
        if appState.homebrewSnapshot == nil {
            Task { await appState.loadHomebrewPackages() }
        }
        applyRequestedSidebar()
    }

    private static func persistedSortName(_ key: SortKey) -> String {
        switch key {
        case .name: return "name"
        case .nameDescending: return "nameDescending"
        case .updateFirst: return "updateFirst"
        case .recentlyChecked: return "recentlyChecked"
        }
    }

    private static func sortKey(named name: String) -> SortKey? {
        switch name {
        case "name": return .name
        case "nameDescending": return .nameDescending
        case "updateFirst": return .updateFirst
        case "recentlyChecked": return .recentlyChecked
        default: return nil
        }
    }

    private static func persistedFilterName(_ filter: ListFilter) -> String {
        switch filter {
        case .all: return "all"
        case .pendingOnly: return "pendingOnly"
        case .ignoredOnly: return "ignoredOnly"
        }
    }

    private static func listFilter(named name: String) -> ListFilter? {
        switch name {
        case "all": return .all
        case "pendingOnly": return .pendingOnly
        case "ignoredOnly": return .ignoredOnly
        default: return nil
        }
    }

    private func applyRequestedSidebar() {
        guard let requested = appState.requestedSidebar else { return }
        sidebarSelection = requested
        appState.requestedSidebar = nil
    }

    @ViewBuilder
    private var actionMessageBanner: some View {
        if let message = visibleActionMessage {
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill").foregroundStyle(UpdatestTheme.accent)
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Button("Dismiss") { visibleActionMessage = nil }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(UpdatestTheme.accent)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 8).fill(UpdatestTheme.cardBackground))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(UpdatestTheme.divider, lineWidth: 1))
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let message = list.lastError ?? appState.actionError, !errorDismissed {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(message).font(.callout).multilineTextAlignment(.leading)
                Spacer()
                Button("Dismiss") { errorDismissed = true }.font(.caption)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(.orange.opacity(0.15)))
            .padding(.horizontal, 16)
            .padding(.top, 74)
        }
    }

    private func refreshNow() {
        guard !isRefreshing else { return }
        isRefreshing = true
        errorDismissed = false
        Task {
            await list.refresh()
            lastWindowCheckAt = Date()
            isRefreshing = false
        }
    }

    @ViewBuilder
    private func sheetContent(_ which: SettingsSheet) -> some View {
        switch which {
        case .schedule:
            ScheduleSettingsView(onClose: { sheet = nil })
        case .locations:
            LocationSettingsHost().frame(minWidth: 460, minHeight: 340)
        case .manual:
            ManualSourceHost().frame(minWidth: 470, minHeight: 380)
        case .brew:
            BrewPinsSheet(onClose: { sheet = nil })
        case .proxy:
            ProxySettingsSheet(onClose: { sheet = nil })
        case .rulePacks:
            RulePacksSheet(onClose: { sheet = nil })
        case .helperStatus:
            HelperStatusSheet(onClose: { sheet = nil })
        case .autoApply:
            AutoApplySettingsSheet(onClose: { sheet = nil })
        case .backups:
            BackupsSheet(onClose: { sheet = nil })
        case .general:
            SettingsGeneralView(onClose: { sheet = nil })
        case .discovery:
            SettingsDiscoveryView(onClose: { sheet = nil })
        case .installation:
            SettingsInstallationView(onClose: { sheet = nil })
        case .ignored:
            SettingsIgnoredView(onClose: { sheet = nil })
        case .network:
            SettingsNetworkView(onClose: { sheet = nil })
        case .advanced:
            SettingsAdvancedView(onClose: { sheet = nil })
        case .about:
            SettingsAboutView(onClose: { sheet = nil })
        case .console:
            ConsoleView(onClose: { sheet = nil })
        case .settings:
            SettingsOverviewSheet(
                onSelect: { sheet = $0 },
                onClose: { sheet = nil })
        }
    }
}

enum SettingsSheet: String, CaseIterable, Identifiable {
    case settings, general, discovery, installation, ignored, network, advanced, about, console, schedule, locations, manual, brew, proxy, rulePacks, helperStatus, autoApply, backups

    var id: String { rawValue }

    var title: String {
        switch self {
        case .settings: return "Settings…"
        case .general: return "General…"
        case .discovery: return "Discovery…"
        case .installation: return "Installation…"
        case .ignored: return "Ignored…"
        case .network: return "Network…"
        case .advanced: return "Advanced…"
        case .about: return "About…"
        case .console: return "Console…"
        case .schedule: return "Schedule & Notifications…"
        case .locations: return "Scan Locations…"
        case .manual: return "Manual Sources…"
        case .brew: return "Homebrew Pins & Doctor…"
        case .proxy: return "Proxy…"
        case .rulePacks: return "Rule Packs…"
        case .helperStatus: return "Privileged Helper Status…"
        case .autoApply: return "Auto-Apply…"
        case .backups: return "Backups & Rollback…"
        }
    }
}

/// Host wrapper for ManualSourceSheet: after a pin change, refresh the
/// INVENTORY scan-only — a pin change never triggers checks by itself.
private struct ManualSourceHost: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        var view = ManualSourceSheet(
            store: appState.manualSourceStore,
            apps: appState.list.rows.map { $0.app })
        view.onChange = { Task { await appState.refreshInventoryOnly() } }
        return view
    }
}

/// Host wrapper so LocationSettingsView's settable onChange seam reaches
/// AppState's scan-only refresh.
private struct LocationSettingsHost: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        var view = LocationSettingsView(store: appState.scanLocationStore)
        view.onChange = { Task { await appState.scanLocationsDidChange() } }
        return view
    }
}
