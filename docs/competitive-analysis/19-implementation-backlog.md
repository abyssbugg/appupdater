# 19 — Implementation Backlog (Phase 14)

**Scope:** Actionable backlog derived from the gap analysis, code review, and roadmap. No code changes made.
**Evidence:** E-003–E-024, E-026–E-028, E-035, E-038–E-040
**Machine-readable copies:** [implementation-backlog.csv](implementation-backlog.csv), [issue-register.csv](issue-register.csv).

## 1. Backlog summary

| Milestone | Items | P0 | P1 | P2 | Info |
|---|---|---|---|---|---|
| M1 Correctness | 12 | 3 | 9 | 0 | 0 |
| M2 Security + reliability | 9 | 2 | 5 | 2 | 0 |
| M3 UI honesty + parity | 12 | 1 | 4 | 7 | 0 |
| M4 Differentiators | 7 | 0 | 1 | 5 | 1 |
| **Total** | **40** | **6** | **19** | **14** | **1** |

## 2. Backlog items

| ID | Milestone | Title | Priority | Effort | Dependencies | Acceptance criteria | Evidence |
|---|---|---|---|---|---|---|---|
| BL-01 | M1 | Fix MAS receipt detection and enable MASSource | P0 | S | — | scan.json isMacAppStore=true for 5 MAS apps; check shows appStore current | E-018 |
| BL-02 | M1 | Sparkle current→current outcome | P0 | S | — | AdGuard/Codenotch/FreeMilk/VigilPC current with sparkle source | E-013,E-019 |
| BL-03 | M1 | Identity-first cask matching (Orca) | P0 | M | BL-12 | Orca update 1.4.319 via Electron/GitHub; no Plotly cask match | E-015 |
| BL-04 | M1 | Muse exact bundle-ID match; prefer Sparkle | P1 | S | BL-03 | Muse current via sparkle 18.2 | E-013 |
| BL-05 | M1 | Parallels hyphen-build normalization | P1 | S | — | Parallels current | E-014 |
| BL-06 | M1 | Brave vendor version adapter | P1 | S | — | Brave current; simulated 1.102 update detected | E-017 |
| BL-07 | M1 | Grammarly target object + feed discovery | P1 | M | — | Grammarly current via sparkle 1.219.1 | E-016 |
| BL-08 | M1 | ExpressVPN installer artifact matching | P1 | S | — | ExpressVPN current via cask 14.4.0 | E-013 |
| BL-09 | M1 | Electron feed variants + explicit failure/attribution | P1 | S | — | ByteRover current via electron or explicit reason | E-013,E-020 |
| BL-10 | M1 | GitHub bundle-link discovery | P1 | M | — | Tern current via gitHub | E-013 |
| BL-11 | M1 | Sparkle build-only comparison | P1 | S | — | Build-only update detected | E-019 |
| BL-12 | M1 | Row identity by path; duplicate bundle IDs | P1 | M | — | Two copies independent rules/install/selection | E-019 |
| BL-13 | M2 | Code-signature/team-ID verification | P0 | M | BL-12 | Mismatch refused; matching passes; fixtures | E-019 |
| BL-14 | M2 | EdDSA verification + Sparkle SHA-256 | P0 | M | — | Valid passes; tampered refused; missing unverified | E-019 |
| BL-15 | M2 | Installability-aware Update buttons | P1 | S | BL-13,BL-14 | No offered update fails at planning | E-019 |
| BL-16 | M2 | Auto-apply UI + gate hardening | P0 | M | BL-13,BL-14,BL-15 | Global+per-app OFF default; receipt view; gate checks all preconditions | E-019 |
| BL-17 | M2 | Check deadlines/cancellation/partial results | P1 | M | — | Check ≤60 s cold/≤30 s warm with partial status | E-020 |
| BL-18 | M2 | Proxy applied to all sources | P1 | S | — | Sparkle/Electron use proxy session | E-019 |
| BL-19 | M2 | Relaunch after clicked install | P1 | S | — | App relaunches after install | E-019 |
| BL-20 | M2 | Update All confirmation | P2 | S | — | Confirmation dialog shown | E-019 |
| BL-21 | M2 | Demo/trial version policy | P2 | S | — | Policy documented and tested (Hopper) | E-013 |
| BL-22 | M3 | UI honesty pass (doc leaks, all-up-to-date, copy) | P0 | S | — | Prior audit P0s closed with tests | E-009 |
| BL-23 | M3 | Menu bar badge/submenu; Settings opens sheet; schedule depth | P1 | M | — | Badge, pending submenu, single Quit, settings sheet, offline/active window surfaced | E-009,E-019 |
| BL-24 | M3 | ~/Applications default + system app classification | P1 | S | — | Inventory parity; Safari classified | E-013 |
| BL-25 | M3 | Per-row source attribution + inline Update + source links | P1 | M | BL-15 | Matches Updatest row anatomy | E-009,E-010 |
| BL-26 | M3 | Packages tab + non-app software | P2 | L | — | Brew formulae + system updates visible | E-010,E-022 |
| BL-27 | M3 | Source-freshness footer | P2 | S | — | Cask refresh + schedule chips | E-010 |
| BL-28 | M3 | Layout modes, keyboard nav/context menus, icon cache | P2 | M | — | Accessibility audit clean; icon cache | E-010,E-019 |
| BL-29 | M3 | Release notes webview + architecture badge + migration assistant | P2 | M | — | Feature matrix rows Yes | E-010 |
| BL-30 | M3 | Paid-upgrade policy + per-app channel override | P2 | M | — | Policy + channel UI | E-007,E-019 |
| BL-31 | M4 | Privileged helper executable + SMAppService wiring | P2 | L | BL-13 | Helper installs with signature gate; PKG staged-only for auto-apply | E-019,E-004 |
| BL-32 | M4 | Rollback/restore UI | P2 | M | — | Restore from backup tested | E-019 |
| BL-33 | M3 | Localization (String Catalog) | P2 | L | — | Localizable baseline | E-027 |
| BL-34 | M3 | Crash reporting + diagnostics export | P2 | S | — | Opt-in crash/install failure capture | E-004 |
| BL-35 | M4 | Advanced filters/temporary ignores/tags | P2 | L | — | MacUpdater parity | E-010 |
| BL-36 | M4 | Vendor API adapters | P2 | M | — | Ghostty/T3 Code/ego lite parity | E-013 |
| BL-37 | M4 | MAS force-update UI | P2 | L | BL-01 | MAS→vendor replacement flow tested | E-019 |
| BL-38 | M4 | Benchmark harness + CI thresholds | P2 | S | — | Baseline recorded in CI | E-020 |
| BL-39 | M4 | Golden 65-app inventory regression suite | P1 | M | BL-01..BL-12 | CI catches verdict regressions | E-013 |
| BL-40 | M4 | Positioning: maintained serverless alternative to discontinued MacUpdater | Info | S | — | README/marketing note; no code | E-035 |

