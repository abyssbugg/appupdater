// NavigationState persistence tests: JSON round-trip, defaults on missing or
// corrupt files, and per-tab fields surviving a fresh store instance.

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct NavigationStateTests {
    private func tempDir() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-nav-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func missingFileLoadsDefaults() {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let state = NavigationStateStore(directory: dir).load()
        #expect(state.selectedTab == "apps")
        #expect(state.appsCategory == "all")
        #expect(state.appsSort == "updateFirst")
        #expect(state.showDetail)
    }

    @Test func corruptFileLoadsDefaults() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: dir.appendingPathComponent(NavigationStateStore.fileName))
        let state = NavigationStateStore(directory: dir).load()
        #expect(state == NavigationState())
    }

    @Test func roundTripPreservesPerTabState() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = NavigationStateStore(directory: dir)
        var state = NavigationState()
        state.selectedTab = "packages"
        state.appsCategory = "updates"
        state.appsSort = "recentlyChecked"
        state.appsFilter = "pendingOnly"
        state.appsQuery = "chrome"
        state.packagesFilter = "outOfSync"
        state.packagesSort = "nameZA"
        state.packagesSource = "homebrew"
        state.packagesKind = "cask"
        state.packagesQuery = "git"
        state.systemFilter = "updatesOnly"
        state.systemSort = "nameAZ"
        state.systemSource = "gitHub"
        state.systemIgnoredOnly = true
        state.searchQuery = "arc"
        state.searchSource = "sparkle"
        state.showDetail = false
        state.selectedAppID = "com.example.app|/Applications/App.app"
        state.selectedPackageName = "git"
        state.selectedSystemID = "sys-1"
        state.selectedSearchResultID = "app:com.example.app"
        try store.save(state)

        let loaded = NavigationStateStore(directory: dir).load()
        #expect(loaded == state)
    }

    @Test func partialJSONUsesDefaultsForMissingKeys() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let partial = #"{"selectedTab":"packages","showDetail":false}"#
        try Data(partial.utf8).write(to: dir.appendingPathComponent(NavigationStateStore.fileName))
        let state = NavigationStateStore(directory: dir).load()
        #expect(state.selectedTab == "packages")
        #expect(!state.showDetail)
        #expect(state.appsCategory == "all")
        #expect(state.packagesSort == "updatesFirst")
    }

    @Test func saveOverwritesExistingFile() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = NavigationStateStore(directory: dir)
        var first = NavigationState()
        first.selectedTab = "system"
        try store.save(first)
        var second = NavigationState()
        second.selectedTab = "search"
        second.showDetail = false
        try store.save(second)
        let loaded = store.load()
        #expect(loaded.selectedTab == "search")
        #expect(!loaded.showDetail)
    }
}
