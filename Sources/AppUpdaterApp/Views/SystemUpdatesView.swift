import SwiftUI
import AppKit
import AppUpdaterCore

private enum SystemFilter: String, CaseIterable, Identifiable {
    case all, updatesOnly, skippedUpdates
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "All"
        case .updatesOnly: return "Updates Only"
        case .skippedUpdates: return "Skipped Updates"
        }
    }
}

private enum SystemSort: String, CaseIterable, Identifiable {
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

private enum SystemSourceFilter: String, CaseIterable, Identifiable {
    case all, softwareUpdate, gitHub
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "All"
        case .softwareUpdate: return "Software Update"
        case .gitHub: return "GitHub"
        }
    }
}

/// System tab — Updatest table layout: System / Installed / Available /
/// Source columns, kind filter, and a detail pane. macOS updates are staged
/// as owner-run commands; Homebrew self-update can run in-app on click.
struct SystemUpdatesView: View {
    @EnvironmentObject private var appState: AppState
    @Binding var showDetail: Bool
    @State private var filter: SystemFilter = .all
    @State private var sort: SystemSort = .updatesFirst
    @State private var sourceFilter: SystemSourceFilter = .all
    @State private var ignoredOnly = false
    @State private var selectedID: String?

    private var snapshot: SystemUpdateSnapshot? { appState.systemSnapshot }

    private var filteredEntries: [SystemUpdateEntry] {
        guard let entries = snapshot?.entries else { return [] }
        var result = entries
        switch sourceFilter {
        case .all: break
        case .softwareUpdate: result = result.filter { $0.source == "Software Update" }
        case .gitHub: result = result.filter { $0.source == "GitHub" }
        }
        switch filter {
        case .all: break
        case .updatesOnly: result = result.filter { $0.version != nil }
        case .skippedUpdates: result = result.filter { isSkipped($0) }
        }
        if ignoredOnly { result = result.filter { isIgnored($0) } }
        switch sort {
        case .updatesFirst:
            return result.sorted {
                if ($0.version != nil) != ($1.version != nil) { return $0.version != nil }
                let left = systemOrder($0)
                let right = systemOrder($1)
                if left != right { return left < right }
                return $0.title.lowercased() < $1.title.lowercased()
            }
        case .nameAZ:
            return result.sorted { $0.title.lowercased() < $1.title.lowercased() }
        case .nameZA:
            return result.sorted { $0.title.lowercased() > $1.title.lowercased() }
        }
    }

    private var allCount: Int { snapshot?.entries.count ?? 0 }
    private var softwareUpdateCount: Int { snapshot?.entries.filter { $0.source == "Software Update" }.count ?? 0 }
    private var gitHubCount: Int { snapshot?.entries.filter { $0.source == "GitHub" }.count ?? 0 }
    private var updatesOnlyCount: Int { snapshot?.entries.filter { $0.version != nil }.count ?? 0 }
    private var skippedCount: Int { snapshot?.entries.filter { isSkipped($0) }.count ?? 0 }
    private var ignoredCount: Int { snapshot?.entries.filter { isIgnored($0) }.count ?? 0 }

    private func systemOrder(_ entry: SystemUpdateEntry) -> Int {
        if entry.kind == .macOS && entry.title.localizedCaseInsensitiveContains("macOS") { return 0 }
        if entry.kind == .macOS && entry.title == "Safari" { return 1 }
        switch entry.kind {
        case .commandLineTools: return 2
        case .rosetta: return 3
        case .homebrew: return 4
        default: return 5
        }
    }

    private func isIgnored(_ entry: SystemUpdateEntry) -> Bool {
        appState.ignoreEntries.contains { ignore in
            guard ignore.kind == .system || ignore.kind == .systemTemporary else { return false }
            return ignore.target == entry.label || ignore.target == entry.id
        }
    }

    private func isSkipped(_ entry: SystemUpdateEntry) -> Bool {
        guard let version = entry.version else { return false }
        return appState.ignoreEntries.contains { ignore in
            guard ignore.kind == .versionSkip || ignore.kind == .versionSkipTemporary else { return false }
            guard ignore.target == entry.label || ignore.target == entry.id else { return false }
            return ignore.version == nil || ignore.version == version
        }
    }

