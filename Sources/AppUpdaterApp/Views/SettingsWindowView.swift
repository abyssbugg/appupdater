import SwiftUI
import AppKit
import AppUpdaterCore

enum SettingsTab: String, CaseIterable, Identifiable {
    case general, discovery, installation, ignored, community, advanced, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .discovery: return "Discovery"
        case .installation: return "Installation"
        case .ignored: return "Ignored"
        case .community: return "Community"
        case .advanced: return "Advanced"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .discovery: return "binoculars"
        case .installation: return "arrow.down.circle"
        case .ignored: return "eye.slash"
        case .community: return "person.2"
        case .advanced: return "wrench.and.screwdriver"
        case .about: return "info.circle"
        }
    }
}

enum SettingsStyle {
    static let background = Color(red: 43 / 255, green: 43 / 255, blue: 43 / 255)
    static let divider = Color(red: 58 / 255, green: 58 / 255, blue: 58 / 255)
    static let fieldBackground = Color(red: 63 / 255, green: 63 / 255, blue: 64 / 255)
    static let selectedPlate = Color(red: 58 / 255, green: 58 / 255, blue: 58 / 255)
    static let tableAlternate = Color(red: 47 / 255, green: 47 / 255, blue: 47 / 255)
}

struct SettingsWindowView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var glue: GluePanelsModel
    let selfUpdate: SelfUpdateCoordinator
    @State private var tab: SettingsTab = .general

    var body: some View {
        VStack(spacing: 0) {
            tabBar
            Rectangle().fill(SettingsStyle.divider).frame(height: 1)
            ScrollView {
                Group {
                    switch tab {
                    case .general:
                        SettingsGeneralTab()
                    case .discovery:
                        SettingsDiscoveryTab()
                    case .installation:
                        SettingsInstallationTab()
                    case .ignored:
                        SettingsIgnoredTab()
                    case .community:
                        SettingsCommunityTab()
                    case .advanced:
                        SettingsAdvancedTab()
                    case .about:
                        SettingsAboutTab(selfUpdate: selfUpdate)
                    }
                }
                .padding(.horizontal, 34)
                .padding(.top, 18)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 640, height: 620)
        .background(SettingsStyle.background)
        .preferredColorScheme(.dark)
        .navigationTitle(tab.title)
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { item in
                Button {
                    tab = item
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 20, weight: .regular))
                        Text(item.title)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(tab == item ? UpdatestTheme.accent : UpdatestTheme.secondaryText)
                    .frame(width: 84, height: 56)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(tab == item ? SettingsStyle.selectedPlate : Color.clear))
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }
}

// MARK: - Shared controls

struct SettingsTabRow<Content: View>: View {
    let label: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(UpdatestTheme.primaryText)
                .frame(width: 150, alignment: .trailing)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct SettingsCaption: View {
    let text: String
    var color: Color = UpdatestTheme.secondaryText

    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsCheckboxRow: View {
    let label: String
    @Binding var isOn: Bool
    var caption: String?
    var warning: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Toggle(label, isOn: $isOn)
                .toggleStyle(.checkbox)
                .font(.system(size: 13))
                .foregroundStyle(UpdatestTheme.primaryText)
            if let caption {
                SettingsCaption(text: caption)
            }
            if let warning {
                SettingsCaption(text: warning, color: .orange)
            }
        }
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(SettingsStyle.divider)
            .frame(height: 1)
            .padding(.vertical, 4)
    }
}

struct SettingsSectionTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(UpdatestTheme.primaryText)
    }
}

struct SettingsGrayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(UpdatestTheme.primaryText)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(configuration.isPressed ? UpdatestTheme.actionsPill : SettingsStyle.fieldBackground))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

extension View {
    func settingsField() -> some View {
        self
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(UpdatestTheme.primaryText)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(SettingsStyle.fieldBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(SettingsStyle.divider, lineWidth: 1))
    }
}

// MARK: - General

