import Foundation

/// Homebrew package kind.
public enum HomebrewPackageKind: String, Codable, Hashable, Sendable {
    case formula
    case cask
}

/// One installed Homebrew package with the metadata Updatest shows.
public struct HomebrewPackage: Codable, Hashable, Sendable, Identifiable {
    public var name: String
    public var kind: HomebrewPackageKind
    public var installedVersions: [String]
    public var latestVersion: String?
    public var isOutdated: Bool
    public var isPinned: Bool
    public var isIgnored: Bool
    public var isSkipped: Bool
    public var isDependency: Bool
    public var isInstalledOnRequest: Bool
    public var isOutOfSync: Bool
    public var isMissingApp: Bool
    public var isMissingReceipt: Bool
    public var isDeprecated: Bool
    public var isDisabled: Bool
    public var description: String?
    public var homepage: String?
    public var license: String?
    public var tap: String?
    public var dependencies: [String]
    public var appPaths: [String]
    public var requiresSudo: Bool
    public var hasManualInstaller: Bool
    public var downloadURL: String?
    public var downloadVersion: String?
    public var appId: String?
    public var cellarPath: String?
    public var installedDate: Date?
    public var autoUpdates: Bool?
    public var caveats: String?
    public var deprecationReason: String?
    public var disableReason: String?
    /// App bundle names recorded in the cask's INSTALL_RECEIPT.json
    /// (`uninstall_artifacts[].app`), used to match installed apps whose
    /// display name differs from the cask token.
    public var receiptAppNames: [String]
    /// Version recorded in the cask's INSTALL_RECEIPT.json (`source.version`).
    public var receiptVersion: String?

    public var id: String { kind.rawValue + "|" + name }
    public static func formattedVersion(_ raw: String) -> String {
        let parts = raw.split(separator: ",", maxSplits: 1).map(String.init)
        if parts.count == 2 { return parts[0] + " (" + parts[1] + ")" }
        return raw
    }

    public var installedVersionText: String {
        installedVersions.map(Self.formattedVersion).joined(separator: ", ")
    }

    public var latestVersionText: String? {
        latestVersion.map(Self.formattedVersion)
    }

    public var displayName: String { name }

    public init(
        name: String,
        kind: HomebrewPackageKind,
        installedVersions: [String] = [],
        latestVersion: String? = nil,
        isOutdated: Bool = false,
        isPinned: Bool = false,
        isIgnored: Bool = false,
        isSkipped: Bool = false,
        isDependency: Bool = false,
        isInstalledOnRequest: Bool = true,
        isOutOfSync: Bool = false,
        isMissingApp: Bool = false,
        isMissingReceipt: Bool = false,
        isDeprecated: Bool = false,
        isDisabled: Bool = false,
        description: String? = nil,
        homepage: String? = nil,
        license: String? = nil,
        tap: String? = nil,
        dependencies: [String] = [],
        appPaths: [String] = [],
        requiresSudo: Bool = false,
        hasManualInstaller: Bool = false,
        downloadURL: String? = nil,
        downloadVersion: String? = nil,
        appId: String? = nil,
        cellarPath: String? = nil,
        installedDate: Date? = nil,
        autoUpdates: Bool? = nil,
        caveats: String? = nil,
        deprecationReason: String? = nil,
        disableReason: String? = nil,
        receiptAppNames: [String] = [],
        receiptVersion: String? = nil
    ) {
        self.name = name
        self.kind = kind
        self.installedVersions = installedVersions
        self.latestVersion = latestVersion
        self.isOutdated = isOutdated
        self.isPinned = isPinned
        self.isIgnored = isIgnored
        self.isSkipped = isSkipped
        self.isDependency = isDependency
        self.isInstalledOnRequest = isInstalledOnRequest
        self.isOutOfSync = isOutOfSync
        self.isMissingApp = isMissingApp
        self.isMissingReceipt = isMissingReceipt
        self.isDeprecated = isDeprecated
        self.isDisabled = isDisabled
        self.description = description
        self.homepage = homepage
        self.license = license
        self.tap = tap
        self.dependencies = dependencies
        self.appPaths = appPaths
        self.requiresSudo = requiresSudo
        self.hasManualInstaller = hasManualInstaller
        self.downloadURL = downloadURL
        self.downloadVersion = downloadVersion
        self.appId = appId
        self.cellarPath = cellarPath
        self.installedDate = installedDate
        self.autoUpdates = autoUpdates
        self.caveats = caveats
        self.deprecationReason = deprecationReason
        self.disableReason = disableReason
        self.receiptAppNames = receiptAppNames
        self.receiptVersion = receiptVersion
    }

