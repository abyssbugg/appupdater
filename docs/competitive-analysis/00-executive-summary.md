# 00 — Executive Summary

**Analysis:** Competitive analysis of Updatest 3.1.3 and MacUpdater 3.5.0 plus full source/architecture review of AppUpdater (HEAD `2bb02f9`).
**Date:** 2026-12-22 (America/Chicago)
**Mode:** Read-only research; no AppUpdater source changes, no competitor modifications, no installs/updates/system changes.
**Evidence:** E-001–E-050 (see `22-evidence-register.md`).

## 1. Bottom line

AppUpdater has a **strong engine and a deep, differentiated feature set** — 920 tests in 80 suites green, clean dependency-free Core, security panel, manual pins, signed rule packs, dry-run planner, backups/receipts, CLI parity, serverless design — but it is **not release-ready**. Six P0 defects undermine trust: the Mac App Store source never runs (wrong receipt path), current Sparkle apps are mislabeled unknown, a false cask match hides a real Orca update, downloaded apps are not code-signature/team-ID verified, EdDSA verification is not implemented, and auto-apply is unwired with an incomplete gate. A further set of P1 correctness bugs (Parallels false positive, Brave latent false negative, Grammarly/ExpressVPN/ByteRover/Tern/Muse gaps, Sparkle build-only) and reliability issues (no overall check timeout, proxy inconsistency) are fixable in a focused 6–10 week roadmap. Updatest is the active, polished competitor; MacUpdater is discontinued (2026-01-01, DB until 2026-12-31), creating a market opening for a maintained, serverless, security-first successor.

## 2. What was analyzed

| Area | Output |
|---|---|
| Environment and repo baseline | `01-environment-inventory.md` |
| Updatest 3.1.3 | `02-updatest-analysis.md` |
| MacUpdater 3.5.0 | `03-macupdater-analysis.md` |
| Application discovery | `04-application-discovery.md` |
| Update intelligence | `05-update-intelligence.md` |
| Version comparison | `06-version-comparison.md` |
| Download management | `07-download-management.md` |
| Installation and recovery | `08-installation-and-recovery.md` |
| Performance benchmarks | `09-performance-benchmarks.md` |
| UI/UX | `10-ui-ux-analysis.md` |
| Reliability and edge cases | `11-reliability-and-edge-cases.md` |
| Own architecture | `12-own-application-architecture.md` |
| Own code review | `13-own-application-code-review.md` |
| Feature comparison | `14-feature-comparison-matrix.md`, `feature-matrix.csv` |
| Gap analysis | `15-gap-analysis.md` |
| Target architecture | `16-target-architecture.md` |
| Engineering roadmap | `17-engineering-roadmap.md` |
| Testing strategy | `18-testing-strategy.md`, `test-matrix.csv` |
| Implementation backlog | `19-implementation-backlog.md`, `implementation-backlog.csv`, `issue-register.csv` |
| Product differentiation | `20-product-differentiation.md` |
| Release readiness | `21-release-readiness.md` |
| Evidence register | `22-evidence-register.md` |
| Unknowns and limitations | `23-unknowns-and-limitations.md` |
| Benchmarks | `benchmark-results.csv` |
| Progress | `ANALYSIS_PROGRESS.md` |

## 3. Key numbers

| Metric | AppUpdater | Updatest | MacUpdater |
|---|---|---|---|
| Version | HEAD `2bb02f9` | 3.1.3 (20261215.1548) | 3.5.0 (17599) |
| Apps inventoried | 65 | 68 | 70 records |
| Current | 45 | 62 | 65 |
| Unknown / no source | 19 | 5 | 5 |
| Updates reported | 1 (Parallels — false positive) | 1 (Hopper — arguable) | 0 |
| MAS apps identified | 0 (bug) | 5+ | 5+ |
| Tests | 920 tests / 80 suites green (61.3 s) | Not applicable | Not applicable |
| Check time | 69.17 s (65 apps; network stalled) | Cached (not measured) | Scan 11–44 s (log) |
| Distribution | Ad-hoc (notarization abandoned) | Developer ID notarized | Developer ID notarized |
| Status | Active | Active | Discontinued 2026-01-01 |

## 4. Top findings

### P0 — must fix before release
1. **MAS receipt path wrong** (`Scanner.swift` checks `_MASReceipt/_MASReceipt`; real path `_MASReceipt/receipt`) → MAS source never runs; 5 apps unknown (E-018).
2. **Sparkle current→unknown** (`SparkleSource` returns nil when no newer item) → AdGuard, Codenotch, FreeMilk, VigilPC unknown (E-013, E-019).
3. **Orca false cask match** (Plotly Orca 1.3.1 suppresses Electron/GitHub 1.4.319) → real update hidden (E-015).
4. **No code-signature/team-ID verification** of downloaded app; `signatureTeamID` nil; JMSU checks bundle ID only (E-019).
5. **EdDSA verification not implemented**; Sparkle updates detect-only; UI still offers Update…/Update All (E-019).
6. **Auto-apply UI unwired; gate incomplete** (no sha256/query-hint checks; only scheduled fire runs pass) (E-019).
7. **UI honesty P0s from prior audit** (internal doc leak; "all up to date" vs "not checked") — verify current (E-009).

### P1 — correctness and reliability
- Parallels false positive (hyphen build), Brave latent false negative (Chromium prefix), Grammarly (target object + feed), ExpressVPN (installer artifact), ByteRover (Electron 404/variants), Tern (GitHub bundle links), Muse (wrong cask), Sparkle build-only, duplicate bundle IDs, no overall check timeout, proxy not applied to Sparkle/Electron, ~/Applications not scanned, no relaunch, installability-unaware UI, MenuBar Settings…, schedule depth not surfaced.