private struct SettingsGeneralTab: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsTabRow(label: "Launch:") {
                Toggle("Open at login", isOn: Binding(
                    get: { appState.preferences.launchAtLogin },
                    set: { enabled in Task { await appState.setLaunchAtLogin(enabled) } }))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
            }
            SettingsTabRow(label: "Display mode:") {
                Picker("Display mode", selection: Binding(
                    get: { appState.displaySettings.mode },
                    set: { appState.setDisplayMode($0) })) {
                    ForEach(DisplayMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 180, alignment: .leading)
                if let failure = appState.displayError {
                    SettingsCaption(text: failure, color: .red)
                }
            }
            SettingsTabRow(label: "Appearance:") {
                Picker("Appearance", selection: appState.prefBinding(\.appearance)) {
                    ForEach(AppAppearance.allCases, id: \.self) { choice in
                        Text(choice.title).tag(choice)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 120, alignment: .leading)
                .onChange(of: appState.preferences.appearance) { _, _ in
                    appState.applyAppearance()
                }
            }
            SettingsDivider()
            SettingsTabRow(label: "Check for updates:") {
                HStack(spacing: 8) {
                    Picker("Check for updates", selection: appState.prefBinding(\.autoRefreshCadence)) {
                        ForEach(AppRefreshCadence.allCases, id: \.self) { cadence in
                            Text(cadenceTitle(cadence)).tag(cadence)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(width: 140, alignment: .leading)
                    .onChange(of: appState.preferences.autoRefreshCadence) { _, _ in
                        Task { await appState.applyAutoRefreshSchedule() }
                    }
                    if appState.preferences.autoRefreshCadence != .manual {
                        Text("at")
                            .font(.system(size: 13))
                            .foregroundStyle(UpdatestTheme.secondaryText)
                        DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            .datePickerStyle(.field)
                            .frame(width: 90)
                            .onChange(of: appState.preferences.autoRefreshTimeMinutes) { _, _ in
                                Task { await appState.applyAutoRefreshSchedule() }
                            }
                    }
                }
                SettingsCaption(text: appState.preferences.autoRefreshCadence == .manual
                    ? "AppUpdater checks for updates when it opens, and when you refresh."
                    : "AppUpdater checks for updates automatically at this time.")
            }
            SettingsTabRow(label: "Dock badge:") {
                Toggle("Show number of updates in the Dock", isOn: appState.prefBinding(\.showDockBadge))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
            }
            SettingsTabRow(label: "Update count:") {
                Toggle("Include community updates", isOn: appState.prefBinding(\.includesAPIUpdatesInBadgeCount))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                SettingsCaption(text: "When off, community updates are left out of the Dock badge and menu bar count, but still listed in the app.")
            }
            SettingsDivider()
            SettingsTabRow(label: "Release notes:") {
                Toggle("Show release notes in the list", isOn: appState.prefBinding(\.showsListReleaseNotes))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                SettingsCaption(text: "When off, an update's release notes are still shown in its details.")
            }
            SettingsTabRow(label: "Notes:") {
                Toggle("Show notes for all apps", isOn: appState.prefBinding(\.showNotes))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
            }
            SettingsTabRow(label: "Security:") {
                Toggle("Show security information", isOn: appState.prefBinding(\.showSecurityInfo))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
            }
            SettingsDivider()
            SettingsTabRow(label: "Tools:") {
                HStack(spacing: 8) {
                    Button("Show Welcome Tour") {
                        appState.showWelcomeTourNow()
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                    Button("Reset to Defaults") {
                        appState.resetPreferences()
                        Task { await appState.applyAutoRefreshSchedule() }
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                }
            }
        }
    }

    private func cadenceTitle(_ cadence: AppRefreshCadence) -> String {
        switch cadence {
        case .manual: return "Manually"
        case .daily: return "Every Day"
        case .weekly: return "Every Week"
        case .monthly: return "Every Month"
        }
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: {
                var components = DateComponents()
                components.hour = appState.preferences.autoRefreshTimeMinutes / 60
                components.minute = appState.preferences.autoRefreshTimeMinutes % 60
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                appState.preferences.autoRefreshTimeMinutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
                appState.persistPreferences()
            })
    }
}

// MARK: - Discovery

private struct SettingsDiscoveryTab: View {
    @EnvironmentObject private var appState: AppState
    @State private var locations: [DiscoveryLocation] = []
    @State private var selectedLocationID: String?
    @State private var githubToken = ""

    private struct DiscoveryLocation: Identifiable {
        let id: String
        let path: String
        let count: Int
        let removable: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsSectionTitle(title: "Locations")
            locationsTable
            HStack(spacing: 8) {
                SettingsCaption(text: "The /Applications folder cannot be removed.")
                Spacer()
                Button("Remove") {
                    removeSelectedLocation()
                }
                .buttonStyle(SettingsGrayButtonStyle())
                .disabled(!canRemoveSelectedLocation)
                .opacity(canRemoveSelectedLocation ? 1 : 0.45)
                Button("Add...") {
                    addLocation()
                }
                .buttonStyle(SettingsGrayButtonStyle())
            }
            SettingsDivider()
            SettingsTabRow(label: "Sources:") {
                SettingsCheckboxRow(
                    label: "Electron apps",
                    isOn: appState.prefBinding(\.enableElectronUpdates),
                    caption: "Checks apps built with Electron for updates.")
                SettingsCheckboxRow(
                    label: "GitHub releases",
                    isOn: appState.prefBinding(\.enableGitHubUpdates),
                    caption: "Checks apps' GitHub releases for updates.",
                    warning: "Updates found this way are a best guess, and GitHub may limit how often they're checked.")
            }
            SettingsTabRow(label: "GitHub token:") {
                HStack(spacing: 8) {
                    SecureField("GitHub token", text: $githubToken)
                        .settingsField()
                        .frame(width: 300)
                    Button("Add") {
                        let token = githubToken
                        githubToken = ""
                        Task { await appState.saveGitHubToken(token) }
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                    .disabled(githubToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .opacity(githubToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
                    if appState.hasGitHubToken {
                        Button("Remove") {
                            Task { await appState.deleteGitHubToken() }
                        }
                        .buttonStyle(SettingsGrayButtonStyle())
                    }
                }
                Text("Optional. AppUpdater reads releases from GitHub's API and falls back to the public release pages when the API is rate limited. "
                    + "A token lets it ask the API 5,000 times an hour instead of 60. "
                    + "[Create a fine-grained token](https://github.com/settings/tokens?type=beta) with read-only access to public repositories; "
                    + "it needs no other permissions, and it's kept in your keychain.")
                    .font(.system(size: 11))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if appState.hasGitHubToken {
                    SettingsCaption(text: "A GitHub token is stored in Keychain.")
                }
                if let status = appState.githubTokenStatus {
                    SettingsCaption(text: status)
                }
            }
            SettingsDivider()
            SettingsTabRow(label: "Include:") {
                SettingsCheckboxRow(
                    label: "Beta and other release channels",
                    isOn: appState.prefBinding(\.showBetaUpdates),
                    caption: "Shows updates from an app's beta or other release channels, even if you aren't subscribed to them.")
                SettingsCheckboxRow(
                    label: "Homebrew pre-releases",
                    isOn: appState.prefBinding(\.showHomebrewPreReleaseUpdates),
                    caption: "Shows Homebrew's beta and release candidate versions, even if the installed version isn't one.")
                SettingsCheckboxRow(
                    label: "Homebrew updates that can't be compared",
                    isOn: appState.prefBinding(\.showUnverifiedUpdates),
                    caption: "Shows Homebrew updates even when AppUpdater can't tell whether they're newer than the installed version.")
                SettingsCheckboxRow(
                    label: "Updates for other versions of macOS",
                    isOn: appState.prefBinding(\.showIncompatibleOSUpdates),
                    caption: "Shows the latest Homebrew, Sparkle, and App Store updates even if they need a newer or older version of macOS than yours, "
                        + "or a Mac with Apple silicon. An App Store or Sparkle update your Mac can't run opens where it's offered instead of installing.")
            }
            SettingsDivider()
            SettingsTabRow(label: "Notices:") {
                SettingsCheckboxRow(
                    label: "Apps without an update source",
                    isOn: appState.prefBinding(\.showsNoUpdateSourceNotice),
                    caption: "Says in an app's details when it doesn't expose a source AppUpdater can check.")
            }
            SettingsDivider()
            SettingsTabRow(label: "Homebrew:") {
                HStack(spacing: 8) {
                    TextField("/opt/homebrew/bin/brew", text: appState.prefBinding(\.customBrewPath))
                        .settingsField()
                        .frame(width: 300)
                    Button("Choose...") {
                        chooseTool { path in
                            appState.preferences.customBrewPath = path
                            appState.persistPreferences()
                        }
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                }
            }
            SettingsTabRow(label: "App Store (mas):") {
                HStack(spacing: 8) {
                    TextField("/opt/homebrew/bin/mas", text: appState.prefBinding(\.customMasPath))
                        .settingsField()
                        .frame(width: 300)
                    Button("Choose...") {
                        chooseTool { path in
                            appState.preferences.customMasPath = path
                            appState.persistPreferences()
                        }
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                }
                SettingsCaption(text: "AppUpdater finds these on its own. Choose one only to use a different copy.")
            }
        }
        .task { loadLocations() }
    }

    private var locationsTable: some View {
        VStack(spacing: 0) {
            ForEach(Array(locations.enumerated()), id: \.element.id) { index, location in
                Button {
                    selectedLocationID = location.id
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(UpdatestTheme.accent)
                        Text(location.path)
                            .font(.system(size: 13))
                            .foregroundStyle(UpdatestTheme.primaryText)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(String(location.count))
                            .font(.system(size: 13))
                            .foregroundStyle(UpdatestTheme.secondaryText)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(rowBackground(index: index, selected: selectedLocationID == location.id))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            ForEach(0..<max(0, 5 - locations.count), id: \.self) { offset in
                Rectangle()
                    .fill((locations.count + offset) % 2 == 1 ? SettingsStyle.tableAlternate : SettingsStyle.background)
                    .frame(height: 28)
            }
        }
        .frame(height: 140)
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(SettingsStyle.divider, lineWidth: 1))
    }

    private func rowBackground(index: Int, selected: Bool) -> Color {
        if selected { return UpdatestTheme.selectedRow }
        return index % 2 == 1 ? SettingsStyle.tableAlternate : SettingsStyle.background
    }

    private var canRemoveSelectedLocation: Bool {
        guard let selectedLocationID else { return false }
        return locations.first { $0.id == selectedLocationID }?.removable ?? false
    }

    private func loadLocations() {
        let rows = appState.list.rows
        var result: [DiscoveryLocation] = []
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let defaults = ["/Applications", home + "/Applications"]
        for path in defaults {
            let count = rows.filter { $0.app.path == path || $0.app.path.hasPrefix(path + "/") }.count
            result.append(DiscoveryLocation(id: path, path: path, count: count, removable: false))
        }
        if let resolved = try? appState.scanLocationStore.resolvedRoots() {
            for item in resolved {
                let path = item.location.canonicalPath
                if result.contains(where: { $0.path == path }) { continue }
                let count = rows.filter { $0.app.path == path || $0.app.path.hasPrefix(path + "/") }.count
                result.append(DiscoveryLocation(id: item.location.id, path: path, count: count, removable: true))
            }
        }
        locations = result
    }

    private func addLocation() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Add Scan Location"
        panel.message = "Add additional locations to discover apps stored outside /Applications."
        guard panel.runModal() == .OK, let chosen = panel.url else { return }
        do {
            try appState.scanLocationStore.add(chosen)
            loadLocations()
            Task { await appState.scanLocationsDidChange() }
        } catch {
            appState.lastActionMessage = error.localizedDescription
        }
    }

    private func removeSelectedLocation() {
        guard let selectedLocationID,
              let location = locations.first(where: { $0.id == selectedLocationID && $0.removable }) else { return }
        do {
            try appState.scanLocationStore.remove(id: location.id)
            self.selectedLocationID = nil
            loadLocations()
            Task { await appState.scanLocationsDidChange() }
        } catch {
            appState.lastActionMessage = error.localizedDescription
        }
    }

    private func chooseTool(_ onChoose: @escaping (String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let chosen = panel.url else { return }
        onChoose(chosen.path)
    }
}

// MARK: - Installation

private struct SettingsInstallationTab: View {
    @EnvironmentObject private var appState: AppState
    @State private var touchIDEnabled = false
    @State private var showAppManagementPrompt = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsTabRow(label: "Permission:") {
                Toggle("App Management", isOn: Binding(
                    get: { appState.preferences.hasAppManagementPermission },
                    set: { newValue in
                        if newValue {
                            showAppManagementPrompt = true
                        } else {
                            appState.preferences.hasAppManagementPermission = false
                            appState.persistPreferences()
                        }
                    }))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                SettingsCaption(text: "Lets AppUpdater update and replace apps. If you see \"AppUpdater.app was prevented from modifying apps\" notifications, the permission may have been turned off in System Settings.")
                Button("System Settings...") {
                    appState.openAppManagementSettings()
                }
                .buttonStyle(SettingsGrayButtonStyle())
                .padding(.top, 2)
            }
            SettingsDivider()
            SettingsTabRow(label: "Touch ID:") {
                Toggle("Use Touch ID for administrator password", isOn: $touchIDEnabled)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .onChange(of: touchIDEnabled) { _, newValue in
                        appState.copySudoTouchIDCommand(enable: newValue)
                    }
                SettingsCaption(text: "Homebrew updates that need your administrator password can use Touch ID instead. "
                    + "This applies to sudo across your Mac, so commands in Terminal will ask for Touch ID too. "
                    + "Changing this asks for your password. AppUpdater copies the exact command for you to run in Terminal.")
                SettingsCaption(text: "Current status: " + appState.sudoTouchIDStatus.title)
                if let message = appState.sudoTouchIDMessage {
                    SettingsCaption(text: message)
                }
            }
            SettingsDivider()
            SettingsTabRow(label: "Homebrew:") {
                Toggle("Suggest adopting apps with Homebrew", isOn: appState.prefBinding(\.showBrewAdoption))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                Toggle("Include App Store apps", isOn: Binding(
                    get: { !appState.preferences.disableMASAdoption },
                    set: { appState.preferences.disableMASAdoption = !$0; appState.persistPreferences() }))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
            }
            SettingsDivider()
            SettingsTabRow(label: "Terminal app:") {
                Picker("Terminal app", selection: appState.prefBinding(\.defaultTerminalBundleID)) {
                    Text("Terminal.app").tag("com.apple.Terminal")
                    Text("iTerm2").tag("com.googlecode.iterm2")
                    Text("Ghostty").tag("com.mitchellh.ghostty")
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 180, alignment: .leading)
            }
            SettingsTabRow(label: "App Store:") {
                Toggle("Show App Store options for Terminal", isOn: appState.prefBinding(\.showAppStoreOptionsForTerminal))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                SettingsCaption(text: "Adds options to update App Store apps in Terminal, one app at a time. "
                    + "Update All leaves them out. With terminal alerts suppressed, AppUpdater opens "
                    + "Terminal and runs the command directly; otherwise you choose Run in Terminal or Copy Command.")
                SettingsCaption(text: "mas asks for your password, and updates run in Terminal.", color: .orange)
            }
        }
        .task {
            touchIDEnabled = appState.sudoTouchIDStatus == .enabled
            await appState.refreshSudoTouchIDStatus()
            touchIDEnabled = appState.sudoTouchIDStatus == .enabled
        }
        .confirmationDialog(
            "Enable App Management?",
            isPresented: $showAppManagementPrompt,
            titleVisibility: .visible
        ) {
            Button("Open System Settings") {
                appState.openAppManagementSettings()
                appState.preferences.hasAppManagementPermission = true
                appState.persistPreferences()
            }
            Button("I've Already Enabled It") {
                appState.preferences.hasAppManagementPermission = true
                appState.persistPreferences()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Before turning this on, make sure AppUpdater is enabled for App Management in System Settings → Privacy & Security → App Management. Enabling this without granting the macOS permission will cause issues.")
        }
    }
}

// MARK: - Ignored

private struct SettingsIgnoredTab: View {
    @EnvironmentObject private var appState: AppState
    @State private var segment = 0
    @State private var selectedIgnoredID: String?
    @State private var selectedSkippedID: String?
    @State private var selectedAdoptionID: String?
    @State private var selectedSharedID: String?

    private var segmentKinds: [IgnoreKind] {
        switch segment {
        case 0:
            return [.appTemporary, .appPermanent, .versionSkip, .versionSkipTemporary,
                    .adoption, .adoptionTemporary, .api, .apiTemporary,
                    .setapp, .setappTemporary, .testFlight, .testFlightTemporary,
                    .pinned, .pinnedTemporary]
        case 1:
            return [.formula, .formulaTemporary, .package, .packageTemporary]
        default:
            return [.system, .systemTemporary]
        }
    }

    private var ignoredEntries: [IgnoreEntry] {
        appState.ignoreEntries.filter { segmentKinds.contains($0.kind) }
    }

    private var skippedEntries: [IgnoreEntry] {
        guard segment == 0 else { return [] }
        return appState.ignoreEntries.filter { $0.kind == .versionSkip || $0.kind == .versionSkipTemporary }
    }

    private var adoptionEntries: [IgnoreEntry] {
        guard segment == 0 else { return [] }
        return appState.ignoreEntries.filter { $0.kind == .adoption || $0.kind == .adoptionTemporary }
    }

    private var sharedEntries: [IgnoreEntry] {
        guard segment == 0 else { return [] }
        return appState.ignoreEntries.filter { $0.kind == .api || $0.kind == .apiTemporary }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Category", selection: $segment) {
                Text("Apps").tag(0)
                Text("Packages").tag(1)
                Text("System").tag(2)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .tint(UpdatestTheme.accent)
            .frame(width: 260)
            .frame(maxWidth: .infinity)
            .onChange(of: segment) { _, _ in
                selectedIgnoredID = nil
                selectedSkippedID = nil
            }
            SettingsSectionTitle(title: "Ignored")
            table(
                entries: ignoredEntries,
                emptyText: emptyIgnoredText,
                selectedID: $selectedIgnoredID,
                showVersion: false)
            HStack {
                Spacer()
                Button("Remove All") {
                    Task {
                        for kind in segmentKinds { await appState.clearIgnored(kind: kind) }
                    }
                }
                .buttonStyle(SettingsGrayButtonStyle())
                .disabled(ignoredEntries.isEmpty)
                .opacity(ignoredEntries.isEmpty ? 0.45 : 1)
                Button("Remove") {
                    guard let id = selectedIgnoredID else { return }
                    Task { await appState.removeIgnore(id: id) }
                    selectedIgnoredID = nil
                }
                .buttonStyle(SettingsGrayButtonStyle())
                .disabled(selectedIgnoredID == nil)
                .opacity(selectedIgnoredID == nil ? 0.45 : 1)
            }
            SettingsSectionTitle(title: "Skipped Updates")
            table(
                entries: skippedEntries,
                emptyText: "No skipped app updates.",
                selectedID: $selectedSkippedID,
                showVersion: true)
            HStack {
                Spacer()
                Button("Remove All") {
                    Task {
                        await appState.clearIgnored(kind: .versionSkip)
                        await appState.clearIgnored(kind: .versionSkipTemporary)
                    }
                }
                .buttonStyle(SettingsGrayButtonStyle())
                .disabled(skippedEntries.isEmpty)
                .opacity(skippedEntries.isEmpty ? 0.45 : 1)
                Button("Remove") {
                    guard let id = selectedSkippedID else { return }
                    Task { await appState.removeIgnore(id: id) }
                    selectedSkippedID = nil
                }
                .buttonStyle(SettingsGrayButtonStyle())
                .disabled(selectedSkippedID == nil)
                .opacity(selectedSkippedID == nil ? 0.45 : 1)
            }
            if segment == 0 {
                SettingsSectionTitle(title: "Not Suggested for Homebrew Adoption")
                table(
                    entries: adoptionEntries,
                    emptyText: "No apps are excluded from adoption suggestions.",
                    selectedID: $selectedAdoptionID,
                    showVersion: false)
                HStack {
                    Spacer()
                    Button("Remove All") {
                        Task {
                            await appState.clearIgnored(kind: .adoption)
                            await appState.clearIgnored(kind: .adoptionTemporary)
                        }
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                    .disabled(adoptionEntries.isEmpty)
                    .opacity(adoptionEntries.isEmpty ? 0.45 : 1)
                    Button("Remove") {
                        guard let id = selectedAdoptionID else { return }
                        Task { await appState.removeIgnore(id: id) }
                        selectedAdoptionID = nil
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                    .disabled(selectedAdoptionID == nil)
                    .opacity(selectedAdoptionID == nil ? 0.45 : 1)
                }
                SettingsSectionTitle(title: "Not Shared with Community Feed")
                table(
                    entries: sharedEntries,
                    emptyText: "No apps are excluded from sharing.",
                    selectedID: $selectedSharedID,
                    showVersion: false)
                HStack {
                    Spacer()
                    Button("Remove All") {
                        Task {
                            await appState.clearIgnored(kind: .api)
                            await appState.clearIgnored(kind: .apiTemporary)
                        }
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                    .disabled(sharedEntries.isEmpty)
                    .opacity(sharedEntries.isEmpty ? 0.45 : 1)
                    Button("Remove") {
                        guard let id = selectedSharedID else { return }
                        Task { await appState.removeIgnore(id: id) }
                        selectedSharedID = nil
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                    .disabled(selectedSharedID == nil)
                    .opacity(selectedSharedID == nil ? 0.45 : 1)
                }
            }
            if let error = appState.ignoreError {
                SettingsCaption(text: error, color: .orange)
            }
        }
    }

    private var emptyIgnoredText: String {
        switch segment {
        case 0: return "No ignored apps."
        case 1: return "No ignored packages."
        default: return "No ignored system items."
        }
    }

    private func table(
        entries: [IgnoreEntry],
        emptyText: String,
        selectedID: Binding<String?>,
        showVersion: Bool
    ) -> some View {
        VStack(spacing: 0) {
            if showVersion {
                HStack {
                    Spacer()
                    Text("Version").font(.system(size: 11, weight: .medium)).foregroundStyle(UpdatestTheme.secondaryText)
                }
                .padding(.horizontal, 10)
                .frame(height: 22)
            }
            if entries.isEmpty {
                Text(emptyText)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 120)
                    .background(SettingsStyle.background)
            } else {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    Button {
                        selectedID.wrappedValue = entry.id
                    } label: {
                        HStack(spacing: 8) {
                            Text(entry.target)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(UpdatestTheme.primaryText)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 8)
                            if showVersion {
                                Text(entry.version ?? "")
                                    .font(.system(size: 12))
                                    .foregroundStyle(UpdatestTheme.secondaryText)
                            } else {
                                Text(entry.kind.title)
                                    .font(.system(size: 11))
                                    .foregroundStyle(UpdatestTheme.secondaryText)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(selectedID.wrappedValue == entry.id
                            ? UpdatestTheme.selectedRow
                            : (index % 2 == 1 ? SettingsStyle.tableAlternate : SettingsStyle.background))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(minHeight: 120)
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(SettingsStyle.divider, lineWidth: 1))
    }
}
