import SwiftUI
import AppKit
import AppUpdaterCore

/// Menu-bar surface: Updatest's native menu shape.
///   Updates (N) ▸ Apps / Packages / System groups (+ N more)
///   Refresh ⌘R · Open AppUpdater… ⌘U · Settings… ⌘, · Check for Updates… · Quit ⌘Q
/// While a check is running the top item becomes a disabled "Checking…".
struct MenuBarView: View {
    let showMainWindow: () -> Void
    let checkForSelfUpdate: () -> Void
    @EnvironmentObject private var appState: AppState
    @Environment(\.openSettings) private var openSettings

    private let maxGroupItems = 6

    var body: some View {
        let apps = appState.pendingAppRows.sorted {
            $0.app.name.lowercased() < $1.app.name.lowercased()
        }
        let packages = appState.menuBarPackageUpdates
        let systems = appState.pendingSystemEntries
        let total = apps.count + packages.count + systems.count

        Group {
            if appState.isChecking {
                Button("Checking…") {}
                    .disabled(true)
                Divider()
                Button("Refresh") { handle(.checkNow) }
                    .keyboardShortcut("r")
            } else {
                Menu("Updates (\(total))") {
                    if total == 0 {
                        Text(checkedCount == 0 ? "Not Checked Yet" : "No updates available")
                    } else {
                        if !apps.isEmpty {
                            Section("Apps") {
                                ForEach(Array(apps.prefix(maxGroupItems)), id: \.id) { row in
                                    Button(row.app.name) {
                                        appState.requestedSidebar = .apps
                                        appState.showDetails(bundleID: row.app.bundleIdentifier)
                                        showMainWindow()
                                    }
                                }
                                if apps.count > maxGroupItems {
                                    Button("+ \(apps.count - maxGroupItems) more") {
                                        appState.requestedSidebar = .apps
                                        showMainWindow()
                                    }
                                }
                            }
                        }
                        if !packages.isEmpty {
                            Section("Packages") {
                                ForEach(Array(packages.prefix(maxGroupItems)), id: \.id) { package in
                                    Button(package.name) {
                                        appState.requestedSidebar = .packages
                                        appState.requestedPackageID = package.id
                                        showMainWindow()
                                    }
                                }
                                if packages.count > maxGroupItems {
                                    Button("+ \(packages.count - maxGroupItems) more") {
                                        appState.requestedSidebar = .packages
                                        showMainWindow()
                                    }
                                }
                            }
                        }
                        if !systems.isEmpty {
                            Section("System") {
                                ForEach(Array(systems.prefix(maxGroupItems)), id: \.id) { entry in
                                    Button(entry.title) {
                                        appState.requestedSidebar = .system
                                        appState.requestedSystemID = entry.id
                                        showMainWindow()
                                    }
                                }
                                if systems.count > maxGroupItems {
                                    Button("+ \(systems.count - maxGroupItems) more") {
                                        appState.requestedSidebar = .system
                                        showMainWindow()
                                    }
                                }
                            }
                        }
                    }
                }
                Divider()
                Button("Refresh") { handle(.checkNow) }
                    .keyboardShortcut("r")
            }

            Divider()

            Button("Open AppUpdater…") { handle(.openMainWindow) }
                .keyboardShortcut("u")

            Divider()

            Button("Settings…") {
                openSettings()
                NSApp.activate(ignoringOtherApps: true)
            }
            .keyboardShortcut(",")
            Button("Check for Updates…") { checkForSelfUpdate() }

            Divider()

            Button("Quit") { handle(.quit) }
                .keyboardShortcut("q")
        }
        .onAppear {
            // Coordinator wiring for the notify-actions lane's opener seam:
            // this surface owns a working openWindow closure, so the "Open
            // AppUpdater" notification action can also RE-CREATE the main
            // window after the user closed it (not just activate one).
            appState.mainWindowOpener = showMainWindow
        }
    }

    // MARK: pieces

    /// Rows that actually carry check results ("No updates available" is
    /// only claimable when checks have run).
    private var checkedCount: Int {
        appState.list.rows.filter { $0.check != nil }.count
    }

    // MARK: handler map (unchanged contract)

    private func handle(_ id: MenuAction.ID) {
        switch id {
        case .checkNow:
            Task { await appState.list.refresh() }
        case .openMainWindow:
            showMainWindow()
        case .openSettings:
            openSettings()
            NSApp.activate(ignoringOtherApps: true)
        case .quit:
            NSApplication.shared.terminate(nil)
        case .installNow(let bundleID):
            Task { await appState.requestInstall(bundleID: bundleID) }
        case .viewDetails(let bundleID):
            appState.showDetails(bundleID: bundleID)
            showMainWindow()
        }
    }
}
