// NavigationState.swift — Updatest NavigationStore parity: persist the selected
// tab, per-tab filters/sort/source/query, detail-pane visibility, and the
// selected row so a relaunch restores the same view. JSON file in the shared
// app-support directory; missing/corrupt files load defaults.

import Foundation

public struct NavigationState: Codable, Hashable, Sendable {
    public var selectedTab: String = "apps"
    public var appsCategory: String = "all"
    public var appsSort: String = "updateFirst"
    public var appsFilter: String = "all"
    public var appsQuery: String = ""
    public var packagesFilter: String = "all"
    public var packagesSort: String = "updatesFirst"
    public var packagesSource: String = "all"
    public var packagesKind: String = "all"
    public var packagesQuery: String = ""
    public var systemFilter: String = "all"
    public var systemSort: String = "updatesFirst"
    public var systemSource: String = "all"
    public var systemIgnoredOnly: Bool = false
    public var searchQuery: String = ""
    public var searchSource: String?
    public var showDetail: Bool = true
    public var selectedAppID: String?
    public var selectedPackageName: String?
    public var selectedSystemID: String?
    public var selectedSearchResultID: String?

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case selectedTab, appsCategory, appsSort, appsFilter, appsQuery
        case packagesFilter, packagesSort, packagesSource, packagesKind, packagesQuery
        case systemFilter, systemSort, systemSource, systemIgnoredOnly
        case searchQuery, searchSource, showDetail
        case selectedAppID, selectedPackageName, selectedSystemID, selectedSearchResultID
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = NavigationState()
        selectedTab = try container.decodeIfPresent(String.self, forKey: .selectedTab) ?? defaults.selectedTab
        appsCategory = try container.decodeIfPresent(String.self, forKey: .appsCategory) ?? defaults.appsCategory
        appsSort = try container.decodeIfPresent(String.self, forKey: .appsSort) ?? defaults.appsSort
        appsFilter = try container.decodeIfPresent(String.self, forKey: .appsFilter) ?? defaults.appsFilter
        appsQuery = try container.decodeIfPresent(String.self, forKey: .appsQuery) ?? defaults.appsQuery
        packagesFilter = try container.decodeIfPresent(String.self, forKey: .packagesFilter) ?? defaults.packagesFilter
        packagesSort = try container.decodeIfPresent(String.self, forKey: .packagesSort) ?? defaults.packagesSort
        packagesSource = try container.decodeIfPresent(String.self, forKey: .packagesSource) ?? defaults.packagesSource
        packagesKind = try container.decodeIfPresent(String.self, forKey: .packagesKind) ?? defaults.packagesKind
        packagesQuery = try container.decodeIfPresent(String.self, forKey: .packagesQuery) ?? defaults.packagesQuery
        systemFilter = try container.decodeIfPresent(String.self, forKey: .systemFilter) ?? defaults.systemFilter
        systemSort = try container.decodeIfPresent(String.self, forKey: .systemSort) ?? defaults.systemSort
        systemSource = try container.decodeIfPresent(String.self, forKey: .systemSource) ?? defaults.systemSource
        systemIgnoredOnly = try container.decodeIfPresent(Bool.self, forKey: .systemIgnoredOnly) ?? defaults.systemIgnoredOnly
        searchQuery = try container.decodeIfPresent(String.self, forKey: .searchQuery) ?? defaults.searchQuery
        searchSource = try container.decodeIfPresent(String.self, forKey: .searchSource)
        showDetail = try container.decodeIfPresent(Bool.self, forKey: .showDetail) ?? defaults.showDetail
        selectedAppID = try container.decodeIfPresent(String.self, forKey: .selectedAppID)
        selectedPackageName = try container.decodeIfPresent(String.self, forKey: .selectedPackageName)
        selectedSystemID = try container.decodeIfPresent(String.self, forKey: .selectedSystemID)
        selectedSearchResultID = try container.decodeIfPresent(String.self, forKey: .selectedSearchResultID)
    }
}

public struct NavigationStateStore: Sendable {
    public static let fileName = "navigation.json"
    public let fileURL: URL

    public init(directory: URL) {
        self.fileURL = directory.appendingPathComponent(Self.fileName)
    }

    public func load() -> NavigationState {
        guard let data = try? Data(contentsOf: fileURL),
              let state = try? JSONDecoder().decode(NavigationState.self, from: data) else {
            return NavigationState()
        }
        return state
    }

    public func save(_ state: NavigationState) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        let staged = directory.appendingPathComponent(
            Self.fileName + ".staging-\(UUID().uuidString)")
        try data.write(to: staged, options: .atomic)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: staged)
        } else {
            try FileManager.default.moveItem(at: staged, to: fileURL)
        }
    }
}