    private var selectedEntry: SystemUpdateEntry? {
        guard let selectedID else { return nil }
        return snapshot?.entries.first { $0.id == selectedID }
    }

    private func restoreNavigation() {
        let nav = appState.navigationState
        filter = SystemFilter(rawValue: nav.systemFilter) ?? .all
        sort = SystemSort(rawValue: nav.systemSort) ?? .updatesFirst
        sourceFilter = SystemSourceFilter(rawValue: nav.systemSource) ?? .all
        ignoredOnly = nav.systemIgnoredOnly
        selectedID = nav.selectedSystemID
    }

    private func applyRequestedSystem() {
        guard let requested = appState.requestedSystemID else { return }
        selectedID = requested
        appState.requestedSystemID = nil
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                header
                tableHeader
                Divider()
                if filteredEntries.isEmpty {
                    emptyState
                } else {
                    rowsList
                }
                UpdatestFooter(
                    isRefreshing: appState.systemLoading,
                    lastWindowCheckAt: nil,
                    secondaryText: "On next refresh",
                    onRefresh: { Task { await appState.loadSystemUpdates() } },
                    showDetail: $showDetail)
            }
            .background(UpdatestTheme.listBackground)
            if showDetail {
                Rectangle().fill(UpdatestTheme.divider).frame(width: 1)
                SystemDetailPane(entry: selectedEntry)
                    .frame(width: UpdatestTheme.detailWidth)
                    .background(UpdatestTheme.detailBackground)
            }
        }
        .onAppear { restoreNavigation() }
        .task {
            if appState.systemSnapshot == nil { await appState.loadSystemUpdates() }
            applyRequestedSystem()
        }
        .onChange(of: filter) { _, new in
            appState.updateNavigation { $0.systemFilter = new.rawValue }
        }
        .onChange(of: sort) { _, new in
            appState.updateNavigation { $0.systemSort = new.rawValue }
        }
        .onChange(of: sourceFilter) { _, new in
            appState.updateNavigation { $0.systemSource = new.rawValue }
        }
        .onChange(of: ignoredOnly) { _, new in
            appState.updateNavigation { $0.systemIgnoredOnly = new }
        }
        .onChange(of: selectedID) { _, new in
            appState.updateNavigation { $0.selectedSystemID = new }
        }
        .onChange(of: appState.requestedSystemID) { _, _ in
            applyRequestedSystem()
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("System")
                .font(.system(size: 14.5, weight: .bold))
                .foregroundStyle(UpdatestTheme.primaryText)
                .offset(y: 1)
            Spacer(minLength: 8)
            Button {
                Task { await appState.loadSystemUpdates() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(UpdatestTheme.refreshBackground))
            }
            .buttonStyle(.plain)
            .disabled(appState.systemLoading)
            .help("Check system updates")
            .offset(y: -8)
        }
        .padding(.leading, 13)
        .padding(.trailing, 6)
        .padding(.top, 16)
        .padding(.bottom, 0)
        .background(UpdatestTheme.headerBackground)
    }

    private func systemFilterButton(_ item: SystemFilter, title: String) -> some View {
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
                        systemFilterButton(.all, title: "All (" + String(allCount) + ")")
                        systemFilterButton(.updatesOnly, title: "Updates Only (" + String(updatesOnlyCount) + ")")
                        systemFilterButton(.skippedUpdates, title: "Skipped Updates (" + String(skippedCount) + ")")
                    }
                    Section("Ignored") {
                        Button {
                            ignoredOnly.toggle()
                        } label: {
                            if ignoredOnly {
                                Label("By You (" + String(ignoredCount) + ")", systemImage: "checkmark")
                            } else {
                                Text("By You (" + String(ignoredCount) + ")")
                            }
                        }
                    }
                    Section("Sort") {
                        Picker("Sort", selection: $sort) {
                            ForEach(SystemSort.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.inline)
                    }
                } label: {
                    Text("System")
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
                        Text("All (" + String(allCount) + ")").tag(SystemSourceFilter.all)
                        Text("Software Update (" + String(softwareUpdateCount) + ")").tag(SystemSourceFilter.softwareUpdate)
                        Text("GitHub (" + String(gitHubCount) + ")").tag(SystemSourceFilter.gitHub)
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

    private var rowsList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(filteredEntries.enumerated()), id: \.element.id) { index, entry in
                    SystemTableRow(
                        entry: entry,
                        selected: selectedID == entry.id,
                        alternate: index % 2 == 1,
                        onSelect: { selectedID = entry.id })
                }
            }
            .padding(.top, 10)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "gearshape.2")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
            Text(snapshot == nil ? "Not Checked Yet" : "No System Items")
                .font(.title3.weight(.semibold))
            Text(snapshot == nil
                 ? "Press Refresh to check macOS Software Update, Homebrew, Command Line Tools, and Rosetta."
                 : "Nothing matches the current filter.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SystemTableRow: View {
    let entry: SystemUpdateEntry
    let selected: Bool
    var alternate: Bool = false
    let onSelect: () -> Void
    @EnvironmentObject private var appState: AppState

    private var primary: Color { selected ? .white : UpdatestTheme.primaryText }
    private var secondary: Color { selected ? Color.white.opacity(0.82) : UpdatestTheme.secondaryText }

    var body: some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: 19, height: 1)
            Image(systemName: symbol(for: entry))
                .font(.system(size: 18))
                .foregroundStyle(secondary)
                .frame(width: 30, height: 30)
            Color.clear.frame(width: 15, height: 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(primary)
                    .lineLimit(1)
                if entry.recommended == true {
                    Text("recommended")
                        .font(.system(size: 10))
                        .foregroundStyle(secondary)
                }
            }
            .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            Text(installedText)
                .font(.system(size: 12))
                .foregroundStyle(secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 115, alignment: .leading)

            Text(entry.version ?? "")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 116, alignment: .leading)

            Text(entry.source)
                .font(.system(size: 12))
                .foregroundStyle(secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: 170, alignment: .leading)
            Color.clear.frame(width: 22, height: 1)
        }
        .frame(height: UpdatestTheme.rowHeight)
        .background(selected ? UpdatestTheme.selectedRow : (alternate ? UpdatestTheme.rowAlternate : UpdatestTheme.listBackground))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .contextMenu {
            Button("Check for Updates") { Task { await appState.loadSystemUpdates() } }
            Divider()
            if let version = entry.version, !version.isEmpty {
                Button("Skip Update") {
                    Task { await appState.addIgnore(kind: .versionSkip, target: entry.label, version: version) }
                }
                Menu("Skip Update Temporarily") {
                    Button("1 Day") {
                        Task { await appState.addIgnore(kind: .versionSkipTemporary, target: entry.label, version: version, durationSeconds: 86_400) }
                    }
                    Button("1 Week") {
                        Task { await appState.addIgnore(kind: .versionSkipTemporary, target: entry.label, version: version, durationSeconds: 7 * 86_400) }
                    }
                    Button("1 Month") {
                        Task { await appState.addIgnore(kind: .versionSkipTemporary, target: entry.label, version: version, durationSeconds: 30 * 86_400) }
                    }
                }
            }
            Button("Ignore") {
                Task { await appState.addIgnore(kind: .system, target: entry.label) }
            }
            Menu("Ignore Temporarily") {
                Button("1 Hour") {
                    Task { await appState.addIgnore(kind: .systemTemporary, target: entry.label, durationSeconds: 3600) }
                }
                Button("24 Hours") {
                    Task { await appState.addIgnore(kind: .systemTemporary, target: entry.label, durationSeconds: 86400) }
                }
                Button("7 Days") {
                    Task { await appState.addIgnore(kind: .systemTemporary, target: entry.label, durationSeconds: 604800) }
                }
            }
            Divider()
            Button("Open Software Update Settings…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityLabel(entry.title)
        .accessibilityAction { onSelect() }
    }

    private var installedText: String {
        entry.installedVersion ?? "—"
    }

    private func symbol(for entry: SystemUpdateEntry) -> String {
        if entry.title == "Safari" { return "hammer" }
        switch entry.kind {
        case .macOS: return "apple.logo"
        case .homebrew: return "mug.fill"
        case .commandLineTools: return "hammer"
        case .rosetta: return "hammer"
        case .other: return "gearshape"
        }
    }
}

