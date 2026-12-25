import SwiftUI
import AppKit
import AppUpdaterCore

// MARK: - Community

struct SettingsCommunityTab: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsTabRow(label: "Feed:") {
                TextField("https://example.com/community.json", text: appState.prefBinding(\.communityFeedURL))
                    .settingsField()
                    .frame(width: 360)
                SettingsCaption(text: "Optional serverless community version feed. Updatest Network is proprietary; "
                    + "AppUpdater uses any public HTTPS JSON feed you trust, or leaves it empty. "
                    + "No proprietary data is copied and no owner server is required.")
            }
            SettingsTabRow(label: "Sharing:") {
                Toggle("Share anonymous app versions", isOn: appState.prefBinding(\.communityShareEnabled))
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                SettingsCaption(text: "Sends your app versions to the configured endpoint to help detect new app updates. Only bundle ID, version, build, macOS version, and architecture are sent.")
                TextField("https://example.com/share", text: appState.prefBinding(\.communityShareEndpoint))
                    .settingsField()
                    .frame(width: 360)
                HStack(spacing: 8) {
                    Button("Share Now") {
                        Task { await appState.shareCommunityVersions() }
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                    .disabled(appState.communityShareInFlight)
                    if appState.communityShareInFlight {
                        ProgressView().controlSize(.small)
                    }
                }
                if let status = appState.communityShareStatus {
                    SettingsCaption(text: status)
                }
            }
            SettingsDivider()
            SettingsTabRow(label: "Preferences:") {
                SettingsCheckboxRow(
                    label: "Show beta and pre-release updates",
                    isOn: appState.prefBinding(\.showBetaUpdates),
                    caption: "Not every pre-release can be detected, so some may still show if an app uses non-standard versions.")
                SettingsCheckboxRow(
                    label: "Show less-verified updates",
                    isOn: appState.prefBinding(\.showLessVerifiedUpdates),
                    caption: "Less-verified updates may be newer releases that haven't been widely adopted yet.")
            }
            SettingsDivider()
            HStack {
                Spacer()
                Link("Read our Privacy Policy", destination: URL(string: "https://github.com/abyssbugg/appupdater/blob/main/README.md")!)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(UpdatestTheme.accent)
                Spacer()
            }
            .padding(.top, 4)
        }
    }
}

// MARK: - Advanced

struct SettingsAdvancedTab: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var glue: GluePanelsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SettingsTabRow(label: "System:") {
                Toggle("Use system proxy", isOn: systemProxyBinding)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                SettingsCaption(text: "Supports HTTP, HTTPS, and SOCKS proxies, and PAC files.")
            }
            SettingsDivider()
            SettingsTabRow(label: "Manual:") {
                Toggle("Use manual proxy", isOn: manualProxyBinding)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                SettingsCaption(text: "Uses the proxy below instead of the system's.")
                SettingsCaption(text: "Homebrew and mas use this proxy through the HTTP_PROXY, HTTPS_PROXY, and, for SOCKS, ALL_PROXY environment variables.")
                Button("Reset to Defaults") {
                    Task { _ = await glue.saveProxySettings(ProxySettings()) }
                }
                .buttonStyle(SettingsGrayButtonStyle())
                .padding(.top, 2)
            }
            SettingsDivider()
            HStack(spacing: 12) {
                Button("Clear Cache (" + cacheSizeText + ")") {
                    clearCache()
                }
                .buttonStyle(SettingsGrayButtonStyle())
                Button("Reset Warnings") {
                    resetWarnings()
                }
                .buttonStyle(SettingsGrayButtonStyle())
            }
            .frame(maxWidth: .infinity)
        }
        .task {
            await glue.loadProxySettings()
        }
    }

    private var systemProxyBinding: Binding<Bool> {
        Binding(
            get: { glue.proxySession.settings.mode == .system },
            set: { on in
                var settings = glue.proxySession.settings
                settings.mode = on ? .system : .none
                Task { _ = await glue.saveProxySettings(settings) }
            })
    }

    private var manualProxyBinding: Binding<Bool> {
        Binding(
            get: { glue.proxySession.settings.mode == .manual },
            set: { on in
                if on {
                    appState.requestSettingsSheet(.proxy)
                } else {
                    var settings = glue.proxySession.settings
                    settings.mode = .system
                    Task { _ = await glue.saveProxySettings(settings) }
                }
            })
    }

    private var cacheSizeText: String {
        let fm = FileManager.default
        let urls = [
            appState.appSupportDirectory.appendingPathComponent("cask.json"),
            appState.appSupportDirectory.appendingPathComponent("formula.json"),
            appState.communityCache.fileURL,
        ]
        var total: Int64 = 0
        for url in urls {
            if let attrs = try? fm.attributesOfItem(atPath: url.path),
               let size = attrs[.size] as? NSNumber {
                total += size.int64Value
            }
        }
        if total >= 1_048_576 {
            return String(format: "%.1f MB", Double(total) / 1_048_576.0)
        }
        return String(max(1, total / 1024)) + " KB"
    }

    private func clearCache() {
        Task {
            await appState.caskIndexStore.dropCache()
            let fm = FileManager.default
            try? fm.removeItem(at: appState.appSupportDirectory.appendingPathComponent("formula.json"))
            try? fm.removeItem(at: appState.appSupportDirectory.appendingPathComponent("formula.json.etag"))
            try? fm.removeItem(at: appState.communityCache.fileURL)
            appState.lastActionMessage = "Cache cleared."
        }
    }

    private func resetWarnings() {
        appState.preferences.suppressTerminalAlert = false
        appState.preferences.suppressManualAdoptionAlert = false
        appState.preferences.suppressManualSourceAlert = false
        appState.preferences.suppressManualSourceRemovalAlert = false
        appState.preferences.suppressUpdateAllAlert = false
        appState.preferences.suppressOpenAppsAlert = false
        appState.preferences.suppressSingleOpenAppAlert = false
        appState.persistPreferences()
        appState.lastActionMessage = "Warnings reset."
    }
}

