import SwiftUI
import AppKit
import AppUpdaterCore
import UniformTypeIdentifiers

/// Rule Packs sheet (GAP #24 wiring, glue-wiring completion 2026-11-04):
/// import a VERIFIED rule-pack file (EdDSA against THIS app's embedded
/// SUPublicEDKey — one trust domain), list what is live, remove. A refusal
/// or a failed persistence applied ZERO rules — the error line says so
/// verbatim. The CLI's `rules-pack` verb is this sheet's command-line twin.
struct RulePacksSheet: View {
    let onClose: () -> Void
    @EnvironmentObject private var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Rule Packs").font(.title3.weight(.semibold))
                Spacer()
                Button("Close") { onClose() }
            }

            Text("""
                A rule pack is a signed file of cask aliases and per-app cask pins. \
                Signatures are verified against this app's own embedded public key; a pack that \
                fails verification applies ZERO rules. Pack aliases only ADD to the built-in \
                table (they never override it), and pack pins only apply where you have no \
                manual pin of your own.
                """)
                .font(.caption)
                .foregroundStyle(.secondary)

            if let note = appState.rulePackImportNote {
                Label(note, systemImage: "checkmark.seal.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
                    .textSelection(.enabled)
            }
            if let error = appState.rulePacksError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
            }

            if appState.rulePacks.isEmpty {
                Text("No rule packs imported.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(appState.rulePacks) { pack in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text((pack.sourceFile as NSString).lastPathComponent)
                                    .font(.callout.weight(.medium))
                                    .textSelection(.enabled)
                                Text("\(pack.caskAliases.count) alias(es), \(pack.caskTokenPins.count) pin(s) — imported \(pack.importedAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if !pack.unconsumedPayloadKeys.isEmpty {
                                    Text("unconsumed payload keys (signature-covered, not acted on): "
                                        + pack.unconsumedPayloadKeys.joined(separator: ", "))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            Button("Remove") {
                                appState.removeRulePack(sourceFile: pack.sourceFile)
                            }
                            .help("Removes this pack's rules from the live layers (the file itself is untouched)")
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(.quinary))
                    }
                }
            }

            Spacer(minLength: 0)

            HStack {
                Button("Import…") { importPack() }
                    .accessibilityLabel("Import rule pack")
                    .help("Pick a rule-pack file to verify and import")
                Spacer()
            }
        }
        .padding(18)
        .frame(minWidth: 470, minHeight: 360)
        .onAppear { appState.reloadRulePacks() }
    }

    private func importPack() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.message = "Choose a rule-pack file to verify and import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await appState.importRulePack(at: url) }
    }
}
