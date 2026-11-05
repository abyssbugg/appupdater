import SwiftUI
import AppUpdaterCore

/// Privileged Helper status sheet (glue-wiring completion 2026-11-04): the
/// fail-closed activation gate's state, honestly — consent switches verbatim,
/// the gate verdict, the dormancy note, and the exact activation checklist.
/// STRICTLY read-only (threat-model §6 invariant: no code path installs,
/// registers, or launches the helper; the live probe + registrar are
/// post-enrollment work). The consent switches are deliberately NOT toggleable
/// here while dormant — flipping consent cannot activate anything until
/// Developer ID exists, and a pre-flipped dormant switch is a forgotten state.
struct HelperStatusSheet: View {
    let onClose: () -> Void

    @State private var settings = HelperActivationSettings()
    @State private var verdict = "refused"
    @State private var refusalReason: String?
    @State private var refusalDetail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Privileged Helper").font(.title3.weight(.semibold))
                Spacer()
                Button("Close") { onClose() }
            }

            Label {
                Text("Built dormant — nothing is registered, launched, or reachable.")
                    .font(.callout.weight(.semibold))
            } icon: {
                Image(systemName: "lock.shield")
            }
            Text(HelperActivationReceipt.dormancyNote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            VStack(alignment: .leading, spacing: 6) {
                gateRow("Helper surface consent", settings.helperConsented)
                gateRow("Owner activation", settings.ownerActivated)
                gateRow("App signed with Developer ID", false, note: "not probed while dormant; the current build is development-class ('Spike0 Signing') — refused by design")
                gateRow("Helper signed with Developer ID", false, note: "not probed while dormant (no probe ships until enrollment)")
                HStack(spacing: 6) {
                    Image(systemName: verdict == "allowed" ? "checkmark.seal.fill" : "xmark.seal.fill")
                        .foregroundStyle(verdict == "allowed" ? .green : .secondary)
                    Text(verdict == "allowed"
                         ? "Activation gate: allowed (nothing activates without the separately-gated registrar)."
                         : "Activation gate: refused — \(refusalReason ?? "?")\(refusalDetail.map { " (\($0))" } ?? "")")
                        .font(.callout)
                        .textSelection(.enabled)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(.quinary))

            VStack(alignment: .leading, spacing: 4) {
                Text("To activate (when you decide to)").font(.callout.weight(.semibold))
                Text("1. Enroll in the Apple Developer Program (developer.apple.com, paid) — that is what produces Developer ID certificates; signing into Xcode with an Apple ID does not.")
                Text("2. Sign the app and the helper with Developer ID (the gate refuses development-class identities by design).")
                Text("3. Flip the two consent switches — the explicit owner activation step.")
                Text("4. The live probe + registrar wiring ships then (deliberately absent while dormant). Until all of that, PKG installs keep using the staged owner-command flow.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(minWidth: 470, minHeight: 380)
        .onAppear { evaluate() }
    }

    private func gateRow(_ title: String, _ on: Bool, note: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(on ? .green : .secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.callout)
                if let note {
                    Text(note).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// Evaluates the built gate with the persisted switches and FAIL-CLOSED
    /// facts that claim nothing (no probe ships while dormant). Same shape the
    /// CLI's `helper-status` verb reports.
    private func evaluate() {
        let dormantFacts = HelperSignatureFacts(
            certificateKind: .unrecognized,
            probeNote: "no signature probe is shipped (dormant by design per threat-model §6) — no signature was probed, so no certificate class is claimed")
        let decision = HelperActivationGate.decide(
            HelperActivationGateInput(
                appSignatureFacts: dormantFacts,
                helperSignatureFacts: dormantFacts,
                settings: settings),
            decidedAt: Date())
        switch decision {
        case .allowed:
            verdict = "allowed"
            refusalReason = nil
            refusalDetail = nil
        case .refused(let receipt):
            verdict = "refused"
            refusalReason = receipt.refusal?.reason.rawValue
            refusalDetail = receipt.refusal?.detail
        }
    }
}