struct SystemDetailPane: View {
    let entry: SystemUpdateEntry?
    @EnvironmentObject private var appState: AppState

    var body: some View {
        if let entry {
            SystemDetailContent(entry: entry)
                .id(entry.id)
        } else {
            VStack(spacing: 8) {
                Text("No System Selected")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(UpdatestTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct SystemDetailContent: View {
    let entry: SystemUpdateEntry
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                if let error = appState.systemError,
                   error != "softwareupdate reported no parseable update items" {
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
                VStack(alignment: .leading, spacing: 12) {
                    DetailSectionHeading(title: "Update")
                    DetailCard {
                        DetailRow(label: "Installed", value: installedText)
                        Divider().overlay(UpdatestTheme.divider)
                        DetailRow(label: entry.source, value: availableText, info: sourceInfo)
                        if entry.kind == .homebrew, let url = URL(string: "https://github.com/Homebrew/brew") {
                            Divider().overlay(UpdatestTheme.divider)
                            linkRow(label: "Homebrew/brew", url: url)
                        }
                    }
                }
                Text("Last checked: " + lastCheckedText)
                    .font(.system(size: 12))
                    .foregroundStyle(UpdatestTheme.secondaryText)
                if entry.kind == .homebrew, let at = appState.homebrewSelfUpdateAt {
                    Text("Last self-update: " + at.formatted(date: .abbreviated, time: .shortened)
                        + (appState.homebrewSelfUpdateVersion.map { " (Homebrew " + $0 + ")" } ?? ""))
                        .font(.system(size: 12))
                        .foregroundStyle(UpdatestTheme.secondaryText)
                }
                VStack(alignment: .leading, spacing: 12) {
                    DetailSectionHeading(title: "System")
                    Text("Properties")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(UpdatestTheme.primaryText)
                    DetailCard {
                        DetailRow(label: "Version", value: versionText)
                        if let build = buildText {
                            Divider().overlay(UpdatestTheme.divider)
                            DetailRow(label: "Build", value: build)
                        }
                    }
                }
                if let notes = entry.releaseNotes, !notes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Release Notes").font(.system(size: 12, weight: .semibold))
                        Text(notes).font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }
            .padding(.horizontal, 34)
            .padding(.top, 50)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(UpdatestTheme.primaryText)
        }
    }

    private var installedText: String {
        entry.installedVersion ?? "—"
    }

    private var availableText: String {
        if let version = entry.version, !version.isEmpty { return version }
        if entry.source == "Software Update", let installed = entry.installedVersion, !installed.isEmpty {
            return installed
        }
        return "Unavailable"
    }

    private var sourceInfo: String {
        switch entry.kind {
        case .homebrew: return "Homebrew self-update from GitHub releases"
        case .macOS: return "macOS Software Update"
        case .commandLineTools: return "Apple Command Line Tools"
        case .rosetta: return "Apple Rosetta 2"
        case .other: return entry.source
        }
    }

    private var versionText: String {
        parsedVersionBuild.0
    }

    private var buildText: String? {
        parsedVersionBuild.1
    }

    private var parsedVersionBuild: (String, String?) {
        let raw = entry.installedVersion ?? ""
        if let open = raw.lastIndex(of: "("), raw.hasSuffix(")") {
            let version = String(raw[..<open]).trimmingCharacters(in: .whitespaces)
            let build = String(raw[raw.index(after: open)..<raw.index(before: raw.endIndex)])
                .trimmingCharacters(in: .whitespaces)
            if !version.isEmpty, !build.isEmpty { return (version, build) }
        }
        return (raw.isEmpty ? "—" : raw, nil)
    }

    private var lastCheckedText: String {
        guard let date = appState.systemCheckedAt else { return "Not yet checked" }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol(for: entry))
                .font(.system(size: 40))
                .foregroundStyle(UpdatestTheme.secondaryText)
                .frame(width: 70, height: 70)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(UpdatestTheme.buttonBackground))
            VStack(alignment: .leading, spacing: 8) {
                Text(entry.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(UpdatestTheme.primaryText)
                    .lineLimit(2)
                HStack(spacing: 10) {
                    if entry.canExecuteInApp, entry.version != nil {
                        updatePill
                    }
                    optionsMenu
                }
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
    }

    private var updatePill: some View {
        Button {
            Task { await appState.runSystemUpdate(entry) }
        } label: {
            Text(appState.systemActionInFlight == entry.id ? "Updating…" : "Update")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(minWidth: 84, minHeight: 28)
                .padding(.horizontal, 8)
                .background(Capsule().fill(UpdatestTheme.accent))
        }
        .buttonStyle(.plain)
        .disabled(appState.systemActionInFlight != nil)
        .help("Update Homebrew in-app")
    }

    private var optionsMenu: some View {
        Menu {
            Button("Check for Updates") { Task { await appState.loadSystemUpdates() } }
            Divider()
            if let version = entry.version, !version.isEmpty {
                Button("Skip Update") {
                    Task { await appState.addIgnore(kind: .versionSkip, target: entry.label, version: version) }
                }
                Menu("Skip Update Temporarily") {
                    Button("1 Day") {
                        Task { await appState.addIgnore(kind: .versionSkipTemporary, target: entry.label, version: version, durationSeconds: 86_400) }
                    }
                    Button("1 Week") {
                        Task { await appState.addIgnore(kind: .versionSkipTemporary, target: entry.label, version: version, durationSeconds: 7 * 86_400) }
                    }
                    Button("1 Month") {
                        Task { await appState.addIgnore(kind: .versionSkipTemporary, target: entry.label, version: version, durationSeconds: 30 * 86_400) }
                    }
                }
            }
            Button("Ignore") {
                Task { await appState.addIgnore(kind: .system, target: entry.label) }
            }
            Menu("Ignore Temporarily") {
                Button("1 Hour") {
                    Task { await appState.addIgnore(kind: .systemTemporary, target: entry.label, durationSeconds: 3600) }
                }
                Button("24 Hours") {
                    Task { await appState.addIgnore(kind: .systemTemporary, target: entry.label, durationSeconds: 86400) }
                }
                Button("7 Days") {
                    Task { await appState.addIgnore(kind: .systemTemporary, target: entry.label, durationSeconds: 604800) }
                }
            }
            Divider()
            if entry.canExecuteInApp {
                Button("Update Homebrew") { Task { await appState.runSystemUpdate(entry) } }
            }
            if entry.kind == .macOS || entry.kind == .commandLineTools {
                Button("Open Software Update Settings…") { appState.openSoftwareUpdateSettings() }
            }
            if entry.kind == .homebrew, let url = URL(string: "https://github.com/Homebrew/brew/releases") {
                Button("View Release on GitHub") { appState.openURL(url) }
            }
            Button("Copy Install Command") { appState.copySystemCommand(entry) }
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

    private func linkRow(label: String, url: URL) -> some View {
        HStack {
            Button {
                appState.openURL(url)
            } label: {
                Text(label)
                    .font(.system(size: 13))
                    .foregroundStyle(UpdatestTheme.accent)
            }
            .buttonStyle(.plain)
            Spacer()
        }
        .padding(.vertical, 10)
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
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)))
    }

    private func symbol(for entry: SystemUpdateEntry) -> String {
        if entry.title == "Safari" { return "hammer" }
        switch entry.kind {
        case .macOS: return "apple.logo"
        case .homebrew: return "mug.fill"
        case .commandLineTools: return "hammer"
        case .rosetta: return "hammer"
        case .other: return "gearshape"
        }
    }
}
