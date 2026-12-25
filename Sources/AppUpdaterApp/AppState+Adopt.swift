// AppState+Adopt.swift — the MAS→Homebrew ADOPTION surface, app side
// (glue-wiring completion, 2026-11-04). The engine (MASAdoptGate +
// MASAdoptCaskResolver) was built + tested in the wave-2 brew-adopt lane and
// shipped CLI-only (`install --adopt`); the 2026-10-30 trust audit flagged
// the missing app surface and the owner directed the wiring.
//
// Consent boundary UNCHANGED from the engine's contract: the decision is
// PURE DATA. An eligible decision carries the OWNER-RUN command string
// (`brew install --cask --adopt <token>`), which the class body copies to
// the pasteboard exactly like the staged-PKG command — AppUpdater NEVER
// executes brew, never installs, never touches the app bundle. Refusals
// (R1–R5: not-MAS / no-cask / ambiguous / version gates) surface verbatim
// in the detail card. T20 adds an explicit force-override toggle + destructive
// confirmation dialog in the detail card: force is never implicit, and the
// staged command still carries the override warning receipt (AppUpdater never
// executes brew).
//
// Access note (Decision14 convention): the published adopt state has
// `private(set)` setters in the class body; this extension returns data and
// the class body's ``AppState/requestAdopt(bundleID:)`` publishes it.

import Foundation
import AppUpdaterCore

extension AppState {

    /// The adopt decision for one row through an injected resolver (the
    /// engine's own seam — production passes `.store(caskIndexStore)` after
    /// ``CaskIndexStore/ensureLoaded()``; tests inject a fake). Kept as its
    /// own function so the glue stays thin and the flow stays testable
    /// without the store. Store-touching helpers live in the class body
    /// (`caskIndexStore` is private to that file).
    func adoptDecision(
        for row: AppRow, resolver: MASAdoptCaskResolver, force: Bool = false
    ) async -> MASAdoptDecision {
        await MASAdoptGate().decide(app: row.app, resolver: resolver, force: force)
    }
}
