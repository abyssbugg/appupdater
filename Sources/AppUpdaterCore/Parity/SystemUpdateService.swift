import Foundation

/// Kind of system-level update shown in the System tab.
public enum SystemUpdateKind: String, Codable, Hashable, Sendable {
    case macOS
    case homebrew
    case commandLineTools
    case rosetta
    case other
}

/// One system-level update entry (macOS Software Update, Homebrew self-update,
/// Command Line Tools, Rosetta).
public struct SystemUpdateEntry: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var kind: SystemUpdateKind
    public var label: String
    public var title: String
    public var installedVersion: String?
    public var version: String?
    public var size: String?
    public var recommended: Bool?
    public var action: String?
    public var releaseNotes: String?
    public var installCommand: String
    public var canExecuteInApp: Bool
    public var source: String

    public init(
        id: String,
        kind: SystemUpdateKind,
        label: String,
        title: String,
        installedVersion: String? = nil,
        version: String? = nil,
        size: String? = nil,
        recommended: Bool? = nil,
        action: String? = nil,
        releaseNotes: String? = nil,
        installCommand: String,
        canExecuteInApp: Bool = false,
        source: String
    ) {
        self.id = id
        self.kind = kind
        self.label = label
        self.title = title
        self.installedVersion = installedVersion
        self.version = version
        self.size = size
        self.recommended = recommended
        self.action = action
        self.releaseNotes = releaseNotes
        self.installCommand = installCommand
        self.canExecuteInApp = canExecuteInApp
        self.source = source
    }
}

/// Combined System tab report.
public struct SystemUpdateSnapshot: Sendable, Hashable {
    public var entries: [SystemUpdateEntry]
    public var errors: [String]
    public var checkedAt: Date

    public init(entries: [SystemUpdateEntry] = [], errors: [String] = [], checkedAt: Date = Date()) {
        self.entries = entries
        self.errors = errors
        self.checkedAt = checkedAt
    }
}

/// System update service: macOS Software Update + Homebrew self-update +
/// Command Line Tools + Rosetta. macOS updates are staged as owner-run
/// commands (sudo softwareupdate); Homebrew self-update can run in-app.
public struct SystemUpdateService: Sendable {
    public let probe: SystemUpdateProbe
    public let runner: BrewProcessRunner
    public let session: URLSession
    public let notesService: SoftwareUpdateNotesService?
    public let now: @Sendable () -> Date

    public init(
        probe: SystemUpdateProbe = SystemUpdateProbe(),
        runner: BrewProcessRunner = .live(timeout: 120),
        session: URLSession = .shared,
        notesService: SoftwareUpdateNotesService? = nil,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.probe = probe
        self.runner = runner
        self.session = session
        self.notesService = notesService
        self.now = now
    }

    public func check() async -> SystemUpdateSnapshot {
        var entries: [SystemUpdateEntry] = []
        var errors: [String] = []
        let currentMacOS = await macOSVersionString()

        let software = await probe.list()
        var hasMacOSUpdate = false
        var hasCLTUpdate = false
        switch software.verdict {
        case .ok:
            for item in software.items {
                let kind: SystemUpdateKind = item.label.localizedCaseInsensitiveContains("command line tools")
                    ? .commandLineTools : .macOS
                if kind == .macOS { hasMacOSUpdate = true }
                if kind == .commandLineTools { hasCLTUpdate = true }
                entries.append(SystemUpdateEntry(
                    id: "macos|" + item.label,
                    kind: kind,
                    label: item.label,
                    title: item.displayTitle,
                    installedVersion: kind == .macOS ? currentMacOS : nil,
                    version: item.version,
                    size: item.size,
                    recommended: item.recommended,
                    action: item.action,
                    installCommand: "sudo softwareupdate -i " + Self.shellQuoted(item.label),
                    canExecuteInApp: false,
                    source: "Software Update"))
            }
            if let note = software.note { errors.append(note) }
        case .failed:
            errors.append(software.note ?? "softwareupdate --list failed")
        }

        if !hasMacOSUpdate {
            entries.append(SystemUpdateEntry(
                id: "macos|current",
                kind: .macOS,
                label: "macOS",
                title: Self.macOSMarketingName(currentMacOS),
                installedVersion: currentMacOS,
                version: nil,
                action: "Up to date",
                installCommand: "",
                canExecuteInApp: false,
                source: "Software Update"))
        }
        if let safari = safariEntry() {
            entries.append(safari)
        }
        if !hasCLTUpdate, let clt = await packageInfoEntry(
            kind: .commandLineTools,
            packageID: "com.apple.pkg.CLTools_Executables",
            title: "Command Line Tools for Xcode",
            command: "sudo softwareupdate -i " + Self.shellQuoted("Command Line Tools for Xcode")) {
            entries.append(clt)
        }
        if let rosetta = await packageInfoEntry(
            kind: .rosetta,
            packageID: "com.apple.pkg.RosettaUpdateAuto",
            title: "Rosetta",
            command: "softwareupdate --install-rosetta") {
            entries.append(rosetta)
        }
        if let homebrew = await homebrewSelfUpdateEntry() {
            entries.append(homebrew)
        }
        if let notesService {
            let notes = await notesService.notes(for: entries)
            for index in entries.indices {
                if let note = notes[entries[index].id] {
                    entries[index].releaseNotes = note
                }
            }
        }

        return SystemUpdateSnapshot(entries: entries, errors: errors, checkedAt: now())
    }