    private enum CodingKeys: String, CodingKey {
        case name, kind, installedVersions, latestVersion, isOutdated, isPinned, isIgnored
        case isSkipped, isDependency, isInstalledOnRequest, isOutOfSync, isMissingApp
        case isMissingReceipt, isDeprecated, isDisabled, description, homepage, license, tap
        case dependencies, appPaths, requiresSudo, hasManualInstaller, downloadURL
        case downloadVersion, appId, cellarPath, installedDate, autoUpdates, caveats
        case deprecationReason, disableReason, receiptAppNames, receiptVersion
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        kind = try container.decode(HomebrewPackageKind.self, forKey: .kind)
        installedVersions = try container.decode([String].self, forKey: .installedVersions)
        latestVersion = try container.decodeIfPresent(String.self, forKey: .latestVersion)
        isOutdated = try container.decode(Bool.self, forKey: .isOutdated)
        isPinned = try container.decode(Bool.self, forKey: .isPinned)
        isIgnored = try container.decode(Bool.self, forKey: .isIgnored)
        isSkipped = try container.decode(Bool.self, forKey: .isSkipped)
        isDependency = try container.decode(Bool.self, forKey: .isDependency)
        isInstalledOnRequest = try container.decode(Bool.self, forKey: .isInstalledOnRequest)
        isOutOfSync = try container.decode(Bool.self, forKey: .isOutOfSync)
        isMissingApp = try container.decode(Bool.self, forKey: .isMissingApp)
        isMissingReceipt = try container.decode(Bool.self, forKey: .isMissingReceipt)
        isDeprecated = try container.decode(Bool.self, forKey: .isDeprecated)
        isDisabled = try container.decode(Bool.self, forKey: .isDisabled)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        homepage = try container.decodeIfPresent(String.self, forKey: .homepage)
        license = try container.decodeIfPresent(String.self, forKey: .license)
        tap = try container.decodeIfPresent(String.self, forKey: .tap)
        dependencies = try container.decode([String].self, forKey: .dependencies)
        appPaths = try container.decode([String].self, forKey: .appPaths)
        requiresSudo = try container.decode(Bool.self, forKey: .requiresSudo)
        hasManualInstaller = try container.decode(Bool.self, forKey: .hasManualInstaller)
        downloadURL = try container.decodeIfPresent(String.self, forKey: .downloadURL)
        downloadVersion = try container.decodeIfPresent(String.self, forKey: .downloadVersion)
        appId = try container.decodeIfPresent(String.self, forKey: .appId)
        cellarPath = try container.decodeIfPresent(String.self, forKey: .cellarPath)
        installedDate = try container.decodeIfPresent(Date.self, forKey: .installedDate)
        autoUpdates = try container.decodeIfPresent(Bool.self, forKey: .autoUpdates)
        caveats = try container.decodeIfPresent(String.self, forKey: .caveats)
        deprecationReason = try container.decodeIfPresent(String.self, forKey: .deprecationReason)
        disableReason = try container.decodeIfPresent(String.self, forKey: .disableReason)
        receiptAppNames = try container.decodeIfPresent([String].self, forKey: .receiptAppNames) ?? []
        receiptVersion = try container.decodeIfPresent(String.self, forKey: .receiptVersion)
    }
}

/// Snapshot of installed Homebrew packages.
public struct HomebrewPackagesSnapshot: Sendable, Hashable {
    public var formulae: [HomebrewPackage]
    public var casks: [HomebrewPackage]
    public var errors: [String]

    public var all: [HomebrewPackage] { formulae + casks }
    public var outdated: [HomebrewPackage] { all.filter { $0.isOutdated } }

