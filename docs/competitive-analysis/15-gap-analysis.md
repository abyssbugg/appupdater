# 15 — Gap Analysis (Phase 13)

**Scope:** Prioritized gaps between AppUpdater's current state and (a) competitor parity, (b) its own locked decisions/security floor, (c) user expectations for a trustworthy updater.
**Evidence:** E-003–E-024, E-026–E-028, E-035, E-038–E-040

## 1. Gap taxonomy

| Class | Definition | Examples |
|---|---|---|
| **Correctness bugs** | Wrong verdict or missing source due to implementation defect | MAS receipt path, Sparkle current→nil, Orca cask mismatch, Parallels false positive, Brave scheme, Grammarly target/feed, ExpressVPN installer artifact, ByteRover Electron 404, Tern GitHub discovery, Muse wrong cask, Sparkle build-only |
| **Security-floor gaps** | Violates locked decision 6 or consent boundary 14 | No EdDSA verification, no code-signature/team-ID check, auto-apply unwired/incomplete gate |
| **Reliability gaps** | Hangs, timeouts, proxy inconsistency | No overall check timeout, cask revalidation stall, proxy not applied to Sparkle/Electron |
| **Parity gaps** | Competitor has, we lack | ~/Applications default, MAS source, Packages tab, menu-bar badge/submenu, source-freshness footer, layout modes, non-app software, filters/tags/ignores, release-notes webview, migration assistant, paid-upgrade policy, privileged helper executable, crash reporting, localization |
| **UX/honesty gaps** | Misleading or contradictory UI | P0 doc leak + "all up to date" vs "not checked" (prior audit), Settings… doesn't open settings, schedule copy contradicts behavior, Update… offered for uninstallable updates, no Update All confirmation, no relaunch |
| **Identity/data-model gaps** | Keying by bundleIdentifier; no signatureTeamID; no row id | Duplicate bundle IDs, rules shared, install targets first row |
| **Differentiation opportunities** | We are ahead or can leapfrog | Security panel, manual pins, signed rule packs, storefront/Setapp/iOS-on-Mac, Sparkle channel/derivation, dry-run planner, backups/retention, receipts/ledger, CLI parity, serverless, FSEvents inventory refresh, proxy subsystem, schedule depth |

## 2. Gap register (prioritized)

| ID | Gap | Class | Severity | Competitor benchmark | Fix effort | Evidence |
|---|---|---|---|---|---|---|
| G-01 | MAS receipt path wrong → MAS source dead | Correctness | P0 | Updatest appStore; MacUpdater tracks MAS | S | E-018 |
| G-02 | Sparkle current→unknown | Correctness | P0 | Updatest/MacUpdater current | S | E-013, E-019 |
| G-03 | Orca false cask match suppresses update | Correctness | P0 | Updatest reports 1.4.318 update | M | E-015 |
| G-04 | No code-signature/team-ID verification | Security | P0 | Unknown (competitors likely rely on vendor/Homebrew) | M | E-019 |
| G-05 | EdDSA verification not implemented; Sparkle detect-only | Security | P0 | Self-update only for competitors | M | E-019 |
| G-06 | Auto-apply UI unwired; gate incomplete | Security/consent | P0 | Neither competitor has auto-apply | M | E-019 |
| G-07 | Parallels false positive | Correctness | P1 | Both current | S | E-014 |
| G-08 | Brave scheme latent false negative | Correctness | P1 | Both current | S | E-017 |
| G-09 | Grammarly target artifact + feed discovery | Correctness | P1 | Updatest sparkle current | M | E-016 |
| G-10 | ExpressVPN installer artifact | Correctness | P1 | Updatest homebrew current | S | E-013 |
| G-11 | ByteRover Electron 404/variants | Correctness | P1 | Updatest electron current | S | E-013, E-020 |
| G-12 | Tern GitHub bundle-link discovery | Correctness | P1 | Updatest gitHub 1.0.1 | M | E-013 |
| G-13 | Muse wrong cask | Correctness | P1 | Updatest sparkle 18.2 | S | E-013 |
| G-14 | Sparkle build-only mismatch | Correctness | P1 | Unknown | S | E-019 |
| G-15 | No overall check timeout/cancellation | Reliability | P1 | Updatest caches; MacUpdater DB | M | E-020 |
| G-16 | Proxy not applied to Sparkle/Electron | Reliability | P1 | Unknown | S | E-019 |
| G-17 | Duplicate bundle-ID identity | Data model | P1 | Unknown | M | E-019 |
| G-18 | ~/Applications not scanned by default | Parity | P1 | Both scan | S | E-013 |
| G-19 | No relaunch after clicked install | UX | P1 | Unknown | S | E-019 |
| G-20 | Update… offered for uninstallable updates | UX/honesty | P1 | Updatest Update… works via Homebrew | S | E-019 |
| G-21 | MenuBar Settings… doesn't open settings | UX | P1 | Updatest Settings | S | E-019 |
| G-22 | Schedule depth not surfaced; copy contradicts | UX/honesty | P1 | Unknown | S | E-019 |
| G-23 | P0 UI doc leak + "all up to date" contradiction | UX/honesty | P0 (verify current) | Updatest clean states | S | E-009 |
| G-24 | No menu-bar count badge / pending submenu | Parity | P1 | Updatest has both | S | E-009 |
| G-25 | No per-row source attribution/inline Update parity | Parity | P1 | Updatest | M | E-009, E-010 |
| G-26 | No Packages tab / non-app software | Parity | P2 | Updatest Packages; MacUpdater non-app | L | E-010, E-022 |
| G-27 | No source-freshness footer | Parity | P2 | Updatest | S | E-010 |
| G-28 | No layout modes | Parity | P2 | Updatest | M | E-010 |
| G-29 | No advanced filters/temporary ignores/tags | Parity | P2 | MacUpdater 7-axis | L | E-010 |
| G-30 | No release-notes webview | Parity | P2 | MacUpdater | M | E-010 |
| G-31 | No migration assistant | Parity | P2 | MacUpdater | M | E-010 |
| G-32 | No paid/major-upgrade policy | Parity | P2 | MacUpdater | S | E-007 |
| G-33 | No per-app channel override | Parity | P2 | Unknown | M | E-019 |
| G-34 | Privileged helper no executable target | Parity/security | P2 | MacUpdater helper | L | E-019, E-004 |
| G-35 | No crash reporting | Parity | P2 | MacUpdater CrashHelper | S | E-004 |
| G-36 | No localization | Parity | P2 | MacUpdater site 9 languages | L | E-027 |
| G-37 | No icon cache | Performance | P2 | Unknown | S | E-019 |
| G-38 | No keyboard nav/context menus on rows | UX/a11y | P2 | Native SwiftUI/AppKit | M | E-019 |
| G-39 | No Update All confirmation | UX | P2 | Updatest | S | E-019 |
| G-40 | No rollback/restore UI | UX | P2 | MacUpdater docs | M | E-019 |
| G-41 | No vendor API source | Parity | P2 | Updatest api | M | E-013 |
| G-42 | No non-app system updates | Parity | P2 | Updatest snapshot | L | E-022 |
| G-43 | No telemetry/benchmark harness | Reliability | P2 | Unknown | S | E-020 |
| G-44 | No crash/install failure diagnostics export | Reliability | P2 | MacUpdater CrashHelper | S | E-004 |
| G-45 | No MAS force-update/MAS→vendor replacement UI | Parity | P2 | Unknown | L | E-019 |

