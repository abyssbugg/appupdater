// GatekeeperCheck.swift — install-time Gatekeeper pre-assessment of the staged
// app bundle (Updatest parity: isAcceptedByGatekeeper / fails_gatekeeper_check).
//
// The security panel already runs `spctl -a -vv` for display; this file makes
// the same read a PRE-SWAP gate. The policy is a no-downgrade rule:
//   • staged accepted                         → allow
//   • staged rejected, installed accepted     → REFUSE (security downgrade)
//   • staged rejected, installed rejected     → allow (both ad-hoc/unsigned)
//   • staged rejected, installed unknown      → allow with recorded note
//   • staged unknown, installed accepted      → REFUSE (cannot vouch)
//   • staged unknown, installed not accepted  → allow with recorded note
// Every outcome is recorded verbatim in the swap receipt; a probe failure is
// never silently treated as acceptance.

import Foundation

/// One Gatekeeper assessment result, carrying spctl's own labels verbatim.
public struct GatekeeperResult: Codable, Hashable, Sendable {
    public var verdict: SecReport.GatekeeperAssessment
    public var source: String?
    public var origin: String?
    public var note: String?

    public init(
        verdict: SecReport.GatekeeperAssessment,
        source: String? = nil,
        origin: String? = nil,
        note: String? = nil
    ) {
        self.verdict = verdict
        self.source = source
        self.origin = origin
        self.note = note
    }

    public var summary: String {
        var parts = [verdict.rawValue]
        if let source, !source.isEmpty { parts.append("source=\(source)") }
        if let origin, !origin.isEmpty { parts.append("origin=\(origin)") }
        if let note, !note.isEmpty { parts.append(note) }
        return parts.joined(separator: " ")
    }
}

/// Injectable Gatekeeper probe seam (tests inject a stub runner; production
/// uses `.live`). Runs `/usr/sbin/spctl -a -vv <app>` and parses the verdict
/// with the security panel's own parser so the two surfaces cannot drift.
public struct GatekeeperProbe: Sendable {
    private let runner: SecProcessRunner

    public init(runner: SecProcessRunner) {
        self.runner = runner
    }

    public static let live = GatekeeperProbe(runner: .live())

    public func assess(appURL: URL) async -> GatekeeperResult {
        let run: SecProcessRunner.Run
        do {
            run = try await runner.run(
                launchPath: SecInspector.spctlPath,
                arguments: SecInspector.gatekeeperArguments + [appURL.path])
        } catch {
            return GatekeeperResult(
                verdict: .unknown,
                note: "spctl could not be launched: \(error)")
        }
        let combined = [run.stdout, run.stderr]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let parsed = SecInspector.parseGatekeeper(
            exitStatus: run.exitStatus, combinedText: combined)
        return GatekeeperResult(
            verdict: parsed.verdict,
            source: parsed.source,
            origin: parsed.origin,
            note: parsed.unknownNote)
    }
}

/// Pure no-downgrade policy over the installed and staged assessments.
public enum GatekeeperPolicy {
    public enum Verdict: Equatable, Sendable {
        case match(detail: String)
        case mismatch(reason: String)
    }

    public static func verify(
        installed: GatekeeperResult,
        staged: GatekeeperResult
    ) -> Verdict {
        switch staged.verdict {
        case .accepted:
            return .match(detail: "Gatekeeper accepts staged app (\(staged.summary))")
        case .rejected:
            switch installed.verdict {
            case .accepted:
                return .mismatch(
                    reason: "staged app is rejected by Gatekeeper while the installed app is accepted "
                        + "(staged: \(staged.summary); installed: \(installed.summary))")
            case .rejected:
                return .match(
                    detail: "both installed and staged apps are rejected by Gatekeeper "
                        + "(ad-hoc/unsigned) — no security downgrade")
            case .unknown:
                return .match(
                    detail: "staged app is rejected by Gatekeeper; installed assessment unknown "
                        + "(\(installed.summary)) — proceeding with recorded rejection")
            }
        case .unknown:
            switch installed.verdict {
            case .accepted:
                return .mismatch(
                    reason: "Gatekeeper could not assess the staged app while the installed app is accepted "
                        + "(staged: \(staged.summary))")
            case .rejected, .unknown:
                return .match(
                    detail: "Gatekeeper assessment unavailable for staged app "
                        + "(\(staged.summary)); installed app is not Gatekeeper-accepted — proceeding with recorded unknown")
            }
        }
    }
}