## 3. Issue register (canonical)

| ID | Title | Severity | Category | Product | Evidence | Status | Recommended action | Backlog ID |
|---|---|---|---|---|---|---|---|---|
| IR-01 | MAS receipt path wrong; MAS source never runs | P0 | Correctness | AppUpdater | E-018 | Open | Check Contents/_MASReceipt/receipt with legacy fallback; fixture test | BL-01 |
| IR-02 | Sparkle current apps reported unknown (source returns nil) | P0 | Correctness | AppUpdater | E-013,E-019 | Open | Return newest admissible item; oracle classifies current/update | BL-02 |
| IR-03 | Orca false cask match suppresses real update 1.4.319 | P0 | Correctness | AppUpdater | E-015 | Open | Exact bundle-ID match; no lower-version cask suppression without contradiction | BL-03 |
| IR-04 | No code-signature/team-ID verification of downloaded app | P0 | Security | AppUpdater | E-019 | Open | Capture team ID; verify SecStaticCode before swap; refuse mismatch | BL-13 |
| IR-05 | EdDSA verification not implemented; Sparkle detect-only | P0 | Security | AppUpdater | E-019 | Open | Verify sparkle:edSignature + SUPublicEDKey; SHA-256 for Sparkle artifacts | BL-14 |
| IR-06 | Auto-apply UI unwired; gate incomplete | P0 | Security/consent | AppUpdater | E-019 | Open | Settings UI global+per-app OFF + receipt; gate checks sha256/URL kind/user-space | BL-16 |
| IR-07 | UI internal doc references leak (prior audit) | P0 | UX/honesty | AppUpdater | E-009 | Verify current | Remove engineering text; plain language; regression test | BL-22 |
| IR-08 | UI says all up to date while rows say not checked (prior audit) | P0 | UX/honesty | AppUpdater | E-009 | Verify current | Fix summary derivation; test | BL-22 |
| IR-09 | Parallels false positive (hyphen build) | P1 | Correctness | AppUpdater | E-014 | Open | Normalize cask X.Y.Z-BUILD; short/build separation | BL-05 |
| IR-10 | Brave version scheme mismatch (latent false negative) | P1 | Correctness | AppUpdater | E-017 | Open | Vendor adapter for Chromium prefix | BL-06 |
| IR-11 | Grammarly missed (target object + feed discovery) | P1 | Correctness | AppUpdater | E-016 | Open | Parse object targets; known-feed/binary scan | BL-07 |
| IR-12 | ExpressVPN cask installer artifact not matched | P1 | Correctness | AppUpdater | E-013 | Open | Recognize installer artifact app names | BL-08 |
| IR-13 | ByteRover Electron feed 404; only latest-mac.yml tried | P1 | Correctness | AppUpdater | E-013,E-020 | Open | Try arm64/universal/RELEASES.json; explicit failure/attribution | BL-09 |
| IR-14 | Tern GitHub discovery gap (Sparkle-only harvest) | P1 | Correctness | AppUpdater | E-013 | Open | Scan bundle for GitHub links | BL-10 |
| IR-15 | Muse matched to wrong cask (4.0 vs 18.2) | P1 | Correctness | AppUpdater | E-013 | Open | Exact bundle-ID match; prefer Sparkle when feed exists | BL-04 |
| IR-16 | Sparkle build-only mismatch dropped | P1 | Correctness | AppUpdater | E-019 | Open | Select by short version, build tiebreak | BL-11 |
| IR-17 | No overall check timeout; cask revalidation stalls 60–300 s | P1 | Reliability | AppUpdater | E-020 | Open | Per-source + overall deadline; cancellation; partial results | BL-17 |
| IR-18 | Proxy not applied to Sparkle/Electron sources | P1 | Reliability | AppUpdater | E-019 | Open | Inject proxy session into all sources | BL-18 |
| IR-19 | Duplicate bundle IDs collide in rules/install/selection | P1 | Data model | AppUpdater | E-019 | Open | Row ID = path; key rules/install by row | BL-12 |
| IR-20 | ~/Applications not scanned by default | P1 | Parity | AppUpdater | E-013 | Open | Add ~/Applications default root | BL-24 |
| IR-21 | No relaunch after clicked install | P1 | UX | AppUpdater | E-019 | Open | Relaunch option/default | BL-19 |
| IR-22 | Update… offered for uninstallable updates | P1 | UX/honesty | AppUpdater | E-019 | Open | canUpdateInApp from plan feasibility; disable/annotate | BL-15 |
| IR-23 | MenuBar Settings… only shows main window | P1 | UX | AppUpdater | E-019 | Open | Open settings sheet | BL-23 |
| IR-24 | Schedule depth not surfaced; copy contradicts behavior | P1 | UX/honesty | AppUpdater | E-019 | Open | Expose offline deferral/active window; fix copy | BL-23 |
| IR-25 | No menu-bar count badge / pending submenu | P1 | Parity | AppUpdater | E-009 | Open | Add badge + submenu; remove duplicate Quit | BL-23 |
| IR-26 | No per-row source attribution/inline Update parity | P1 | Parity | AppUpdater | E-009,E-010 | Open | Source label, inline Update, source links | BL-25 |
| IR-27 | No Packages tab / non-app software | P2 | Parity | AppUpdater | E-010,E-022 | Open | Brew formula index + system updates | BL-26 |
| IR-28 | No source-freshness footer | P2 | Parity | AppUpdater | E-010 | Open | Cask refresh + schedule chips | BL-27 |
| IR-29 | No layout modes (list/box) | P2 | Parity | AppUpdater | E-010 | Open | Add layout modes | BL-28 |
| IR-30 | No advanced filters/temporary ignores/tags | P2 | Parity | AppUpdater | E-010 | Open | Add filters/ignores/tags | BL-35 |
| IR-31 | No release-notes webview | P2 | Parity | AppUpdater | E-010 | Open | Add release notes webview | BL-29 |
| IR-32 | No migration assistant | P2 | Parity | AppUpdater | E-010 | Open | Add migration assistant | BL-29 |
| IR-33 | No paid/major-upgrade policy | P2 | Parity | AppUpdater | E-007 | Open | Add policy + badge | BL-30 |
| IR-34 | No per-app channel override | P2 | Parity | AppUpdater | E-019 | Open | Add channel setting | BL-30 |
| IR-35 | Privileged helper has no executable target | P2 | Parity/security | AppUpdater | E-019,E-004 | Open | Add helper target + SMAppService wiring | BL-31 |
| IR-36 | No crash reporting/diagnostics export | P2 | Parity | AppUpdater | E-004 | Open | Opt-in crash reporter + diagnostics export | BL-34 |
| IR-37 | No localization | P2 | Parity | AppUpdater | E-027 | Open | String Catalog | BL-33 |
| IR-38 | No icon cache | P2 | Performance | AppUpdater | E-019 | Open | Cache NSWorkspace icons | BL-28 |
| IR-39 | No keyboard navigation/context menus on rows | P2 | UX/a11y | AppUpdater | E-019 | Open | Add focus/keyboard/context menu | BL-28 |
| IR-40 | No Update All confirmation | P2 | UX | AppUpdater | E-019 | Open | Confirmation dialog | BL-20 |
| IR-41 | No rollback/restore UI | P2 | UX | AppUpdater | E-019 | Open | Restore from backup | BL-32 |
| IR-42 | No vendor API source | P2 | Parity | AppUpdater | E-013 | Open | Vendor API adapters | BL-36 |
| IR-43 | No MAS force-update/MAS→vendor replacement UI | P2 | Parity | AppUpdater | E-019 | Open | Wire MASAdopt flow | BL-37 |
| IR-44 | No benchmark harness/CI thresholds | P2 | Reliability | AppUpdater | E-020 | Open | CLI --benchmark + CI | BL-38 |
| IR-45 | Competitor risk: MacUpdater discontinued 2026-01-01; DB until 2026-12-31 | Info | Market | MacUpdater | E-035 | Observed | Position AppUpdater as maintained serverless alternative | BL-39 |
| IR-46 | Updatest Hopper demo update (6.7.0-demo → 6.7.0) | Info | Policy | Updatest | E-013 | Observed | Decide demo/trial policy explicitly | BL-21 |
| IR-47 | MacUpdater localization discrepancy (site 9 languages vs bundle en/Base) | Info | Parity | MacUpdater | E-027 | Observed | No action; note for parity claims | — |
| IR-48 | MacUpdater helper not installed; XPC/AppScanHelper errors in log | Info | Reliability | MacUpdater | E-006,E-031 | Observed | No action; competitor reliability note | — |
| IR-49 | Updatest ATS NSAllowsArbitraryLoads true | Info | Security | Updatest | E-003 | Observed | No action; our HTTPS-only floor is stronger | — |
| IR-50 | Updatest/MacUpdater live UI not observed this session (Accessibility) | Info | Limitation | Both | E-021 | Open | Re-run live UI audit when Accessibility granted | — |

