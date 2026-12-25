import Foundation

/// One user-facing action for an app row/detail pane.
public struct AppActionCommand: Codable, Hashable, Sendable, Identifiable {
    public var kind: String
    public var title: String
    public var command: String?
    public var url: URL?
    public var note: String
    public var requiresAdmin: Bool
    public var destructive: Bool

    public var id: String { kind + "|" + title }

    public init(
        kind: String,
        title: String,
        command: String? = nil,
        url: URL? = nil,
        note: String,
        requiresAdmin: Bool = false,
        destructive: Bool = false
    ) {
        self.kind = kind
        self.title = title
        self.command = command
        self.url = url
        self.note = note
        self.requiresAdmin = requiresAdmin
        self.destructive = destructive
    }
}

/// How a Mac App Store update should be handled (Updatest's two-way MAS CLI
/// behavior): run directly in Terminal (Terminal prompts for the password),
/// confirm with Run-in-Terminal/Copy-Command choices, or fall back to the
/// App Store when mas is unavailable/disabled.
public enum MASUpdateMode: Equatable, Sendable {
    case runInTerminal(command: String)
    case confirm(command: String)
    case openAppStore(id: Int)
    case unavailable
}

public enum MASUpdatePlanner {
    public static func plan(
        appStoreID: Int?,
        masPath: String?,
        showTerminalOptions: Bool,
        suppressTerminalAlert: Bool
    ) -> MASUpdateMode {
        guard let id = appStoreID else { return .unavailable }
        guard showTerminalOptions,
              let mas = masPath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !mas.isEmpty else {
            return .openAppStore(id: id)
        }
        let command = mas + " upgrade " + String(id)
        return suppressTerminalAlert ? .runInTerminal(command: command) : .confirm(command: command)
    }
}

