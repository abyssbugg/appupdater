import SwiftUI
import AppKit
import AppUpdaterCore

// MARK: - Context menu

struct RowContextMenu: View {
    let row: AppRow
    @EnvironmentObject private var appState: AppState
    @State private var confirmAdopt = false
    @State private var showAddSource = false

    var body: some View {
        Group {
        if appState.canUpdate(row) {
            Button("Update") {
                if appState.isHomebrewManagedUpdate(row) {
                    Task { await appState.updateViaHomebrew(row: row) }
                } else {
                    Task { await appState.requestInstall(bundleID: row.app.bundleIdentifier) }
                }
            }
        }
        Button("Refresh") {
            Task { await appState.list.refresh() }
        }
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
        if row.isSetapp {
            Button("Ignore Setapp") {
                Task { await appState.addIgnore(kind: .setapp, target: row.app.bundleIdentifier) }
            }
            TemporaryIgnoreMenu(
                title: "Ignore Setapp Temporarily",
                kind: .setappTemporary,
                target: row.app.bundleIdentifier)
        }
        if row.isTestFlight {
            Button("Ignore TestFlight") {
                Task { await appState.addIgnore(kind: .testFlight, target: row.app.bundleIdentifier) }
            }
            TemporaryIgnoreMenu(
                title: "Ignore TestFlight Temporarily",
                kind: .testFlightTemporary,
                target: row.app.bundleIdentifier)
        }
        Divider()
        Button("Open") {
            NSWorkspace.shared.openApplication(
                at: URL(fileURLWithPath: row.app.path),
                configuration: NSWorkspace.OpenConfiguration())
        }
        Button("Show in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: row.app.path)])
        }
        Divider()
        Menu("More") {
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
            if appState.managedUpdater(for: row) != nil {
                Button("Open Managed Updater") {
                    appState.openManagedUpdater(for: row)
                }
            }
            Button("Uninstall…") {
                Task { await appState.requestUninstall(row: row) }
            }
            Button("Copy Bundle Identifier") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(row.app.bundleIdentifier, forType: .string)
            }
            Button("Copy Debug Info") {
                appState.copyDebugInfo(for: row)
            }
            Divider()
            let currentTags = appState.tags(for: row.app.bundleIdentifier)
            let allTags = appState.allTagNames()
            if !allTags.isEmpty {
                ForEach(allTags, id: \.self) { tag in
                    let hasTag = currentTags.contains { $0.lowercased() == tag }
                    Button(hasTag ? "Remove Tag: " + tag : "Add Tag: " + tag) {
                        Task {
                            if hasTag {
                                await appState.removeTag(bundleID: row.app.bundleIdentifier, tag: tag)
                            } else {
                                await appState.setTag(bundleID: row.app.bundleIdentifier, tag: tag)
                            }
                        }
                    }
                }
            }
            Button("New Tag…") {
                appState.pendingTagTarget = row.app.bundleIdentifier
            }
        }
        }
        .sheet(isPresented: $showAddSource) {
            AddSourceSheet(
                app: row.app,
                store: appState.manualSourceStore,
                onChange: { Task { await appState.refreshInventoryOnly() } })
        }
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
            Text("Homebrew has a cask for " + row.app.name
                + ". Adopting it with that cask lets Homebrew manage the app, and AppUpdater updates it through Homebrew from then on.\n\n"
                + "Adopting won't install " + row.app.name + ". Update first to get it now.\n\n"
                + "Make sure this is the cask for " + row.app.name
                + ", or adopting may fail or install a second copy.")
        }
    }
}