### Strengths and differentiation
- Security panel, manual pins, signed rule packs, dry-run planner + CLI, backups/retention/receipts, storefront/Setapp/iOS-on-Mac, Sparkle channel/derivation, FSEvents inventory refresh, proxy subsystem, schedule depth, notifications, vendor watch, MAS adoption, brew pins, helper protocol/gate, welcome tour.
- Serverless design and maintained status vs discontinued MacUpdater.

## 5. Competitor takeaways

- **Updatest:** best-in-class action dashboard (count badge, pending submenu, per-row source + Update, Update All, freshness footer, Packages tab, layout modes), broad source coverage (MAS, Homebrew, Sparkle, Electron variants, GitHub bundle links, vendor API), notarized. Weak on security transparency (no security panel/manual pins/rule packs).
- **MacUpdater:** deep power features (7-axis filters, temporary ignores with expiry, tags, release-date columns, release-notes webviews, migration assistant, paid-upgrade policy, non-app software, privileged helper, CrashHelper), but discontinued 2026-01-01, DB until 2026-12-31, no maintenance; bundle localization only en/Base despite 9-language website.
- **Market opening:** maintained, serverless, security-first updater with MacUpdater-style depth and Updatest-style action dashboard.

## 6. Recommended path

1. **M1 Correctness (1–2 weeks):** fix MAS, Sparkle current, Orca/Muse matching, Parallels/Brave versions, Grammarly/ExpressVPN/ByteRover/Tern, Sparkle build-only, duplicate bundle IDs; regression tests.
2. **M2 Security + reliability (1–2 weeks):** code-signature/team-ID verification, EdDSA + Sparkle SHA-256, installability-aware UI, auto-apply UI + gate hardening, check deadlines/cancellation, proxy everywhere, relaunch, Update All confirmation.
3. **M3 UI honesty + parity (2–3 weeks):** honesty pass, menu bar badge/submenu, per-row source, ~/Applications + system apps, Packages/non-app software, freshness footer, layout modes, keyboard/context menus, icon cache, schedule depth, release notes, architecture badge, migration assistant, paid-upgrade policy, channel override, localization, crash reporting.
4. **M4 Differentiators (2–3 weeks):** helper executable, vendor APIs, rollback UI, MAS force-update UI, benchmark harness, golden 65-app inventory suite, advanced filters/tags/ignores, positioning.

## 7. Release verdict

**Not ready for public release.** Ready for internal/owner use with documented limitations. Release gates: correctness (zero false positives/negatives on golden inventory), security (EdDSA + signature verification + auto-apply gate truth table), reliability (deadline + partial results + proxy), UI honesty (no leaks/contradictions), release engineering (build/test/lint/bundle/codesign/plutil/launch).

## 8. Limitations

- Live UI observation of competitors blocked (Accessibility permission denied; E-021); prior captures used.
- No installs/downloads/rollbacks performed; all runtime install behavior UNTESTED.
- Network stalled on GitHub Pages/formulae.brew.sh; check timings not a healthy baseline.
- No AppUpdater build/lint/bundle re-run this session; `swift test` green (920/80).
- No source changes made (E-050).

## Live UI update — 2026-12-22 (E-051, E-052)

Accessibility permission was granted after the initial pass; both apps were inspected live. Updatest now shows **10 updates available, 7 need your help** (Apps/Packages/System/Search tabs; Updatest Network source; System 1 update; "Unable to check Homebrew" warning). MacUpdater shows **70 apps, 0 updates, 0 ignored/hidden**, last scan 1 day ago, next scan in 9 minutes. This supersedes the earlier "Updatest 1 update / 68 apps snapshot" figures where they differ; the stored snapshot and prior captures remain valid historical evidence. See 02 and 03 for the full live trees.

## Addendum — 2026-12-24 (combined Audit A + Audit B; E-051–E-062)

**Combined verdict:** AppUpdater remains **not release-ready**, but the path is clear and small. The second audit's live findings are verified and folded in: demo-suffix suppression (Hopper 6.7.0-demo vs 6.7.0), space-labeled version parsing (AdGuard 2.21 Nightly 8 → latent false-update risk), no download retry/resume/progress, graceful-only quit (modal apps abort), multi-instance first-only, unbounded check fan-out, ~/Applications missing, and Updatest's paid Updatest Network ($1.99/mo or $12.99/yr) + System updates (gdmf/swscan) + GitHub token/ETag + Homebrew adoption. Audit A's P0s remain: MAS receipt path, Sparkle current→unknown, Orca false cask match, no code-signature/team-ID verification, EdDSA not implemented, auto-apply UI unwired. Prior UI P0s (doc leak, "all up to date" vs "not checked") are **fixed in source** (E-061).

**Live three-way score (2026-12-22/24):** Updatest 10 updates (7 need help); MacUpdater 70 apps / 0 updates; ours 1 false positive (Parallels) + 19 unknown + at least 8 missed updates (Hopper, magpie, Rex, Orca, ChatGPT, Claude, Ghostty, T3 Code). Correctness is the bottleneck, not feature breadth.

**Professional assessment:** Architecture A; Correctness D; Security floor C; Reliability C; Parity/UX B-; Release readiness NOT READY. Fix M1 correctness (T1–T8) and M2 security/reliability (T9–T14) before any public release claim; then M3 parity (T15–T18) and M4 differentiation (T19–T20). Full plan: `26-master-action-plan.md`; reconciliation: `24-combined-audit-reconciliation.md`; comparator fixtures: `25-comparator-fixture-spec.md`.