    private static func macOSMarketingName(_ version: String) -> String {
        let major = Int(version.split(separator: ".").first ?? "") ?? 0
        switch major {
        case 27: return "macOS Golden Gate"
        case 26: return "macOS Tahoe"
        case 15: return "macOS Sequoia"
        case 14: return "macOS Sonoma"
        default: return "macOS"
        }
    }

    public func executeHomebrewSelfUpdate() async -> HomebrewCommandResult {
        let service = HomebrewPackageService(runner: runner)
        return await service.execute(.selfUpdate)
    }

    public func openSoftwareUpdateSettingsURL() -> URL? {
        URL(string: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension")
    }

    // MARK: Homebrew self-update

    private func homebrewSelfUpdateEntry() async -> SystemUpdateEntry? {
        let versionRun: BrewProcessRun
        do {
            versionRun = try await runner.run(
                BrewProcessRunner.envLaunchPath,
                ["brew", "--version"],
                BrewDoctorCheck.environment())
        } catch {
            return nil
        }
        guard versionRun.exitStatus == 0 else { return nil }
        let installed = Self.parseBrewVersion(versionRun.stdout)
        guard !installed.isEmpty else { return nil }
        let installedFull = Self.parseBrewVersionFull(versionRun.stdout)
        let latest = await fetchLatestHomebrewVersion()
        let newer = latest.map { VersionOracle().compare($0, installed) == .greater } ?? false
        return SystemUpdateEntry(
            id: "homebrew|self",
            kind: .homebrew,
            label: "homebrew",
            title: "Homebrew",
            installedVersion: installedFull.isEmpty ? installed : installedFull,
            version: newer ? latest : nil,
            size: nil,
            recommended: newer,
            action: newer ? "brew update" : "Up to date",
            installCommand: "brew update",
            canExecuteInApp: newer,
            source: "GitHub")
    }

    private func fetchLatestHomebrewVersion() async -> String? {
        guard let url = URL(string: "https://api.github.com/repos/Homebrew/brew/releases/latest") else { return nil }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("AppUpdater/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.url?.scheme?.lowercased() == "https" else { return nil }
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let tag = object?["tag_name"] as? String ?? ""
            let cleaned = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
            return cleaned.isEmpty ? nil : cleaned
        } catch {
            return nil
        }
    }

    static func parseBrewVersion(_ output: String) -> String {
        let raw = parseBrewVersionFull(output)
        if let dash = raw.firstIndex(of: "-") {
            return String(raw[..<dash])
        }
        return raw
    }

    static func parseBrewVersionFull(_ output: String) -> String {
        let first = output.split(separator: "\n").first.map(String.init) ?? output
        let parts = first.split(separator: " ").map(String.init)
        guard parts.count >= 2, parts[0] == "Homebrew" else { return "" }
        return parts[1]
    }

    // MARK: pkgutil probes

    private func packageInfoEntry(
        kind: SystemUpdateKind,
        packageID: String,
        title: String,
        command: String
    ) async -> SystemUpdateEntry? {
        let run: BrewProcessRun
        do {
            run = try await runner.run(
                "/usr/sbin/pkgutil",
                ["--pkg-info=" + packageID],
                BrewDoctorCheck.environment())
        } catch {
            return nil
        }
        guard run.exitStatus == 0 else { return nil }
        let version = run.stdout.split(separator: "\n")
            .first { $0.lowercased().hasPrefix("version:") }
            .map { $0.dropFirst("version:".count).trimmingCharacters(in: .whitespaces) }
        return SystemUpdateEntry(
            id: kind.rawValue + "|" + packageID,
            kind: kind,
            label: packageID,
            title: title,
            installedVersion: version,
            version: nil,
            installCommand: command,
            canExecuteInApp: false,
            source: "Software Update")
    }

    private func macOSVersionString() async -> String {
        if let run = try? await runner.run("/usr/bin/sw_vers", [], BrewDoctorCheck.environment()),
           run.exitStatus == 0 {
            let lines = run.stdout.split(separator: "\n").map(String.init)
            let product = lines.first { $0.hasPrefix("ProductVersion:") }?
                .split(separator: ":", maxSplits: 1).last.map { $0.trimmingCharacters(in: .whitespaces) }
            let build = lines.first { $0.hasPrefix("BuildVersion:") }?
                .split(separator: ":", maxSplits: 1).last.map { $0.trimmingCharacters(in: .whitespaces) }
            if let product, !product.isEmpty {
                if let build, !build.isEmpty { return product + " (" + build + ")" }
                return product
            }
        }
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return String(version.majorVersion) + "." + String(version.minorVersion) + "." + String(version.patchVersion)
    }

    private func safariEntry() -> SystemUpdateEntry? {
        let url = URL(fileURLWithPath: "/Applications/Safari.app", isDirectory: true)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let plist = InfoProbe.infoDictionary(appBundleURL: url)
        let short = InfoProbe.string(for: ["CFBundleShortVersionString"], in: plist) ?? ""
        let build = InfoProbe.string(for: ["CFBundleVersion"], in: plist) ?? ""
        guard !short.isEmpty else { return nil }
        let installed = build.isEmpty || build == short ? short : short + " (" + build + ")"
        return SystemUpdateEntry(
            id: "macos|safari",
            kind: .macOS,
            label: "com.apple.Safari",
            title: "Safari",
            installedVersion: installed,
            version: nil,
            action: "Up to date",
            installCommand: "",
            canExecuteInApp: false,
            source: "Software Update")
    }

    static func shellQuoted(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
