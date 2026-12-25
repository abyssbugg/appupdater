// EnvironmentStatus.swift — Updatest EnvironmentStatus parity: one read-only
// probe of the host environment (Homebrew, network, mas CLI, Microsoft
// AutoUpdate, default browser). Every field is a fact from a probe; a failed
// probe leaves the field nil/false with no guessed value.

import AppKit
import Foundation
import SystemConfiguration

public struct EnvironmentStatus: Codable, Hashable, Sendable {
    public var hasHomebrew: Bool
    public var hasNetwork: Bool
    public var hasMASCLI: Bool
    public var masVersion: String?
    public var masRequiresSudo: Bool
    public var masIsOutdated: Bool
    public var hasMicrosoftAutoUpdate: Bool
    public var defaultBrowserName: String?

    public init(
        hasHomebrew: Bool = false,
        hasNetwork: Bool = false,
        hasMASCLI: Bool = false,
        masVersion: String? = nil,
        masRequiresSudo: Bool = false,
        masIsOutdated: Bool = false,
        hasMicrosoftAutoUpdate: Bool = false,
        defaultBrowserName: String? = nil
    ) {
        self.hasHomebrew = hasHomebrew
        self.hasNetwork = hasNetwork
        self.hasMASCLI = hasMASCLI
        self.masVersion = masVersion
        self.masRequiresSudo = masRequiresSudo
        self.masIsOutdated = masIsOutdated
        self.hasMicrosoftAutoUpdate = hasMicrosoftAutoUpdate
        self.defaultBrowserName = defaultBrowserName
    }
}

public struct EnvironmentProbe: Sendable {
    public typealias FileExists = @Sendable (String) -> Bool
    public typealias Run = @Sendable (String, [String]) async -> String?
    public typealias NetworkReachable = @Sendable () -> Bool
    public typealias DefaultBrowser = @Sendable () async -> String?
    public typealias MicrosoftAutoUpdate = @Sendable () async -> Bool

    private let fileExists: FileExists
    private let run: Run
    private let networkReachable: NetworkReachable
    private let defaultBrowser: DefaultBrowser
    private let microsoftAutoUpdate: MicrosoftAutoUpdate
    private let brewPaths: [String]
    private let masPaths: [String]

    public init(
        fileExists: @escaping FileExists = { FileManager.default.fileExists(atPath: $0) },
        run: @escaping Run = EnvironmentProbe.liveRun,
        networkReachable: @escaping NetworkReachable = EnvironmentProbe.liveNetworkReachable,
        defaultBrowser: @escaping DefaultBrowser = EnvironmentProbe.liveDefaultBrowser,
        microsoftAutoUpdate: @escaping MicrosoftAutoUpdate = EnvironmentProbe.liveMicrosoftAutoUpdate,
        brewPaths: [String] = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"],
        masPaths: [String] = ["/opt/homebrew/bin/mas", "/usr/local/bin/mas"]
    ) {
        self.fileExists = fileExists
        self.run = run
        self.networkReachable = networkReachable
        self.defaultBrowser = defaultBrowser
        self.microsoftAutoUpdate = microsoftAutoUpdate
        self.brewPaths = brewPaths
        self.masPaths = masPaths
    }

    public static let live = EnvironmentProbe()

    public func probe(customMasPath: String? = nil) async -> EnvironmentStatus {
        let hasBrew = brewPaths.contains(where: fileExists)
        let custom = customMasPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let masPath = (!custom.isEmpty && fileExists(custom))
            ? custom
            : masPaths.first(where: fileExists)
        var version: String?
        if let masPath {
            let output = await run(masPath, ["version"])
            version = Self.parseVersion(output)
        }
        let major = version.flatMap { Int($0.split(separator: ".").first ?? "") }
        let requiresSudo = major.map { $0 >= 4 } ?? false
        let outdated = major.map { $0 < 4 } ?? false
        let hasMicrosoft = await microsoftAutoUpdate()
        let browser = await defaultBrowser()
        return EnvironmentStatus(
            hasHomebrew: hasBrew,
            hasNetwork: networkReachable(),
            hasMASCLI: masPath != nil,
            masVersion: version,
            masRequiresSudo: requiresSudo,
            masIsOutdated: outdated,
            hasMicrosoftAutoUpdate: hasMicrosoft,
            defaultBrowserName: browser)
    }

    static func parseVersion(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let firstLine = raw.split(separator: "\n", omittingEmptySubsequences: true)
            .first.map(String.init) ?? ""
        let trimmed = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        for token in trimmed.split(separator: " ") {
            let digits = token.filter { $0.isNumber || $0 == "." }
            if digits.contains(where: \.isNumber) { return digits }
        }
        return nil
    }

    public static func liveRun(_ path: String, _ arguments: [String]) async -> String? {
        let runner = SecProcessRunner.live()
        guard let run = try? await runner.run(launchPath: path, arguments: arguments),
              run.succeeded else { return nil }
        let combined = [run.stdout, run.stderr].filter { !$0.isEmpty }.joined(separator: "\n")
        return combined.isEmpty ? nil : combined
    }

    public static func liveNetworkReachable() -> Bool {
        guard let reachability = SCNetworkReachabilityCreateWithName(nil, "apple.com") else {
            return false
        }
        var flags = SCNetworkReachabilityFlags()
        guard SCNetworkReachabilityGetFlags(reachability, &flags) else { return false }
        return flags.contains(.reachable) && !flags.contains(.connectionRequired)
    }

    public static func liveDefaultBrowser() async -> String? {
        await MainActor.run {
            guard let probeURL = URL(string: "https://example.com"),
                  let appURL = NSWorkspace.shared.urlForApplication(toOpen: probeURL) else {
                return nil
            }
            let bundle = Bundle(url: appURL)
            return (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? appURL.deletingPathExtension().lastPathComponent
        }
    }

    public static func liveMicrosoftAutoUpdate() async -> Bool {
        let paths = [
            "/Applications/Microsoft AutoUpdate.app",
            NSHomeDirectory() + "/Applications/Microsoft AutoUpdate.app",
        ]
        if paths.contains(where: { FileManager.default.fileExists(atPath: $0) }) { return true }
        return await MainActor.run {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.microsoft.autoupdate2") != nil
        }
    }
}
