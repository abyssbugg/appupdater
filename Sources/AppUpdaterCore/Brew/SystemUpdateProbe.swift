import Foundation

/// One macOS software update reported by `softwareupdate --list` (read-only).
public struct SystemUpdateItem: Sendable, Hashable, Identifiable {
    public let label: String
    public let title: String?
    public let version: String?
    public let size: String?
    public let recommended: Bool?
    public let action: String?

    public var id: String { label }
    public var displayTitle: String { title ?? label }

    public init(
        label: String,
        title: String? = nil,
        version: String? = nil,
        size: String? = nil,
        recommended: Bool? = nil,
        action: String? = nil
    ) {
        self.label = label
        self.title = title
        self.version = version
        self.size = size
        self.recommended = recommended
        self.action = action
    }
}

/// Read-only result of the system-update probe.
public struct SystemUpdateReport: Sendable, Hashable {
    public enum Verdict: String, Sendable, Hashable {
        case ok
        case failed
    }

    public let verdict: Verdict
    public let items: [SystemUpdateItem]
    public let stdout: String
    public let stderr: String
    public let note: String?

    public init(
        verdict: Verdict,
        items: [SystemUpdateItem],
        stdout: String,
        stderr: String,
        note: String? = nil
    ) {
        self.verdict = verdict
        self.items = items
        self.stdout = stdout
        self.stderr = stderr
        self.note = note
    }
}

/// Read-only `softwareupdate --list` probe for the System tab (T16). It only
/// reports; AppUpdater never runs `softwareupdate --install`.
public struct SystemUpdateProbe: Sendable {
    public static let launchPath = "/usr/sbin/softwareupdate"
    public static let arguments = ["--list"]

    public let runner: BrewProcessRunner

    public init(runner: BrewProcessRunner = .live()) {
        self.runner = runner
    }

    public func list() async -> SystemUpdateReport {
        do {
            let run = try await runner.run(
                Self.launchPath,
                Self.arguments,
                BrewDoctorCheck.environment())
            guard run.exitStatus == 0 else {
                return SystemUpdateReport(
                    verdict: .failed, items: [], stdout: run.stdout, stderr: run.stderr,
                    note: "softwareupdate --list exited \(run.exitStatus)")
            }
            let items = Self.parse(run.stdout)
            let note: String?
            if items.isEmpty, !run.stdout.localizedCaseInsensitiveContains("No new software available") {
                note = "softwareupdate reported no parseable update items"
            } else {
                note = nil
            }
            return SystemUpdateReport(
                verdict: .ok, items: items, stdout: run.stdout, stderr: run.stderr, note: note)
        } catch {
            return SystemUpdateReport(
                verdict: .failed, items: [], stdout: "", stderr: "",
                note: "could not run softwareupdate: \(error)")
        }
    }

    /// Parses the standard `* Label:` + `Title: …, Version: …, Size: …,
    /// Recommended: YES, Action: …` output shape.
    public static func parse(_ output: String) -> [SystemUpdateItem] {
        var items: [SystemUpdateItem] = []
        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if let label = value(after: "* Label:", in: line) ?? value(after: "Label:", in: line) {
                items.append(SystemUpdateItem(label: label))
                continue
            }
            guard let titleLine = value(after: "Title:", in: line) ?? (line.hasPrefix("Title:") ? "" : nil) else {
                continue
            }
            let fields = parseFields(line)
            let label = items.last?.label ?? fields["Title"] ?? "System update"
            let item = SystemUpdateItem(
                label: label,
                title: fields["Title"] ?? (titleLine.isEmpty ? nil : titleLine),
                version: fields["Version"],
                size: fields["Size"],
                recommended: parseBool(fields["Recommended"]),
                action: fields["Action"].flatMap { $0.isEmpty ? nil : $0 })
            if let last = items.last {
                items[items.count - 1] = SystemUpdateItem(
                    label: last.label,
                    title: item.title,
                    version: item.version,
                    size: item.size,
                    recommended: item.recommended,
                    action: item.action)
            } else {
                items.append(item)
            }
        }
        return items
    }

    private static func value(after prefix: String, in line: String) -> String? {
        guard line.hasPrefix(prefix) else { return nil }
        let value = line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : value
    }

    private static func parseFields(_ line: String) -> [String: String] {
        var fields: [String: String] = [:]
        for part in line.split(separator: ",") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            guard let colon = trimmed.firstIndex(of: ":") else { continue }
            let key = trimmed[..<colon].trimmingCharacters(in: .whitespaces)
            let value = trimmed[trimmed.index(after: colon)...]
                .trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { fields[key] = value }
        }
        return fields
    }

    private static func parseBool(_ raw: String?) -> Bool? {
        guard let raw else { return nil }
        switch raw.lowercased() {
        case "yes", "true", "1": return true
        case "no", "false", "0": return false
        default: return nil
        }
    }
}