## 4. Backlog ordering rationale

1. **M1 correctness** first: wrong verdicts and missing sources undermine trust more than missing features; most fixes are small and testable.
2. **M2 security/reliability** next: code-signature/team-ID and EdDSA verification are locked-decision obligations; auto-apply UI/gate must be complete before any auto-apply use; deadlines prevent hangs.
3. **M3 UI honesty/parity**: fix P0 honesty issues immediately (can run in parallel with M1), then menu bar, per-row source, Packages, footer, layout, release notes, migration, policy, localization, crash reporting.
4. **M4 differentiators**: helper executable, vendor APIs, rollback UI, MAS force-update, benchmark harness, golden inventory, advanced filters, positioning.

## 5. Acceptance criteria conventions

- Every item: regression test red→green; `swift build`/`swift test`/`swiftlint` green; CLI evidence for affected apps; docs updated.
- Security items: signed/unsigned/tampered fixtures; refusal reasons explicit; receipts include verification facts.
- UI items: honesty tests (no doc leaks, correct counts), accessibility audit, no regression in prior audit findings.
- Parity items: feature matrix row updated to Yes; screenshot/UI test evidence.

## 6. Confidence

- VERIFIED: all issue evidence and current test inventory.
- ESTIMATE: effort S/M/L is indicative.
- UNKNOWN: exact implementation sequencing may change after user review.

## Addendum — 2026-12-24 (BL-41…BL-50; E-053–E-062)

Added to `implementation-backlog.csv`: BL-41 comparator policy + 21-case fixtures; BL-42 DownloadManager v2 (retry/resume/progress); BL-43 quit escalation ladder + multi-instance; BL-44 bounded concurrency + deadline; BL-45 golden 65-app inventory suite; BL-46 SystemUpdateSource + System tab; BL-47 vendor API adapters + Updatest Network equivalent evaluation; BL-48 UI honesty regression tests; BL-49 comparator fixture tests; BL-50 master plan T1–T20 tracking.

Issue register now has 63 entries (IR-01…IR-63); IR-07/IR-08 marked fixed in source (2026-12-24). File:line mapping: `file-line-evidence.csv`. Master plan: `26-master-action-plan.md`.
