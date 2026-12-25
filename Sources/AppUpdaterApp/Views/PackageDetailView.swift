import SwiftUI
import AppKit
import AppUpdaterCore

struct PackageDetailContent: View {
    let package: HomebrewPackage
    @EnvironmentObject private var appState: AppState
    @State private var confirmUninstall = false
    @State private var showDebugInfo = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                if let error = appState.homebrewError {
                    Text(error)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(.orange.opacity(0.10)))
                }
                if let output = appState.homebrewOutput, appState.preferences.showBrewOutput {
                    outputCard(output)
                }
                if package.isMissingApp {
                    Label("App missing from disk", systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.orange)
                }
                if package.isMissingReceipt {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Homebrew receipt is missing", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text("Homebrew installation data is missing. Repair to restore Homebrew management.")
                            .font(.system(size: 12))
                            .foregroundStyle(UpdatestTheme.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Homebrew will reinstall " + package.name
                            + " to restore its missing receipt. Some app data or settings may be reset.")
                            .font(.system(size: 11))
                            .foregroundStyle(UpdatestTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("Repair") {
                            Task { await appState.runHomebrewAction(.repair, package: package) }
                        }
                        .buttonStyle(SettingsGrayButtonStyle())
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(UpdatestTheme.cardBackground))
                }
                if package.isOutOfSync && !package.isMissingReceipt {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Homebrew Is Out of Sync")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(UpdatestTheme.primaryText)
                        Text("Homebrew records " + (package.latestVersionText ?? package.installedVersionText)
                            + " as its latest version, but the app is on " + (installedAppVersion ?? package.installedVersionText) + ".")
                            .font(.system(size: 12))
                            .foregroundStyle(UpdatestTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Button("Sync") {
                                Task { await appState.runHomebrewAction(.sync, package: package) }
                            }
                            .buttonStyle(SettingsGrayButtonStyle())
                            Button("Repair") {
                                Task { await appState.runHomebrewAction(.repair, package: package) }
                            }
                            .buttonStyle(SettingsGrayButtonStyle())
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(UpdatestTheme.cardBackground))
                }
                if package.hasManualInstaller {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Homebrew can't update this cask because it only provides an installer you run yourself. Download and run this update's installer.")
                            .font(.system(size: 12))
                            .foregroundStyle(UpdatestTheme.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                        if let raw = package.downloadURL, let url = URL(string: raw) {
                            Button("Open Download Page") { appState.openURL(url) }
                                .buttonStyle(SettingsGrayButtonStyle())
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(UpdatestTheme.cardBackground))
                }
                if package.requiresSudo {
                    Text("This update needs your administrator password. AppUpdater stages the exact command; you run it in Terminal.")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let command = appState.lastInstallCommand, appState.lastInstallPackageID == package.id {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Update in Terminal")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(UpdatestTheme.primaryText)
                        Text(command)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(UpdatestTheme.primaryText)
                            .textSelection(.enabled)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))
                        HStack(spacing: 8) {
                            Button("Open in Terminal...") { appState.runInTerminal(command) }
                                .buttonStyle(SettingsGrayButtonStyle())
                            Button("Copy Command") { appState.copyToPasteboard(command) }
                                .buttonStyle(SettingsGrayButtonStyle())
                        }
                        Text("If it needs your administrator password, Terminal will ask for it.")
                            .font(.system(size: 11))
                            .foregroundStyle(UpdatestTheme.secondaryText)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(UpdatestTheme.cardBackground))
                }
                if package.isDependency {
                    Text("Installed as a dependency (parent package may have been removed)")
                        .font(.system(size: 11))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                }
                if package.installedVersions.isEmpty {
                    Text("(not installed)")
                        .font(.system(size: 11))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                }
                VStack(alignment: .leading, spacing: 12) {
                    DetailSectionHeading(title: "Update")
                    DetailCard {
                        DetailRow(label: "Installed", value: installedText)
                        Divider().overlay(UpdatestTheme.divider)
                        DetailRow(label: "Homebrew", value: homebrewText, info: "Installed via Homebrew")
                    }
                }
                if package.isOutdated {
                    VStack(alignment: .leading, spacing: 12) {
                        DetailSectionHeading(title: "About this update")
                        DetailCard {
                            DetailRow(label: "Installed", value: installedText)
                            Divider().overlay(UpdatestTheme.divider)
                            DetailRow(label: "Available", value: package.latestVersionText ?? "—")
                            if let desc = package.description, !desc.isEmpty {
                                Divider().overlay(UpdatestTheme.divider)
                                DetailRow(label: "Description", value: desc)
                            }
                        }
                    }
                }
                Text("Last checked: " + lastCheckedText)
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                VStack(alignment: .leading, spacing: 12) {
                    DetailSectionHeading(title: "Package")
                    Text("Properties")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(UpdatestTheme.primaryText)
                    DetailCard {
                        DetailRow(label: "Version", value: installedText)
                        Divider().overlay(UpdatestTheme.divider)
                        DetailRow(label: "Install Type", value: installTypeText)
                        if let homepage = package.homepage, let url = URL(string: homepage) {
                            Divider().overlay(UpdatestTheme.divider)
                            linkField(label: "Homepage", url: url)
                        }
                        if let brewURL = brewPageURL {
                            Divider().overlay(UpdatestTheme.divider)
                            linkField(label: "Homebrew Page", url: brewURL)
                        }
                        if let date = package.installedDate {
                            Divider().overlay(UpdatestTheme.divider)
                            DetailRow(label: "Installed", value: date.formatted(date: .abbreviated, time: .omitted))
                        }
                        if let location = packageLocation {
                            Divider().overlay(UpdatestTheme.divider)
                            DetailRow(label: "Location", value: location, valueColor: UpdatestTheme.accent)
                        }
                    }
                }
                if !package.dependencies.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Dependencies").font(.system(size: 12, weight: .semibold))
                        Text(package.dependencies.joined(separator: ", "))
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                if let caveats = package.caveats, !caveats.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Caveats").font(.system(size: 12, weight: .semibold))
                        Text(caveats).font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
                if let reason = package.deprecationReason, !reason.isEmpty {
                    Text("Deprecated: " + reason).font(.system(size: 11)).foregroundStyle(.orange)
                }
                if let reason = package.disableReason, !reason.isEmpty {
                    Text("Disabled: " + reason).font(.system(size: 11)).foregroundStyle(.red)
                }
                if showDebugInfo {
                    Text(debugInfo)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(UpdatestTheme.cardBackground))
                }
                bottomLinks
            }
            .padding(.horizontal, 34)
            .padding(.top, 50)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(UpdatestTheme.primaryText)
        }
        .confirmationDialog(
            "Uninstall " + package.name + "?",
            isPresented: $confirmUninstall,
            titleVisibility: .visible
        ) {
            Button("Uninstall", role: .destructive) {
                Task { await appState.runHomebrewAction(.uninstall, package: package) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Runs brew uninstall for this package. AppUpdater shows the verbatim brew output.")
        }
    }

    private var installedText: String {
        package.installedVersionText.isEmpty ? "—" : package.installedVersionText
    }

    private var installedAppVersion: String? {
        guard package.kind == .cask, let appPath = resolvedAppPath else { return nil }
        let infoURL = URL(fileURLWithPath: appPath).appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let version = plist["CFBundleShortVersionString"] as? String,
              !version.isEmpty else { return nil }
        return version
    }

    private var homebrewText: String {
        package.latestVersionText ?? installedText
    }

    private var installTypeText: String {
        let origin = package.isDependency ? "Installed as Dependency" : "Explicitly Installed"
        let kind = package.kind == .cask ? "Homebrew Cask" : "Homebrew Formula"
        return origin + " · " + kind
    }

    private var brewPageURL: URL? {
        let path = package.kind == .cask ? "cask/" : "formula/"
        return URL(string: "https://formulae.brew.sh/" + path + package.name)
    }

    private var packageLocation: String? {
        if let cellar = package.cellarPath, !cellar.isEmpty { return cellar }
        return resolvedAppPath
    }

    private var resolvedAppPath: String? {
        let fm = FileManager.default
        for raw in package.appPaths {
            if raw.hasPrefix("/"), fm.fileExists(atPath: raw) { return raw }
            for candidate in ["/Applications/" + raw, NSHomeDirectory() + "/Applications/" + raw]
            where fm.fileExists(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    private var lastCheckedText: String {
        guard let date = appState.homebrewCheckedAt else { return "Not yet checked" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private var debugInfo: String {
        var lines: [String] = []
        lines.append("name: " + package.name)
        lines.append("kind: " + package.kind.rawValue)
        lines.append("installed: " + package.installedVersionText)
        lines.append("latest: " + (package.latestVersion ?? "—"))
        lines.append("outdated: " + String(package.isOutdated))
        lines.append("pinned: " + String(package.isPinned))
        lines.append("dependency: " + String(package.isDependency))
        if let tap = package.tap { lines.append("tap: " + tap) }
        if let cellar = package.cellarPath { lines.append("cellar: " + cellar) }
        if !package.appPaths.isEmpty { lines.append("apps: " + package.appPaths.joined(separator: ", ")) }
        if let homepage = package.homepage { lines.append("homepage: " + homepage) }
        return lines.joined(separator: "\n")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            packageIcon
            VStack(alignment: .leading, spacing: 8) {
                Text(package.name)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .lineLimit(2)
                if let desc = package.description, !desc.isEmpty {
                    Text(desc)
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                        .lineLimit(1)
                }
                HStack(spacing: 10) {
                    if package.isOutdated {
                        updatePill
                    }
                    optionsMenu
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var packageIcon: some View {
        if package.kind == .cask, let appPath = resolvedAppPath {
            AppIconView(path: appPath, size: 70)
        } else {
            Image(systemName: package.kind == .cask ? "shippingbox.fill" : "shippingbox")
                .font(.system(size: 40))
                .foregroundStyle(UpdatestTheme.secondaryText)
                .frame(width: 70, height: 70)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(UpdatestTheme.buttonBackground))
        }
    }

    private var updatePill: some View {
        Button {
            appState.enqueueHomebrewPackageUpdate(package)
        } label: {
            Text(appState.homebrewActionInFlight == package.id
                || appState.isPackageQueuedOrRunning(package) ? "Updating…" : "Update")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(minWidth: 84, minHeight: 28)
                .padding(.horizontal, 8)
                .background(Capsule().fill(UpdatestTheme.accent))
        }
        .buttonStyle(.plain)
        .disabled(appState.homebrewActionInFlight != nil)
        .help("Run brew upgrade for this package")
    }

    private var optionsMenu: some View {
        Menu {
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
            if package.isOutdated {
                Button("Update") { appState.enqueueHomebrewPackageUpdate(package) }
            }
            Button("Reinstall") { Task { await appState.runHomebrewAction(.reinstall, package: package) } }
            if package.isPinned {
                Button("Unpin") { Task { await appState.runHomebrewAction(.unpin, package: package) } }
            } else {
                Button("Pin") { Task { await appState.runHomebrewAction(.pin, package: package) } }
            }
            if package.kind == .cask {
                Button("Adopt") { Task { await appState.runHomebrewAction(.adopt, package: package) } }
                Button("Unadopt") { Task { await appState.runHomebrewAction(.unadopt, package: package) } }
            }
            Button("Sync") { Task { await appState.runHomebrewAction(.sync, package: package) } }
            Button("Repair") { Task { await appState.runHomebrewAction(.repair, package: package) } }
            Divider()
            Button("Uninstall " + package.name + "…", role: .destructive) { confirmUninstall = true }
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

    private func revealInFinder() {
        if let path = packageLocation {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        }
    }

    private func linkField(label: String, url: URL) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(UpdatestTheme.primaryText)
            HStack(spacing: 8) {
                Button {
                    appState.openURL(url)
                } label: {
                    Text(url.absoluteString)
                        .font(.system(size: 13))
                        .foregroundStyle(UpdatestTheme.accent)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                Button {
                    appState.copyToPasteboard(url.absoluteString)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                }
                .buttonStyle(.plain)
                .help("Copy link")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(UpdatestTheme.buttonBackground))
        }
        .padding(.vertical, 10)
    }

    private var bottomLinks: some View {
        HStack(spacing: 18) {
            Button {
                if let url = URL(string: "https://github.com/abyssbugg/appupdater/issues") {
                    appState.openURL(url)
                }
            } label: {
                Label("Report an Issue", systemImage: "exclamationmark.triangle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(UpdatestTheme.accent)
            }
            .buttonStyle(.plain)
            Button {
                showDebugInfo.toggle()
                if showDebugInfo { appState.copyToPasteboard(debugInfo) }
            } label: {
                Label("Show Debug Info", systemImage: "info.circle")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(UpdatestTheme.accent)
            }
            .buttonStyle(.plain)
            Spacer()
        }
    }

    private func outputCard(_ output: HomebrewCommandResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(output.succeeded ? "Command succeeded" : "Command failed",
                      systemImage: output.succeeded ? "checkmark.circle" : "xmark.octagon")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(output.succeeded ? .green : .orange)
                Spacer()
                Text("exit " + String(output.exitStatus) + (output.timedOut ? " (timed out)" : ""))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Text(output.command).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
            if !output.output.isEmpty {
                Text(output.output)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.35)))
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("No Homebrew Output")
                        .font(.system(size: 12, weight: .semibold))
                    Text("No brew output was captured for this update.")
                        .font(.system(size: 11))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 10).fill(UpdatestTheme.cardBackground))
    }
}
