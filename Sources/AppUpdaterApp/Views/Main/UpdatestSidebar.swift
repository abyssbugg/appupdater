import SwiftUI
import AppKit
import AppUpdaterCore

/// Updatest's four sidebar destinations.
enum SidebarItem: String, CaseIterable, Identifiable {
    case apps
    case packages
    case system
    case search

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apps: return "Apps"
        case .packages: return "Packages"
        case .system: return "System"
        case .search: return "Search"
        }
    }

    var symbol: String {
        switch self {
        case .apps: return "square.stack.3d.up.fill"
        case .packages: return "shippingbox"
        case .system: return "hammer"
        case .search: return "magnifyingglass"
        }
    }
}

/// Updatest's narrow left icon rail: Apps (with pending badge), Packages,
/// System, Search.
struct UpdatestSidebar: View {
    @Binding var selection: SidebarItem
    @EnvironmentObject private var appState: AppState

    private var pending: Int {
        appState.list.rows.filter { !$0.app.isSystemApp && $0.updateAvailable }.count
    }

    private var packagePending: Int {
        appState.outdatedPackages.count
    }

    private var systemPending: Int {
        appState.pendingSystemEntries.count
    }

    private func badgeCount(for item: SidebarItem) -> Int {
        switch item {
        case .apps: return pending
        case .packages: return packagePending
        case .system: return systemPending
        case .search: return 0
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            ForEach(SidebarItem.allCases) { item in
                sidebarButton(item)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 44)
        .frame(width: UpdatestTheme.sidebarWidth)
        .frame(maxHeight: .infinity)
        .background(UpdatestTheme.sidebarBackground)
    }

    private func sidebarButton(_ item: SidebarItem) -> some View {
        let active = selection == item
        return Button {
            selection = item
        } label: {
            VStack(spacing: 5) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 24, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? UpdatestTheme.accent : UpdatestTheme.secondaryText)
                        .frame(width: 38, height: 30)
                    if badgeCount(for: item) > 0 {
                        Text(String(badgeCount(for: item)))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Circle().fill(UpdatestTheme.accent))
                            .offset(x: 10, y: -7)
                    }
                }
                Text(item.title)
                    .font(.system(size: 12, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? UpdatestTheme.primaryText : UpdatestTheme.secondaryText)
            }
            .frame(width: 84, height: 66)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? UpdatestTheme.sidebarSelected : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Updatest's bottom status bar: last/next check and community indicator on
/// the left, tool icons on the right (wrench, console, detail-pane toggle).
struct UpdatestFooter: View {
    @EnvironmentObject private var appState: AppState
    let isRefreshing: Bool
    let lastWindowCheckAt: Date?
    var secondaryText: String?
    let onRefresh: () -> Void
    @Binding var showDetail: Bool

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(UpdatestTheme.divider)
                .frame(height: 1)
            HStack(spacing: 8) {
                Button(action: onRefresh) {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        let text = footerText(now: context.date)
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                                .symbolEffect(.rotate, isActive: isRefreshing)
                                .foregroundStyle(UpdatestTheme.accent)
                            (Text(text.primary).foregroundStyle(UpdatestTheme.accent)
                                + Text(text.tail ?? "").foregroundStyle(UpdatestTheme.secondaryText))
                        }
                        .font(.system(size: 11))
                        .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRefreshing)
                .help("Refresh and check all apps now")

                Button {
                    appState.requestSettingsSheet(.network)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "person.2")
                        Text(secondaryText ?? communityText)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                }
                .buttonStyle(.plain)
                .help("Updatest Network is proprietary; AppUpdater uses an optional serverless community feed. Click to configure it in Settings → Network.")

                Spacer(minLength: 0)

                Menu {
                    Button("Export Brewfile") { Task { await appState.exportBrewfile() } }
                    Button("Run Brew Cleanup") { Task { await appState.runHomebrewCleanup() } }
                    Button("Run Brew Doctor") { Task { await appState.runHomebrewDoctor() } }
                } label: {
                    Image(systemName: "wrench.and.screwdriver")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .foregroundStyle(UpdatestTheme.secondaryText)
                .help("Homebrew tools")

                Button {
                    appState.showConsole.toggle()
                } label: {
                    Image(systemName: "terminal")
                }
                .buttonStyle(.plain)
                .foregroundStyle(appState.showConsole ? UpdatestTheme.accent : UpdatestTheme.secondaryText)
                .help(appState.showConsole ? "Hide the non-interactive console" : "Show the non-interactive console")

                Button {
                    showDetail.toggle()
                } label: {
                    Image(systemName: "sidebar.right")
                }
                .buttonStyle(.plain)
                .foregroundStyle(showDetail ? UpdatestTheme.accent : UpdatestTheme.secondaryText)
                .help(showDetail ? "Hide details" : "Show details")
            }
            .font(.system(size: 13))
            .padding(.horizontal, 15)
            .frame(height: 31)
        }
        .background(UpdatestTheme.footerBackground)
    }

    private var communityText: String {
        let url = appState.preferences.communityFeedURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return url.isEmpty ? "Community feed off" : "Community feed on"
    }

    private func footerText(now: Date) -> (primary: String, tail: String?) {
        if isRefreshing { return ("Checking…", nil) }
        let lastRowCheck = appState.list.rows.compactMap(\.app.checkedAt).max()
        let lastFire = appState.schedule.state.lastFireAt
        guard let last = [lastRowCheck, lastFire, lastWindowCheckAt].compactMap({ $0 }).max() else {
            return ("Not checked yet", nil)
        }
        let policy = appState.schedule.policy
        let primary = RelativeText.string(for: last, relativeTo: now)
        guard policy.intervalMinutes > 0 else { return (primary, ", automatic checks off") }
        let next = (lastFire ?? last).addingTimeInterval(TimeInterval(policy.intervalMinutes * 60))
        if next > now { return (primary, ", next " + RelativeText.string(for: next, relativeTo: now)) }
        let probe = ScheduleEngine(fire: { _ in 0 })
        if policy.pauseChecksOnBattery && probe.isOnBattery() { return (primary, ", automatic checks paused on battery") }
        if policy.deferWhenOffline && !probe.isOnline() { return (primary, ", waiting for network") }
        return (primary, ", next check due")
    }
}