    public init(formulae: [HomebrewPackage] = [], casks: [HomebrewPackage] = [], errors: [String] = []) {
        self.formulae = formulae
        self.casks = casks
        self.errors = errors
    }

    /// Applies user ignore/skip records and local app-state checks to each
    /// package so the Packages filters (Ignored, Skipped, Out of Sync,
    /// Homebrew Warning) reflect real state instead of always-false flags.
    public func applying(ignoreEntries: [IgnoreEntry], now: Date = Date()) -> HomebrewPackagesSnapshot {
        func enrich(_ package: HomebrewPackage) -> HomebrewPackage {
            var result = package
            let active = ignoreEntries.filter { !$0.isExpired(at: now) && $0.target == package.name }
            result.isIgnored = active.contains { entry in
                entry.kind == .package || entry.kind == .packageTemporary
                    || entry.kind == .formula || entry.kind == .formulaTemporary
            }
            result.isSkipped = active.contains { entry in
                guard entry.kind == .versionSkip || entry.kind == .versionSkipTemporary else { return false }
                if let version = entry.version, let latest = package.latestVersion {
                    return version == latest
                }
                return true
            }
            if package.kind == .cask, !package.appPaths.isEmpty {
                let fm = FileManager.default
                var foundAny = false
                var versionMismatch = false
                for raw in package.appPaths {
                    let candidates = raw.hasPrefix("/")
                        ? [raw]
                        : ["/Applications/" + raw, NSHomeDirectory() + "/Applications/" + raw]
                    for path in candidates where fm.fileExists(atPath: path) {
                        foundAny = true
                        let infoURL = URL(fileURLWithPath: path).appendingPathComponent("Contents/Info.plist")
                        if let data = try? Data(contentsOf: infoURL),
                           let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                           let short = plist["CFBundleShortVersionString"] as? String,
                           let installed = package.installedVersions.first,
                           !short.isEmpty,
                           short != installed {
                            versionMismatch = true
                        }
                    }
                }
                result.isMissingApp = !foundAny
                result.isOutOfSync = package.isMissingReceipt || versionMismatch
                    || (package.isOutdated && package.latestVersion == nil)
            } else {
                result.isOutOfSync = package.isOutdated && package.latestVersion == nil
            }
            return result
        }
        return HomebrewPackagesSnapshot(
            formulae: formulae.map(enrich),
            casks: casks.map(enrich),
            errors: errors)
    }
}

/// One executed Homebrew command with verbatim output.
public struct HomebrewCommandResult: Sendable, Hashable {
    public var command: String
    public var exitStatus: Int32
    public var stdout: String
    public var stderr: String
    public var timedOut: Bool

    public var succeeded: Bool { exitStatus == 0 && !timedOut }
    public var output: String {
        let out = stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let err = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.isEmpty { return err }
        if err.isEmpty { return out }
        return out + "\n" + err
    }

    public init(command: String, exitStatus: Int32, stdout: String, stderr: String, timedOut: Bool = false) {
        self.command = command
        self.exitStatus = exitStatus
        self.stdout = stdout
        self.stderr = stderr
        self.timedOut = timedOut
    }
}

/// Homebrew actions the UI can execute or stage.
public enum HomebrewAction: String, Codable, CaseIterable, Sendable {
    case update
    case uninstall
    case reinstall
    case adopt
    case unadopt
    case pin
    case unpin
    case sync
    case repair
    case cleanup
    case doctor
    case updateHomebrew
    case exportBrewfile
    case selfUpdate
}

/// Service over the Homebrew CLI. Read methods parse brew JSON; mutating
/// methods execute only when explicitly called by the UI (the click is the
/// consent). Every command is also available as a preview string for staged
/// display and tests.
public struct HomebrewPackageService: Sendable {
    public let runner: BrewProcessRunner
    public let forceUpgrade: Bool

    public init(runner: BrewProcessRunner = .live(timeout: 300), forceUpgrade: Bool = false) {
        self.runner = runner
        self.forceUpgrade = forceUpgrade
    }

    // MARK: Read

