import Foundation

/// Update source backed by Homebrew's own installed-cask metadata
/// (`brew info --json=v2 --installed`). Updatest uses the local Homebrew
/// record for Homebrew-managed apps, so a fresh `brew outdated` result wins
/// over a stale public cask catalog cache.
public struct HomebrewInstalledSource: UpdateSource, Sendable {
    public static var kind: SourceKind { .cask }

    public let snapshot: HomebrewPackagesSnapshot

    public init(snapshot: HomebrewPackagesSnapshot) {
        self.snapshot = snapshot
    }

    public func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        guard let package = Self.match(app: app, in: snapshot) else { return nil }
        guard package.isOutdated,
              let latest = package.latestVersion?.trimmingCharacters(in: .whitespacesAndNewlines),
              !latest.isEmpty else { return nil }
        let installed = app.shortVersion?.trimmingCharacters(in: .whitespacesAndNewlines)
        let oracle = VersionOracle()
        let strictlyNewer = oracle.isUpdateAvailable(installed: installed, available: latest)
        let sameVersion = installed.map {
            AppVersion($0).isParseable && AppVersion($0).compare(to: AppVersion(latest)) == .equal
        } ?? false
        if !strictlyNewer && sameVersion { return nil }
        let mismatch = !strictlyNewer
        return UpdateInfo(
            source: .cask,
            newestShortVersion: latest,
            downloadURL: package.downloadURL.flatMap { URL(string: $0) },
            caskToken: package.name,
            isPackage: package.requiresSudo || package.hasManualInstaller,
            isOutOfSync: package.isOutOfSync,
            isVersionMismatch: mismatch ? true : nil,
            homebrewInstalledVersion: mismatch ? (package.receiptVersion ?? package.installedVersions.first) : nil,
            isDeprecated: package.isDeprecated,
            isDisabled: package.isDisabled,
            hasManualInstaller: package.hasManualInstaller,
            confidence: mismatch ? .low : .high,
            sourceDetail: mismatch ? "Homebrew installed cask record (version mismatch)" : "Homebrew installed cask record",
            caskInstallTarget: package.appPaths.first)
    }

    /// Matches an installed app to a Homebrew cask by artifact path first,
    /// then by normalized cask token / app name.
    public static func match(app: InstalledApp, in snapshot: HomebrewPackagesSnapshot) -> HomebrewPackage? {
        let appFile = URL(fileURLWithPath: app.path).lastPathComponent.lowercased()
        if let byPath = snapshot.casks.first(where: { package in
            package.appPaths.contains { URL(fileURLWithPath: $0).lastPathComponent.lowercased() == appFile }
        }) {
            return byPath
        }
        let appName = app.name.lowercased().filter { $0.isLetter || $0.isNumber }
        guard !appName.isEmpty else { return nil }
        if let byReceipt = snapshot.casks.first(where: { package in
            package.receiptAppNames.contains { raw in
                let base = raw.lowercased().hasSuffix(".app") ? String(raw.dropLast(4)) : raw
                let normalized = base.lowercased().filter { $0.isLetter || $0.isNumber }
                return !normalized.isEmpty && normalized == appName
            }
        }) {
            return byReceipt
        }
        return snapshot.casks.first { package in
            let base = package.name.lowercased().split(separator: "@").first.map(String.init) ?? package.name.lowercased()
            let normalized = base.filter { $0.isLetter || $0.isNumber }
            return !normalized.isEmpty && normalized == appName
        }
    }
}