## 3. Root-cause themes

1. **Silent nil returns instead of explicit outcomes.** SparkleSource returns nil for "no newer"; ElectronSource returns nil on 404; GithubSource returns nil without Sparkle feed; CaskResponse ignores object targets and installer artifacts. Each nil becomes "unknown" with no diagnostic. Fix theme: every source returns a typed outcome (claim / current / unsupported / failed) with reason.
2. **Matching relies on names, not identity.** Cask matching uses artifact name + optional `quit` bundle IDs; no team-ID/signature binding; Muse/Orca collisions. Fix theme: identity-first matching (bundle ID exact, team ID, homepage/artifact evidence), then name fallback with contradiction checks.
3. **Version comparison is generic, not vendor-aware.** Parallels hyphen-build, Brave Chromium prefix, Sparkle build-only, demo suffix. Fix theme: per-source normalization + vendor adapters + short/build separation.
4. **Security floor declared but not enforced end-to-end.** SHA-256 only; no EdDSA, no code-signature check; auto-apply gate weaker than policy. Fix theme: verification pipeline (HTTPS → SHA-256 → EdDSA when available → code-signature/team-ID → swap), gate parity with policy.
5. **Core built, UI not wired.** Auto-apply, schedule depth, helper status, brew pins exist in core/sheets but not fully surfaced; settings copy stale. Fix theme: UI wiring sprint + copy audit.
6. **Reliability under network adversity.** No overall deadline, proxy inconsistency, cask revalidation blocking. Fix theme: deadlines, cancellation, partial results, proxy everywhere, cache-first checks.
7. **Parity backlog is mostly view-layer + data.** Packages tab, badge/submenu, footer, layout modes, filters/tags, release notes, migration assistant, paid-upgrade policy, localization, crash reporting.

## 4. What "done" looks like

- Zero P0 correctness/security gaps; all 65-app inventory verdicts match or beat competitors (no false positives, no false negatives, unknown only where no public source exists).
- Check completes within a bounded deadline (e.g., ≤30 s warm, ≤60 s cold) with partial results on network failure.
- Every install path verifies HTTPS + SHA-256 + signature/team ID (and EdDSA for Sparkle); auto-apply enforces global+per-app opt-in and all safety gates; receipts are verbatim.
- UI has no honesty contradictions, no internal doc leaks; menu-bar badge/submenu; per-row source + installability; Update All confirmation; relaunch option.
- Parity features (Packages, non-app software, filters/tags/ignores, release notes, migration assistant, paid-upgrade policy, localization, crash reporting) delivered or explicitly deferred with rationale.
- Regression tests for every fixed bug; benchmark harness in CI; release gate green.

## 5. Confidence

- VERIFIED: all gap evidence from source, CLI, bundle, storage, and prior audits.
- INFERRED: effort estimates (S/M/L) and some competitor capabilities.
- UNKNOWN: competitor internals for signature verification/timeouts; current UI state.
