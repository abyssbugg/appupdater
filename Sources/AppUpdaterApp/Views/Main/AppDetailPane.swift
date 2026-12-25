import SwiftUI
import AppKit
import AppUpdaterCore

/// Right pane. Empty state mirrors Updatest's "No App Selected".
struct AppDetailPane: View {
    let row: AppRow?

    var body: some View {
        if let row {
            AppDetailContent(row: row)
                .id(row.id)
        } else {
            VStack(spacing: 8) {
                Text("No App Selected")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct AppDetailContent: View {
    let row: AppRow
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var glue: GluePanelsModel
    @State var noteDraft = ""
    @State var noteLoaded = false
    @State var showDebugInfo = false
    @State var showSecurityDetails = true
    @State var showAllSourcesExpanded = false
    @State var confirmAdopt = false
    @State var showAddSource = false
    @State var architectureText: String?
    @State var installedDate: Date?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                updateSection
                    .padding(.top, 28)
                if let resolved = row.check?.resolved {
                    whatsNewSection(resolved)
                        .padding(.top, 28)
                }
                if row.check != nil {
                    versionComparisonSection
                        .padding(.top, 28)
                }
                appSection
                    .padding(.top, 28)
            }
            .padding(.horizontal, 28)
            .padding(.top, 50)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(UpdatestTheme.primaryText)
        }
        .background(UpdatestTheme.detailBackground)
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
            Text(appState.adoptionConfirmationMessage(for: row))
        }
        .sheet(isPresented: $showAddSource) {
            AddSourceSheet(
                app: row.app,
                store: appState.manualSourceStore,
                onChange: { Task { await appState.refreshInventoryOnly() } })
        }
        .task(id: row.app.path) {
            await loadMetadata()
        }
        .task(id: row.app.bundleIdentifier) {
            loadNote()
        }
        .onChange(of: noteDraft) { _, newValue in
            guard noteLoaded else { return }
            let bundleID = row.app.bundleIdentifier
            Task { await appState.setNote(bundleID: bundleID, text: newValue) }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            AppIconView(path: row.app.path, size: 70)
                .padding(.top, 4)
            VStack(alignment: .leading, spacing: 8) {
                Text(row.app.name)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .lineLimit(2)
                if let token = appState.displayCaskToken(for: row) {
                    Button {
                        if let url = URL(string: "https://formulae.brew.sh/cask/" + token) {
                            appState.openURL(url)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "shippingbox")
                                .font(.system(size: 12, weight: .medium))
                            Text(token)
                                .font(.system(size: 13, weight: .medium))
                        }
                        .foregroundStyle(UpdatestTheme.accent)
                    }
                    .buttonStyle(.plain)
                    .help("Open the Homebrew cask page")
                }
                HStack(spacing: 10) {
                    if row.updateAvailable {
                        if appState.canUpdate(row) {
                            updatePill
                        } else {
                            openPill
                        }
                    }
                    optionsMenu
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
    }

    private var openPill: some View {
        Button {
            openApp()
        } label: {
            Text("Open...")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(UpdatestTheme.primaryText)
                .frame(minWidth: 84, minHeight: 28)
                .padding(.horizontal, 8)
                .background(Capsule().fill(UpdatestTheme.buttonBackground))
        }
        .buttonStyle(.plain)
        .help("Open the app")
    }

    private var updatePill: some View {
        Button {
            if row.app.isMacAppStore {
                Task { await appState.updateViaMAS(row: row) }
            } else if appState.isHomebrewManagedUpdate(row) {
                appState.enqueueHomebrewUpdate(row: row)
            } else {
                Task { await appState.requestInstall(bundleID: row.app.bundleIdentifier) }
            }
        } label: {
            Text(appState.installInFlightBundleID == row.app.bundleIdentifier
                || appState.isQueuedOrRunning(bundleID: row.app.bundleIdentifier)
                || appState.homebrewActionInFlight != nil ? "Updating…" : appState.updateActionTitle(for: row))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(minWidth: 84, minHeight: 28)
                .padding(.horizontal, 8)
                .background(Capsule().fill(UpdatestTheme.accent))
        }
        .buttonStyle(.plain)
        .disabled(appState.isQueuedOrRunning(bundleID: row.app.bundleIdentifier)
            || appState.homebrewActionInFlight != nil)
        .help(appState.isHomebrewManagedUpdate(row)
            ? "Update through Homebrew"
            : "Install the verified update")
    }

    private var optionsMenu: some View {
        Menu {
            Button("Refresh") { Task { await appState.list.refresh() } }
            if appState.isAdoptable(row) && appState.preferences.showBrewAdoption {
                Button("Adopt with Homebrew…") {
                    confirmAdopt = true
                }
            }
            Button("Add Source…") {
                showAddSource = true
            }
            Divider()
            if row.updateAvailable, let claim = row.check?.resolved?.newestShortVersion {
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
            Button("Ignore") {
                Task { await appState.list.ignoreBundle(row.app.bundleIdentifier) }
            }
            Menu("Ignore Temporarily") {
                Button("1 Hour") {
                    Task {
                        await appState.addIgnore(
                            kind: .appTemporary,
                            target: row.app.bundleIdentifier,
                            durationSeconds: 3600)
                    }
                }
                Button("24 Hours") {
                    Task {
                        await appState.addIgnore(
                            kind: .appTemporary,
                            target: row.app.bundleIdentifier,
                            durationSeconds: 86400)
                    }
                }
                Button("7 Days") {
                    Task {
                        await appState.addIgnore(
                            kind: .appTemporary,
                            target: row.app.bundleIdentifier,
                            durationSeconds: 7 * 86400)
                    }
                }
            }
            if appState.isAdoptable(row) {
                Button("Stop Suggesting Homebrew Adoption") {
                    Task { await appState.addIgnore(kind: .adoption, target: row.app.bundleIdentifier) }
                }
                TemporaryIgnoreMenu(
                    title: "Stop Suggesting Temporarily",
                    kind: .adoptionTemporary,
                    target: row.app.bundleIdentifier)
            }
            if row.categorySources.contains(.community) {
                Button("Stop Sharing with Community Feed") {
                    Task { await appState.addIgnore(kind: .api, target: row.app.bundleIdentifier) }
                }
                TemporaryIgnoreMenu(
                    title: "Stop Sharing Temporarily",
                    kind: .apiTemporary,
                    target: row.app.bundleIdentifier)
            }
            Divider()
            Button("Open") { openApp() }
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: row.app.path)])
            }
            Divider()
            Menu("More") {
                Toggle("Include in Automatic Checks", isOn: Binding(
                    get: { row.decision.autoCheck },
                    set: { enabled in
                        Task { await appState.setAutoCheck(row.app.bundleIdentifier, enabled) }
                    }))
                Toggle("Force Quit If Needed (opt-in)", isOn: Binding(
                    get: { appState.forceQuitRunningApps },
                    set: { appState.forceQuitRunningApps = $0 }))
                if row.decision.ignoredBundle || row.decision.ignoredVersion || !row.decision.autoCheck {
                    Button("Clear Rules") {
                        Task { await appState.removeRules(for: row.app.bundleIdentifier) }
                    }
                }
                if appState.caskToken(for: row) != nil {
                    Button("Update via Homebrew") {
                        Task { await appState.updateViaHomebrew(row: row) }
                    }
                    Button("Sync with Homebrew") {
                        Task { await appState.requestSync(row: row) }
                    }
                    Button("Repair with Homebrew") {
                        Task { await appState.requestRepair(row: row) }
                    }
                    Button("Unadopt from Homebrew") {
                        Task { await appState.requestUnadopt(row: row) }
                    }
                }
                if appState.appStoreID(for: row) != nil {
                    Button("Update via App Store") {
                        Task { await appState.updateViaMAS(row: row) }
                    }
                }
                if appState.isSparkleManagedUpdate(row) {
                    Button("Trigger Sparkle Update") {
                        Task { await appState.triggerSparkleUpdate(for: row) }
                    }
                }
                if appState.managedUpdater(for: row) != nil {
                    Button("Open Managed Updater") {
                        appState.openManagedUpdater(for: row)
                    }
                }
                Button("Uninstall…") {
                    Task { await appState.requestUninstall(row: row) }
                }
                Button("Copy Debug Info") {
                    appState.copyDebugInfo(for: row)
                }
                Button("Restore Backup…") {
                    appState.requestSettingsSheet(.backups)
                }
                Button("Copy Bundle Identifier") {
                    appState.copyToPasteboard(row.app.bundleIdentifier)
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(UpdatestTheme.primaryText)
                .frame(width: 84, height: 28)
                .background(Capsule().fill(UpdatestTheme.buttonBackground))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .help("More actions")
    }

    private func openApp() {
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: row.app.path),
            configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - Update section

    private var updateSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            DetailSectionHeading(title: "Update")
            if let managed = appState.managedUpdater(for: row),
               !(managed.kind == .homebrew && appState.isInstalledViaHomebrew(row)),
               !(managed.kind == .electron && row.check?.resolved?.source == .unknown) {
                managedCard(managed)
                if let url = learnMoreURL(for: managed) {
                    Button {
                        if url.isFileURL {
                            appState.openApp(path: url.path)
                        } else {
                            appState.openURL(url)
                        }
                    } label: {
                        Text("Learn More")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(UpdatestTheme.accent)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, -2)
                }
            }
            if row.updateAvailable, let resolved = row.check?.resolved {
                installedCard(version: VersionText.installedDetailed(row.app))
                primarySourceCard(resolved)
                if resolved.isVersionMismatch == true {
                    versionMismatchNotice(resolved)
                }
                if !appState.preferences.hasAppManagementPermission {
                    appManagementNotice
                }
                ForEach(Array(secondaryEntries.enumerated()), id: \.offset) { pair in
                    secondarySourceCard(pair.element)
                }
                if !row.categorySources.contains(.community) {
                    communityStatusCard
                }
                if secondaryEntries.isEmpty {
                    showAllSourcesDisclosure
                }
            } else {
                allSourcesCard
            }
            if row.answeringSources.isEmpty,
               appState.preferences.showsNoUpdateSourceNotice,
               !appState.preferences.hiddenNoUpdateSourceNoticeApps.contains(row.app.bundleIdentifier) {
                noUpdateSourceNotice
            }
            if row.isPaidUpgrade {
                Text("Upgrade available — the installed build is a demo/trial.")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
            }
            if row.isMutedUpdate {
                Text("Muted by one of your rules — shown for the record, not offered.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            if row.app.isMacAppStore {
                storeNotice
                if appState.preferences.showBrewAdoption && !appState.preferences.disableMASAdoption {
                    AdoptSection(row: row)
                }
            } else if appState.isAdoptable(row) && appState.preferences.showBrewAdoption {
                adoptionCard
            }
            lastChecked
        }
    }

    private var adoptionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Homebrew can manage this app's updates.")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(UpdatestTheme.primaryText)
            Text("Homebrew has a cask for " + row.app.name
                + ". Adopting it with that cask lets Homebrew manage the app, and AppUpdater updates it through Homebrew from then on."
                + (appState.isManualInstallerCask(for: row)
                    ? " " + row.app.name + " installs with its own installer. Unadopt it to stop Homebrew managing it."
                    : ""))
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                Button("Adopt with Homebrew") {
                    confirmAdopt = true
                }
                .buttonStyle(SettingsGrayButtonStyle())
                Button("Stop Suggesting Homebrew Adoption") {
                    Task { await appState.addIgnore(kind: .adoption, target: row.app.bundleIdentifier) }
                }
                .buttonStyle(SettingsGrayButtonStyle())
                Menu("Stop Suggesting Temporarily") {
                    Button("1 Day") {
                        Task { await appState.addIgnore(kind: .adoptionTemporary, target: row.app.bundleIdentifier, durationSeconds: 86_400) }
                    }
                    Button("1 Week") {
                        Task { await appState.addIgnore(kind: .adoptionTemporary, target: row.app.bundleIdentifier, durationSeconds: 7 * 86_400) }
                    }
                    Button("1 Month") {
                        Task { await appState.addIgnore(kind: .adoptionTemporary, target: row.app.bundleIdentifier, durationSeconds: 30 * 86_400) }
                    }
                }
                .buttonStyle(SettingsGrayButtonStyle())
                Button("Hide Notice for All Apps") {
                    appState.preferences.showBrewAdoption = false
                    appState.persistPreferences()
                }
                .buttonStyle(SettingsGrayButtonStyle())
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

    private var noUpdateSourceNotice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(row.app.name + " doesn't say where its updates come from: it has no Sparkle feed, App Store listing, Homebrew cask, or other source AppUpdater can check on this Mac.")
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text("Adopt it with Homebrew, or add a source, so AppUpdater can check it.")
                .font(.system(size: 12))
                .foregroundStyle(UpdatestTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if appState.isAdoptable(row) && appState.preferences.showBrewAdoption {
                    Button("Adopt with Homebrew") {
                        confirmAdopt = true
                    }
                    .buttonStyle(SettingsGrayButtonStyle())
                }
                Button("Add Source…") {
                    showAddSource = true
                }
                .buttonStyle(SettingsGrayButtonStyle())
                Spacer(minLength: 8)
                Button("Hide Notice") {
                    appState.preferences.hiddenNoUpdateSourceNoticeApps.append(row.app.bundleIdentifier)
                    appState.persistPreferences()
                }
                .buttonStyle(SettingsGrayButtonStyle())
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

    private var versionComparisonSection: some View {
        let explanation = appState.versionExplanation(for: row)
        return VStack(alignment: .leading, spacing: 12) {
            DetailSectionHeading(title: "Version Comparison")
            DetailCard {
                DetailRow(label: "Installed", value: VersionText.installed(row.app))
                Divider().overlay(UpdatestTheme.divider)
                DetailRow(label: "Latest", value: row.check?.resolved?.newestShortVersion ?? "—")
                Divider().overlay(UpdatestTheme.divider)
                DetailRow(label: "Result", value: explanation.summary)
                Divider().overlay(UpdatestTheme.divider)
                DetailRow(label: "Details", value: explanation.detail)
                if let index = explanation.firstDifferenceIndex {
                    Divider().overlay(UpdatestTheme.divider)
                    DetailRow(
                        label: "First difference",
                        value: "Component " + String(index + 1) + ": installed "
                            + (explanation.installedComponent ?? "?") + " vs latest "
                            + (explanation.latestComponent ?? "?"))
                }
            }
            if row.isMutedUpdate {
                Text("A newer version was found, but it's ignored, skipped, or pinned, or the installed version has since reached it.")
                    .font(.system(size: 11))
                    .foregroundStyle(UpdatestTheme.secondaryText)
            } else if !row.updateAvailable, explanation.verdict == .installedHigher {
                Text("No source offered a newer version at the last check.")
                    .font(.system(size: 11))
                    .foregroundStyle(UpdatestTheme.secondaryText)
            }
        }
    }

    private func learnMoreURL(for managed: ManagedUpdaterInfo) -> URL? {
        if let url = managed.actionURL { return url }
        if managed.kind == .homebrew {
            if let token = appState.displayCaskToken(for: row) {
                return URL(string: "https://formulae.brew.sh/cask/" + token)
            }
            return URL(string: "https://docs.brew.sh/")
        }
        return nil
    }

    private func managedCard(_ managed: ManagedUpdaterInfo) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Text(managed.note)
                .font(.system(size: 13))
                .foregroundStyle(UpdatestTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Menu {
                Button(managed.actionTitle) { appState.openManagedUpdater(for: row) }
                Button("Open App") { openApp() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .frame(width: 54, height: 28)
                    .background(Capsule().fill(UpdatestTheme.buttonBackground))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .fixedSize()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(UpdatestTheme.cardBackground))
    }

    private func installedCard(version: String) -> some View {
        DetailCard {
            DetailRow(label: "Installed", value: version)
        }
    }

    private func loadNote() {
        noteLoaded = false
        noteDraft = appState.noteText(for: row.app.bundleIdentifier)
        noteLoaded = true
    }

    private func loadMetadata() async {
        installedDate = bundleInstalledDate()
        architectureText = probeArchitecture()
        if glue.securityReports[row.app.path] == nil && !glue.securityInFlight.contains(row.app.path) {
            await glue.inspectSecurity(appPath: row.app.path)
        }
    }

    private func bundleInstalledDate() -> Date? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: row.app.path) else { return nil }
        if let created = attrs[.creationDate] as? Date { return created }
        return attrs[.modificationDate] as? Date
    }

    private func probeArchitecture() -> String? {
        let bundleURL = URL(fileURLWithPath: row.app.path, isDirectory: true)
        let infoURL = bundleURL.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let executable = plist["CFBundleExecutable"] as? String,
              !executable.isEmpty else {
            return nil
        }
        let executableURL = bundleURL.appendingPathComponent("Contents/MacOS/" + executable)
        let report = MachOArchParser.archReport(binaryAt: executableURL)
        guard report.isMachO, !report.architectures.isEmpty else { return nil }
        var parts: [String] = []
        if report.architectures.contains(.arm64) { parts.append("Apple Silicon") }
        if report.architectures.contains(.x86_64) { parts.append("Intel 64-bit") }
        if report.architectures.contains(.x86) { parts.append("Intel 32-bit") }
        if report.architectures.contains(.arm) { parts.append("Apple Silicon 32-bit") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

// MARK: - Detail pill button

struct DetailPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(UpdatestTheme.primaryText)
            .padding(.horizontal, 18)
            .padding(.vertical, 7)
            .background(Capsule().fill(configuration.isPressed ? UpdatestTheme.actionsPill : UpdatestTheme.buttonBackground))
            .contentShape(Capsule())
    }
}