// MARK: - About

struct SettingsAboutTab: View {
    @EnvironmentObject private var appState: AppState
    let selfUpdate: SelfUpdateCoordinator
    @State private var autoCheck = false

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0"
    }

    private var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "dev"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 18) {
                AppIconView(path: Bundle.main.bundlePath, size: 96)
                VStack(alignment: .leading, spacing: 6) {
                    Text("AppUpdater")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(UpdatestTheme.primaryText)
                    Text(version + " (" + build + ")")
                        .font(.system(size: 14))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                    Button("Check for Updates") {
                        selfUpdate.checkForUpdates()
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                    .padding(.top, 2)
                    Toggle("Automatically check for updates", isOn: $autoCheck)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))
                        .foregroundStyle(UpdatestTheme.primaryText)
                        .onChange(of: autoCheck) { _, newValue in
                            selfUpdate.automaticallyChecksForUpdates = newValue
                        }
                    Text("© 2026 AppUpdater. All Rights Reserved.")
                        .font(.system(size: 11))
                        .foregroundStyle(UpdatestTheme.tertiaryText)
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("AppUpdater is a hybrid macOS updater: MacUpdater-style verified installs with Updatest-style serverless discovery. To see the source and documentation, visit [github.com/abyssbugg/appupdater](https://github.com/abyssbugg/appupdater).")
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(SettingsStyle.tableAlternate))
            SettingsDivider()
            HStack(spacing: 10) {
                Button("What's New") {
                    appState.openURL(URL(string: "https://github.com/abyssbugg/appupdater/releases")!)
                }
                .buttonStyle(SettingsGrayButtonStyle())
                Spacer()
                Button("Visit Our Website") {
                    appState.openURL(URL(string: "https://github.com/abyssbugg/appupdater")!)
                }
                .buttonStyle(SettingsGrayButtonStyle())
                Button("Report an Issue") {
                    appState.openURL(URL(string: "https://github.com/abyssbugg/appupdater/issues")!)
                }
                .buttonStyle(SettingsGrayButtonStyle())
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Acknowledgements")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                Text("AppUpdater is built on the shoulders of giants. We're grateful to the open source community for their incredible work.")
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Homebrew")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                Text("The missing package manager for macOS. Thank you to the Homebrew maintainers and contributors for making software installation and updates seamless.")
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Link("brew.sh", destination: URL(string: "https://brew.sh")!)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.accent)
                Text("Sparkle")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                Text("A powerful and elegant software update framework for macOS. Sparkle makes it easy to keep apps up to date.")
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Link("sparkle-project.org", destination: URL(string: "https://sparkle-project.org")!)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.accent)
            }
        }
        .onAppear {
            autoCheck = selfUpdate.automaticallyChecksForUpdates
        }
    }
}
