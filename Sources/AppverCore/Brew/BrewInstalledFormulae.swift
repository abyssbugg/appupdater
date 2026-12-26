import Foundation

/// One installed Homebrew formula as reported by `brew list --formula --versions`.
public struct InstalledFormula: Sendable, Hashable, Identifiable {
    public let name: String
    public let versions: [String]

    public var id: String { name }
    public var versionText: String { versions.joined(separator: ", ") }

    public init(name: String, versions: [String]) {
        self.name = name
        self.versions = versions
    }
}

/// Read-only result of the installed-formula probe.
public struct BrewInstalledFormulaeResult: Sendable, Hashable {
    public enum Verdict: String, Sendable, Hashable {
        case ok
        case brewMissing
        case failed
    }

    public let verdict: Verdict
    public let formulae: [InstalledFormula]
    public let stdout: String
    public let stderr: String
    public let note: String?

    public init(
        verdict: Verdict,
        formulae: [InstalledFormula],
        stdout: String,
        stderr: String,
        note: String? = nil
    ) {
        self.verdict = verdict
        self.formulae = formulae
        self.stdout = stdout
        self.stderr = stderr
        self.note = note
    }
}

/// Read-only probe for installed Homebrew formulae. Runs `brew list --formula
/// --versions` through the shared process-runner seam with the documented
/// hardening environment; never installs, upgrades, or removes anything.
public struct BrewInstalledFormulaeProbe: Sendable {
    public static let arguments = ["brew", "list", "--formula", "--versions"]

    public let runner: BrewProcessRunner

    public init(runner: BrewProcessRunner) {
        self.runner = runner
    }

    public func list() async -> BrewInstalledFormulaeResult {
        do {
            let run = try await runner.run(
                BrewProcessRunner.envLaunchPath,
                Self.arguments,
                BrewDoctorCheck.environment())
            if run.exitStatus == 127 {
                return BrewInstalledFormulaeResult(
                    verdict: .brewMissing, formulae: [], stdout: run.stdout, stderr: run.stderr,
                    note: "Homebrew was not found on PATH — installed formulae are unknown")
            }
            guard run.exitStatus == 0 else {
                return BrewInstalledFormulaeResult(
                    verdict: .failed, formulae: [], stdout: run.stdout, stderr: run.stderr,
                    note: "brew list exited \(run.exitStatus)")
            }
            return BrewInstalledFormulaeResult(
                verdict: .ok, formulae: Self.parse(run.stdout),
                stdout: run.stdout, stderr: run.stderr)
        } catch {
            return BrewInstalledFormulaeResult(
                verdict: .failed, formulae: [], stdout: "", stderr: "",
                note: "could not run brew: \(error)")
        }
    }

    /// Parses `name version [version…]` lines. Invalid lines are skipped
    /// honestly (never guessed into a formula).
    public static func parse(_ output: String) -> [InstalledFormula] {
        var byName: [String: [String]] = [:]
        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard let name = parts.first, BrewPinsParser.isValidPinName(name) else { continue }
            let rawVersions = Array(parts.dropFirst())
            guard rawVersions.allSatisfy({ $0.contains(where: \.isNumber) }) else { continue }
            var versions = byName[name] ?? []
            for version in rawVersions where !versions.contains(version) {
                versions.append(version)
            }
            byName[name] = versions
        }
        return byName.keys.sorted { $0.lowercased() < $1.lowercased() }.map {
            InstalledFormula(name: $0, versions: byName[$0] ?? [])
        }
    }
}