/// Pure action/command planner for app rows (Updatest parity).
public enum AppActionPlanner {
    public static let masPaths = ["/opt/homebrew/bin/mas", "/usr/local/bin/mas"]
    public static let brewPaths = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]

    public static func masCLIPath(customPath: String? = nil) -> String? {
        if let custom = customPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty,
           FileManager.default.isExecutableFile(atPath: custom) {
            return custom
        }
        return masPaths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    public static func brewPath() -> String? {
        brewPaths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    public static func actions(
        for row: AppRow,
        caskToken: String? = nil,
        masPath: String? = nil
    ) -> [AppActionCommand] {
        var result: [AppActionCommand] = []
        let update = row.check?.resolved
        let token = caskToken ?? update?.caskToken
        if let managed = ManagedUpdaterDetector.detect(app: row.app, update: update) {
            if let url = managed.actionURL {
                result.append(AppActionCommand(
                    kind: "managed." + managed.kind.rawValue,
                    title: managed.actionTitle,
                    url: url,
                    note: managed.note))
            }
        }
        if row.updateAvailable {
            if row.app.isMacAppStore {
                if let id = update?.appStoreID {
                    if let mas = masCLIPath(customPath: masPath) {
                        result.append(AppActionCommand(
                            kind: "mas.upgrade",
                            title: "Update in Terminal (mas)",
                            command: mas + " upgrade " + String(id),
                            note: "Runs mas, the App Store command-line tool. Terminal may ask for your administrator password.",
                            requiresAdmin: true))
                    }
                    if let url = URL(string: "macappstore://apps.apple.com/app/id" + String(id)) {
                        result.append(AppActionCommand(
                            kind: "appStore.open",
                            title: "Open in App Store",
                            url: url,
                            note: "The App Store keeps this app up to date."))
                    }
                } else if let url = URL(string: "macappstore://apps.apple.com/") {
                    result.append(AppActionCommand(
                        kind: "appStore.open",
                        title: "Open in App Store",
                        url: url,
                        note: "The App Store keeps this app up to date."))
                }
            } else if let token, !token.isEmpty {
                result.append(AppActionCommand(
                    kind: "brew.upgrade",
                    title: "Update via Homebrew",
                    command: "brew upgrade --cask " + token,
                    note: "Runs Homebrew's cask upgrade. Terminal may ask for your administrator password.",
                    requiresAdmin: false))
            }
            if let url = update?.downloadURL {
                result.append(AppActionCommand(
                    kind: "download.open",
                    title: "Open Download Link",
                    url: url,
                    note: "Opens the update's download link in your browser."))
            }
            if let url = update?.releaseNotesURL {
                result.append(AppActionCommand(
                    kind: "releaseNotes.open",
                    title: "Open Release Notes",
                    url: url,
                    note: "Opens the developer's release notes."))
            }
        }
        if let token, !token.isEmpty {
            result.append(AppActionCommand(
                kind: "brew.adopt",
                title: "Adopt with Homebrew",
                command: "brew install --cask --adopt " + token,
                note: "Lets Homebrew manage this app with the cask " + token + "."))
            result.append(AppActionCommand(
                kind: "brew.sync",
                title: "Sync with Homebrew",
                command: "brew reinstall --cask " + token,
                note: "Reinstalls the current version through Homebrew to bring its record up to date."))
        }
        result.append(AppActionCommand(
            kind: "app.open",
            title: "Open App",
            url: URL(fileURLWithPath: row.app.path),
            note: "Opens the installed app."))
        result.append(AppActionCommand(
            kind: "app.reveal",
            title: "Show in Finder",
            url: URL(fileURLWithPath: row.app.path).deletingLastPathComponent(),
            note: "Reveals the app in Finder."))
        return result
    }

    public static func updateCommand(
        for row: AppRow,
        caskToken: String? = nil,
        masPath: String? = nil
    ) -> AppActionCommand? {
        let update = row.check?.resolved
        let token = caskToken ?? update?.caskToken
        if row.app.isMacAppStore {
            guard let id = update?.appStoreID else { return nil }
            if let mas = masCLIPath(customPath: masPath) {
                return AppActionCommand(
                    kind: "mas.upgrade",
                    title: "Update in Terminal (mas)",
                    command: mas + " upgrade " + String(id),
                    note: "Runs mas, the App Store command-line tool. Terminal may ask for your administrator password.",
                    requiresAdmin: true)
            }
            return nil
        }
        if let token, !token.isEmpty {
            return AppActionCommand(
                kind: "brew.upgrade",
                title: "Update via Homebrew",
                command: "brew upgrade --cask " + token,
                note: "Runs Homebrew's cask upgrade.")
        }
        if let url = update?.downloadURL {
            return AppActionCommand(
                kind: "download.open",
                title: "Open Download Link",
                url: url,
                note: "Opens the update's download link.")
        }
        return nil
    }

    public static func uninstallCommand(
        for app: InstalledApp,
        caskToken: String? = nil,
        appStoreID: Int? = nil,
        masPath: String? = nil
    ) -> AppActionCommand {
        if app.isMacAppStore, let id = appStoreID {
            let custom = masPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let mas = (!custom.isEmpty && FileManager.default.isExecutableFile(atPath: custom))
                ? custom
                : "mas"
            return AppActionCommand(
                kind: "mas.uninstall",
                title: "Uninstall in Terminal (mas)",
                command: "sudo " + mas + " uninstall " + String(id),
                note: "Removes the app through mas. Terminal asks for your administrator password.",
                requiresAdmin: true,
                destructive: true)
        }
        if let token = caskToken, !token.isEmpty {
            return AppActionCommand(
                kind: "brew.uninstall",
                title: "Uninstall via Homebrew",
                command: "brew uninstall --cask " + token,
                note: "Removes the cask and its app through Homebrew.",
                destructive: true)
        }
        return AppActionCommand(
            kind: "app.uninstall",
            title: "Uninstall in Terminal",
            command: "sudo rm -rf " + shellQuoted(app.path),
            note: "The app will be completely removed from your system. Terminal asks for your administrator password.",
            requiresAdmin: true,
            destructive: true)
    }

    public static func adoptCommand(caskToken: String, force: Bool = false) -> AppActionCommand {
        AppActionCommand(
            kind: "brew.adopt",
            title: force ? "Force Adopt with Homebrew" : "Adopt with Homebrew",
            command: force
                ? "brew install --cask --force --adopt " + caskToken
                : "brew install --cask --adopt " + caskToken,
            note: "Lets Homebrew manage this app with the cask " + caskToken + ".",
            requiresAdmin: false)
    }

    public static func unadoptCommand(caskToken: String) -> AppActionCommand {
        AppActionCommand(
            kind: "brew.unadopt",
            title: "Unadopt from Homebrew",
            command: "brew uninstall --cask " + caskToken,
            note: "Removes Homebrew's cask record. The app may be removed too; review the command before running.",
            destructive: true)
    }

    public static func syncCommand(caskToken: String) -> AppActionCommand {
        AppActionCommand(
            kind: "brew.sync",
            title: "Sync with Homebrew",
            command: "brew reinstall --cask " + caskToken,
            note: "Reinstalls the current version through Homebrew to bring its record up to date.")
    }

    public static func repairCommand(caskToken: String) -> AppActionCommand {
        AppActionCommand(
            kind: "brew.repair",
            title: "Repair Homebrew Record",
            command: "brew reinstall --cask " + caskToken,
            note: "Reinstalls the cask to restore Homebrew's missing receipt.")
    }

    public static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