    public func snapshot() async -> HomebrewPackagesSnapshot {
        var errors: [String] = []
        async let formulaeResult = infoFormulae()
        async let casksResult = infoCasks()
        let (formulae, formulaError) = await formulaeResult
        let (casks, caskError) = await casksResult
        if let formulaError { errors.append(formulaError) }
        if let caskError { errors.append(caskError) }
        let enriched = await enrichWithReceipts(casks)
        let missing = await missingReceiptCasks(existing: enriched)
        return HomebrewPackagesSnapshot(formulae: formulae, casks: enriched + missing, errors: errors)
    }

    /// Enriches casks with their INSTALL_RECEIPT.json app names and version.
    /// Receipts are Homebrew's own record of what the cask installed, so they
    /// match apps whose display name differs from the cask token.
    private func enrichWithReceipts(_ casks: [HomebrewPackage]) async -> [HomebrewPackage] {
        guard let prefix = await BrewPrefixResolver(runner: runner).resolve() else { return casks }
        let caskroom = prefix.appendingPathComponent("Caskroom", isDirectory: true)
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(
            at: caskroom, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return casks
        }
        var receipts: [String: (version: String?, appNames: [String])] = [:]
        for dir in dirs {
            let name = dir.lastPathComponent
            let receiptURL = dir.appendingPathComponent(".metadata/INSTALL_RECEIPT.json")
            guard let data = try? Data(contentsOf: receiptURL),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let version = (object["source"] as? [String: Any])?["version"] as? String
            var appNames: [String] = []
            if let artifacts = object["uninstall_artifacts"] as? [[String: Any]] {
                for artifact in artifacts {
                    if let apps = artifact["app"] as? [String] {
                        appNames.append(contentsOf: apps)
                    }
                }
            }
            receipts[name] = (version, appNames)
        }
        return casks.map { cask in
            guard let receipt = receipts[cask.name] else { return cask }
            var updated = cask
            if updated.receiptAppNames.isEmpty { updated.receiptAppNames = receipt.appNames }
            if updated.receiptVersion == nil { updated.receiptVersion = receipt.version }
            if updated.installedVersions.isEmpty, let version = receipt.version {
                updated.installedVersions = [version]
            }
            return updated
        }
    }

