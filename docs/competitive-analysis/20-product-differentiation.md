# 20 — Product Differentiation (Phase 13)

**Scope:** Where AppUpdater can win against Updatest and the discontinued MacUpdater; positioning, differentiators, and risks.
**Evidence:** E-003–E-013, E-018–E-024, E-026–E-028, E-035, E-040

## 1. Market context

- **MacUpdater 3.5.0** is discontinued (2026-01-01), final free edition, DB server until 2026-12-31, no maintenance (E-035). Its users need a maintained alternative with comparable coverage (non-app software, filters/tags/ignores, release notes, migration assistant, privileged helper).
- **Updatest 3.1.3** is active, notarized, native SwiftUI, strong action dashboard (count badge, per-row source + Update, Update All, freshness footer, Packages tab, layout modes), broad source coverage (MAS, Homebrew, Sparkle, Electron variants, GitHub bundle links, vendor API), but minimal security transparency and no manual pins/rule packs/security panel.
- **AppUpdater** is active, serverless, security-first, with deep domain features (security panel, manual pins, signed rule packs, storefront/Setapp/iOS-on-Mac, Sparkle channel/derivation, dry-run planner, backups/retention, receipts/ledger, CLI parity, proxy subsystem, schedule depth, notifications, vendor watch, MAS adoption, brew pins, helper protocol/gate). Its current weaknesses are correctness bugs (MAS, Sparkle current, cask matching, version schemes), incomplete security floor (EdDSA, code-signature), unwired auto-apply, UI honesty issues, and parity gaps.

## 2. Differentiation pillars

### Pillar 1 — Trustworthy verdicts (fix first)
- Every source returns explicit outcome; no silent nil.
- Identity-first matching (bundle ID/team ID/homepage) eliminates Orca/Muse class errors.
- Vendor-aware version comparison eliminates Parallels/Brave class errors.
- Golden 65-app inventory suite proves no false positives/negatives.
- **Message:** "The updater that tells you the truth — and shows its evidence."

### Pillar 2 — Security you can inspect
- HTTPS-only incl. redirects; SHA-256; EdDSA for Sparkle; code-signature/team-ID verification before swap.
- Security panel (signature, Gatekeeper, receipts, artifact probes) — unique vs both competitors.
- Verbatim receipts + verified install ledger; post-install shortfall honesty (cmux case).
- Manual pins (owner attestation, no fallback) and signed rule packs — unique.
- **Message:** "Every update verified, every decision explained."

### Pillar 3 — Consent-first automation
- Click-driven default; auto-apply only with global master OFF + per-app opt-in OFF; user-space only; PKG/privileged staged only; full receipts.
- Schedule depth (catch-up, battery, offline deferral, active window) surfaced in UI.
- **Message:** "Automation that never surprises you."

### Pillar 4 — Serverless and maintained
- No owner-operated server; public sources first; self-update via Sparkle.
- MacUpdater is discontinued; AppUpdater can be the maintained serverless successor.
- **Message:** "No server, no subscription lock-in, actively maintained."

### Pillar 5 — Power-user depth
- CLI parity (scan/check/install/security/brew/proxy), dry-run plans, JSON reports.
- Storefront/Setapp/iOS-on-Mac awareness, MAS adoption, vendor watch, brew pins, proxy subsystem, notifications, welcome tour.
- **Message:** "A real engine, not just a UI."

## 3. Feature-by-feature differentiation

| Capability | AppUpdater | Updatest | MacUpdater | Differentiation |
|---|---|---|---|---|
| Security panel | Yes | No | No | **Unique** |
| Manual pins | Yes | No | No | **Unique** |
| Signed rule packs | Yes | No | No | **Unique** |
| Dry-run install plan + CLI | Yes | No | Partial (client CLI) | **Strong** |
| Backups + retention + receipts | Yes | No | Yes (docs) | **Strong** |
| Auto-apply consent gates | Core (UI pending) | No | No | **Potential unique** |
| Storefront/Setapp/iOS-on-Mac | Yes | Unknown | Unknown | **Potential unique** |
| Sparkle channel/derivation | Yes | Unknown | Unknown | **Strong** |
| Serverless | Yes | Partial | No (discontinued DB) | **Strong** |
| MAS source | Broken (fix) | Yes | Yes | Parity after fix |
| Sparkle current attribution | Broken (fix) | Yes | Yes | Parity after fix |
| Electron variants | Partial | Yes | Yes | Parity after fix |
| GitHub bundle links | No | Yes | Yes | Parity after fix |
| Packages/non-app software | Partial core | Yes | Yes | Parity needed |
| Menu-bar badge/submenu | No | Yes | Unknown | Parity needed |
| Filters/tags/ignores | Partial rules | Partial | Yes | Parity needed |
| Release notes/migration | Partial | Unknown | Yes | Parity needed |
| Localization | No | English-only | Site 9 languages | Parity needed |
| Crash reporting | No | No | Yes | Parity needed |
| Notarization | Ad-hoc | Yes | Yes | Distribution gap |

## 4. Positioning statement

**AppUpdater is the trustworthy, serverless macOS updater for people who want to know exactly what will be installed and why.** It combines Updatest's broad public-source coverage with MacUpdater's execution depth, then adds a security panel, verified installs, manual pins, signed rule packs, and consent-first automation — with no owner-operated server and no subscription dependency.

## 5. Go-to-market hooks (once P0/P1 fixed)

1. **"MacUpdater is discontinued — here is a maintained, serverless successor."** Migration assistant imports ignores/rules; non-app software + filters/tags parity.
2. **"See the evidence."** Security panel + receipts + source attribution per row.
3. **"No surprises."** Click-driven default; auto-apply opt-in with receipts; PKG/privileged staged only.
4. **"Works with your tools."** CLI + JSON reports; brew pins; proxy support; manual pins for private/vendor apps.
5. **"Honest about unknowns."** Unknown is labeled with reason, never guessed.

## 6. Risks to differentiation

| Risk | Mitigation |
|---|---|
| P0 bugs undermine "trustworthy" claim | Fix M1 before marketing |
| Security floor incomplete (EdDSA/signature) | Fix M2 before public release |
| Parity gaps (Packages, filters, migration) | Deliver M3/M4 |
| Ad-hoc signing / Gatekeeper caveat | Document clearly; consider Developer ID if distribution grows |
| Competitor copies features | Lead with security panel + manual pins + rule packs + serverless + CLI |
| Network reliability | Deadlines/caching/proxy everywhere |

## 7. Confidence

- VERIFIED: competitor features/status from bundles, storage, docs, prior UI captures.
- INFERRED: market positioning and user needs.
- UNKNOWN: competitor roadmap; Updatest/MacUpdater internals.