    /// Caskroom directories whose `.metadata/INSTALL_RECEIPT.json` is missing.
    /// Homebrew's own `brew info --cask --installed` omits these, so scan the
    /// Caskroom directly and surface them as out-of-sync casks with a Repair
    /// path (Updatest's "Homebrew receipt is missing").
    private func missingReceiptCasks(existing: [HomebrewPackage]) async -> [HomebrewPackage] {
        guard let prefix = await BrewPrefixResolver(runner: runner).resolve() else { return [] }
        let caskroom = prefix.appendingPathComponent("Caskroom", isDirectory: true)
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: caskroom, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else {
            return []
        }
        let existingNames = Set(existing.map(\.name))
        var missing: [HomebrewPackage] = []
        for dir in entries {
            let name = dir.lastPathComponent
            guard !existingNames.contains(name) else { continue }
            let receipt = dir.appendingPathComponent(".metadata/INSTALL_RECEIPT.json")
            guard !fm.fileExists(atPath: receipt.path) else { continue }
            let versionDirs = (try? fm.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            let versions = versionDirs.map(\.lastPathComponent).filter { !$0.hasPrefix(".") }
            var appPaths: [String] = []
            for versionDir in versionDirs {
                let contents = (try? fm.contentsOfDirectory(
                    at: versionDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
                for item in contents where item.pathExtension.lowercased() == "app" {
                    appPaths.append(item.path)
                }
            }
            missing.append(HomebrewPackage(
                name: name,
                kind: .cask,
                installedVersions: versions.sorted(),
                isOutOfSync: true,
                isMissingReceipt: true,
                appPaths: appPaths))
        }
        return missing.sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    public func infoFormulae() async -> ([HomebrewPackage], String?) {
        let result = await run(["info", "--json=v2", "--installed"])
        guard result.succeeded else {
            return ([], result.timedOut ? "brew info timed out" : "brew info failed: " + result.output)
        }
        guard let data = result.stdout.data(using: .utf8) else {
            return ([], "brew info returned non-UTF8 output")
        }
        do {
            let response = try Self.decoder.decode(BrewInfoResponse.self, from: data)
            let packages = (response.formulae ?? []).map(Self.package(from:))
            return (packages.sorted { $0.name.lowercased() < $1.name.lowercased() }, nil)
        } catch {
            return ([], "could not parse brew formula JSON: " + String(describing: error))
        }
    }

    public func infoCasks() async -> ([HomebrewPackage], String?) {
        let result = await run(["info", "--json=v2", "--cask", "--installed"])
        guard result.succeeded else {
            return ([], result.timedOut ? "brew cask info timed out" : "brew cask info failed: " + result.output)
        }
        guard let data = result.stdout.data(using: .utf8) else {
            return ([], "brew cask info returned non-UTF8 output")
        }
        do {
            let response = try Self.decoder.decode(BrewInfoResponse.self, from: data)
            let packages = (response.casks ?? []).map(Self.package(from:))
            return (packages.sorted { $0.name.lowercased() < $1.name.lowercased() }, nil)
        } catch {
            return ([], "could not parse brew cask JSON: " + String(describing: error))
        }
    }

    public func pins() async -> BrewPins {
        let snapshot = await snapshot()
        return BrewPins(
            formulae: Set(snapshot.formulae.filter(\.isPinned).map(\.name)),
            casks: Set(snapshot.casks.filter(\.isPinned).map(\.name)))
    }

    // MARK: Command previews (pure)

    /// One shell command that upgrades a batch of packages (Updatest's
    /// "You'll only be asked for it once" administrator-password batch).
    public func batchUpdateCommand(for packages: [HomebrewPackage]) -> String {
        let casks = packages.filter { $0.kind == .cask }.map(\.name)
        let formulae = packages.filter { $0.kind == .formula }.map(\.name)
        var parts: [String] = []
        if !casks.isEmpty {
            parts.append("brew upgrade --cask " + (forceUpgrade ? "--force " : "") + casks.joined(separator: " "))
        }
        if !formulae.isEmpty {
            parts.append("brew upgrade --formula " + (forceUpgrade ? "--force " : "") + formulae.joined(separator: " "))
        }
        return parts.joined(separator: " && ")
    }

    public func commandPreview(for action: HomebrewAction, package: HomebrewPackage? = nil) -> String {
        switch action {
        case .cleanup: return "brew cleanup --prune=all"
        case .doctor: return "brew doctor"
        case .updateHomebrew, .selfUpdate: return "brew update"
        case .exportBrewfile: return "brew bundle dump --file=- --force"
        case .update:
            guard let package else { return "brew upgrade" }
            return package.kind == .cask
                ? "brew upgrade --cask " + (forceUpgrade ? "--force " : "") + package.name
                : "brew upgrade --formula " + (forceUpgrade ? "--force " : "") + package.name
        case .uninstall:
            guard let package else { return "brew uninstall" }
            return package.kind == .cask
                ? "brew uninstall --cask " + package.name
                : "brew uninstall --formula " + package.name
        case .reinstall, .sync, .repair:
            guard let package else { return "brew reinstall" }
            return package.kind == .cask
                ? "brew reinstall --cask " + package.name
                : "brew reinstall --formula " + package.name
        case .adopt:
            guard let package else { return "brew install --cask --adopt" }
            return "brew install --cask --adopt " + package.name
        case .unadopt:
            guard let package else { return "brew uninstall --cask" }
            return "brew uninstall --cask " + package.name
        case .pin:
            guard let package else { return "brew pin" }
            return "brew pin " + package.name
        case .unpin:
            guard let package else { return "brew unpin" }
            return "brew unpin " + package.name
        }
    }

    // MARK: Execute

    public func execute(
        _ action: HomebrewAction,
        package: HomebrewPackage? = nil,
        timeout: TimeInterval = 300
    ) async -> HomebrewCommandResult {
        let command = commandPreview(for: action, package: package)
        let arguments = Self.arguments(from: command)
        var result = await run(arguments, timeout: timeout)
        result.command = command
        return result
    }

    public func run(_ arguments: [String], timeout: TimeInterval = 300) async -> HomebrewCommandResult {
        let command = "brew " + arguments.joined(separator: " ")
        do {
            let run = try await runner.run(
                BrewProcessRunner.envLaunchPath,
                ["brew"] + arguments,
                BrewDoctorCheck.environment())
            let timedOut = run.exitStatus == 124
            return HomebrewCommandResult(
                command: command,
                exitStatus: run.exitStatus,
                stdout: run.stdout,
                stderr: run.stderr,
                timedOut: timedOut)
        } catch {
            return HomebrewCommandResult(
                command: command,
                exitStatus: 127,
                stdout: "",
                stderr: String(describing: error),
                timedOut: false)
        }
    }

    public static func arguments(from command: String) -> [String] {
        var parts = command.split(separator: " ").map(String.init)
        if parts.first == "brew" { parts.removeFirst() }
        return parts
    }

    // MARK: Parsing

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private static func package(from info: BrewFormulaInfo) -> HomebrewPackage {
        let installed = info.installed ?? []
        let versions = installed.map(\.version).filter { !$0.isEmpty }
        let latest = info.versions?.stable
        let installedOnRequest = installed.contains { $0.installedOnRequest == true }
        let runtimeDeps = installed.flatMap { $0.runtimeDependencies ?? [] }.compactMap { value -> String? in
            switch value {
            case .string(let name):
                return name
            case .object(let dict):
                if case .string(let name)? = dict["full_name"] { return name }
                if case .string(let name)? = dict["name"] { return name }
                return nil
            default:
                return nil
            }
        }
        let deps = Array(Set((info.dependencies ?? []) + (info.buildDependencies ?? []) + runtimeDeps)).sorted()
        let isDependency = !installed.isEmpty && !installedOnRequest
        let installedDate = installed.compactMap(\.time).max().map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let cellar = installed.first?.sbom.flatMap { path -> String? in
            guard let range = path.range(of: "/Cellar/") else { return nil }
            return String(path[..<range.lowerBound]) + "/Cellar/" + info.name
        }
        return HomebrewPackage(
            name: info.name,
            kind: .formula,
            installedVersions: versions,
            latestVersion: latest,
            isOutdated: info.outdated ?? false,
            isPinned: info.pinned ?? false,
            isDependency: isDependency,
            isInstalledOnRequest: installedOnRequest,
            isDeprecated: info.deprecated ?? false,
            isDisabled: info.disabled ?? false,
            description: info.desc,
            homepage: info.homepage,
            license: info.license,
            tap: info.tap,
            dependencies: deps,
            requiresSudo: false,
            hasManualInstaller: false,
            cellarPath: cellar,
            installedDate: installedDate,
            deprecationReason: info.deprecationReason,
            disableReason: info.disableReason)
    }

    private static func package(from info: BrewCaskInfo) -> HomebrewPackage {
        let installed = info.installed.map { [$0] } ?? []
        let apps = appNames(from: info.artifacts)
        let hasPkg = info.artifacts?.contains { artifact in
            if case .object(let dict) = artifact { return dict["pkg"] != nil || dict["installer"] != nil }
            return false
        } ?? false
        let hasManual = info.artifacts?.contains { artifact in
            if case .object(let dict) = artifact { return dict["manual"] != nil || dict["installer"] != nil }
            return false
        } ?? false
        let deps = (info.dependsOn?.formula ?? []) + (info.dependsOn?.cask ?? [])
        let installedDate = info.installedTime.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        return HomebrewPackage(
            name: info.token,
            kind: .cask,
            installedVersions: installed,
            latestVersion: info.version,
            isOutdated: info.outdated ?? false,
            isPinned: info.pinned ?? false,
            isDependency: false,
            isInstalledOnRequest: true,
            isDeprecated: info.deprecated ?? false,
            isDisabled: info.disabled ?? false,
            description: info.desc,
            homepage: info.homepage,
            license: nil,
            tap: info.tap,
            dependencies: deps,
            appPaths: apps,
            requiresSudo: hasPkg,
            hasManualInstaller: hasManual,
            downloadURL: info.url,
            downloadVersion: info.version,
            appId: nil,
            cellarPath: nil,
            installedDate: installedDate,
            autoUpdates: info.autoUpdates,
            caveats: info.caveats,
            deprecationReason: info.deprecationReason,
            disableReason: info.disableReason)
    }

    private static func appNames(from artifacts: [BrewJSONValue]?) -> [String] {
        guard let artifacts else { return [] }
        var names: [String] = []
        for artifact in artifacts {
            guard case .object(let dict) = artifact, case .array(let values)? = dict["app"] else { continue }
            for value in values {
                if case .string(let name) = value { names.append(name) }
            }
        }
        return names
    }
}

// MARK: - Brew JSON shapes

private struct BrewInfoResponse: Decodable {
    let formulae: [BrewFormulaInfo]?
    let casks: [BrewCaskInfo]?
}

private struct BrewVersions: Decodable {
    let stable: String?
}

private struct BrewInstalled: Decodable {
    let version: String
    let sbom: String?
    let installedOnRequest: Bool?
    let runtimeDependencies: [BrewJSONValue]?
    let time: Int?
}

private struct BrewFormulaInfo: Decodable {
    let name: String
    let tap: String?
    let desc: String?
    let license: String?
    let homepage: String?
    let versions: BrewVersions?
    let installed: [BrewInstalled]?
    let pinned: Bool?
    let outdated: Bool?
    let deprecated: Bool?
    let disabled: Bool?
    let dependencies: [String]?
    let buildDependencies: [String]?
    let deprecationReason: String?
    let disableReason: String?
}

private struct BrewCaskDependsOn: Decodable {
    let formula: [String]?
    let cask: [String]?
}

private struct BrewCaskInfo: Decodable {
    let token: String
    let tap: String?
    let name: [String]?
    let desc: String?
    let homepage: String?
    let url: String?
    let version: String?
    let installed: String?
    let installedTime: Int?
    let pinned: Bool?
    let outdated: Bool?
    let deprecated: Bool?
    let disabled: Bool?
    let deprecationReason: String?
    let disableReason: String?
    let autoUpdates: Bool?
    let caveats: String?
    let artifacts: [BrewJSONValue]?
    let dependsOn: BrewCaskDependsOn?
}

/// Minimal JSON value for Homebrew's heterogeneous artifact arrays.
public enum BrewJSONValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([BrewJSONValue])
    case object([String: BrewJSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let value = try? container.decode(Bool.self) { self = .bool(value); return }
        if let value = try? container.decode(Double.self) { self = .number(value); return }
        if let value = try? container.decode(String.self) { self = .string(value); return }
        if let value = try? container.decode([BrewJSONValue].self) { self = .array(value); return }
        if let value = try? container.decode([String: BrewJSONValue].self) { self = .object(value); return }
        throw DecodingError.dataCorruptedError(in: container, debugDescription: "unsupported JSON value")
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

// MARK: - Timeout-aware live runner

public extension BrewProcessRunner {
    /// Production runner with a hard timeout. A timed-out process is
    /// terminated and reported with exitStatus 124 (the conventional timeout
    /// code) so callers can distinguish it from a normal failure.
    static func live(timeout: TimeInterval) -> BrewProcessRunner {
        BrewProcessRunner { launchPath, arguments, environment in
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<BrewProcessRun, Error>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: launchPath)
                    process.arguments = arguments
                    process.environment = environment
                    let out = Pipe()
                    let err = Pipe()
                    process.standardOutput = out
                    process.standardError = err
                    do { try process.run() } catch {
                        continuation.resume(throwing: error)
                        return
                    }
                    let lock = NSLock()
                    var didTimeout = false
                    let timer = DispatchWorkItem {
                        lock.lock()
                        if process.isRunning {
                            didTimeout = true
                            process.terminate()
                        }
                        lock.unlock()
                    }
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: timer)
                    let stdoutData = out.fileHandleForReading.readDataToEndOfFile()
                    let stderrData = err.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    timer.cancel()
                    lock.lock()
                    let timedOut = didTimeout
                    lock.unlock()
                    continuation.resume(returning: BrewProcessRun(
                        stdout: String(decoding: stdoutData, as: UTF8.self),
                        stderr: String(decoding: stderrData, as: UTF8.self),
                        exitStatus: timedOut ? 124 : process.terminationStatus))
                }
            }
        }
    }
}
