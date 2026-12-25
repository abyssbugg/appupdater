# 21 — Release Readiness (Phase 13)

**Scope:** Assessment of AppUpdater's readiness for a public release, based on code review, tests, security floor, UI honesty, and competitor benchmarks.
**Evidence:** E-011–E-020, E-028, E-033, E-035, E-037, E-039

## 1. Readiness verdict

**NOT READY for a public release in the current state.** The engine is substantial (920 tests, 80 suites green; clean architecture; strong installer safety), but there are 6 P0 issues (MAS source dead, Sparkle current→unknown, Orca false negative, no code-signature verification, EdDSA not implemented, auto-apply unwired/incomplete gate) and P0 UI honesty issues observed in the prior audit (doc leak, "all up to date" vs "not checked"). A public release claiming trustworthy updates cannot ship with these.

**Ready for:** internal/owner use with known limitations documented; continued development.

## 2. Readiness checklist

| Area | Status | Notes | Evidence |
|---|---|---|---|
| Build | Not verified this session | `build/` absent; `swift test` green | E-033, E-028 |
| Unit/integration tests | Green | 920 tests / 80 suites, 61.3 s | E-028 |
| Lint | Prior gate green | swiftlint 0 errors (AGENTS.md); not re-run this session | E-037 |
| Correctness (verdicts) | **FAIL** | MAS dead, Sparkle current unknown, Orca false negative, Parallels false positive, Brave latent, Grammarly/ExpressVPN/ByteRover/Tern unknown | E-013–E-018 |
| Security floor | **FAIL** | EdDSA not implemented; no code-signature/team-ID verification; auto-apply gate incomplete | E-019 |
| Reliability | **PARTIAL** | No overall check timeout; cask revalidation stalls; proxy not all sources | E-020 |
| UI honesty | **FAIL (verify current)** | Prior audit P0 doc leak + contradiction; settings copy contradicts behavior | E-009, E-019 |
| UI parity | Partial | Near-pixel parity on main surface; missing badge/submenu/Packages/footer/layout | E-010 |
| Auto-apply | **FAIL** | Core exists; UI unwired; gate incomplete | E-019 |
| Installer | Partial | Dry-run/refusals/backups/receipts tested; no signature/EdDSA; no relaunch | E-019 |
| Privileged helper | Partial | Protocol/gate/service in Core; no executable target | E-019 |
| Self-update | Ready | Sparkle 2.10.1, EdDSA chain proven in prior audit | E-037 |
| Distribution | Ad-hoc | Notarization abandoned; Gatekeeper caveat documented | E-037 |
| Localization | Missing | English only | E-027 |
| Crash reporting | Missing | No telemetry | E-004 |
| Documentation | Strong | AGENTS.md, CLAUDE.md, BUILD-PLAN, MACUPDATER-BREAKDOWN, RELEASE-PLUMBING, threat model, evidence | E-037 |
| Competitor risk | Opportunity | MacUpdater discontinued 2026-01-01; DB until 2026-12-31 | E-035 |

## 3. Release blockers (must fix)

1. IR-01 MAS receipt path.
2. IR-02 Sparkle current→unknown.
3. IR-03 Orca false cask match.
4. IR-04 Code-signature/team-ID verification.
5. IR-05 EdDSA verification + Sparkle SHA-256.
6. IR-06 Auto-apply UI + gate hardening.
7. IR-07/IR-08 UI honesty P0s (verify current).
8. IR-17 Check deadlines/cancellation.
9. IR-22 Installability-aware Update buttons.
10. IR-25/IR-26 Menu-bar badge/submenu + per-row source parity.

## 4. Release gates (recommended)

### Gate A — Correctness
- Golden 65-app inventory: zero false positives, zero false negatives; unknown only for no-source apps; source attribution matches expected.
- All M1 regression tests green.

### Gate B — Security
- EdDSA valid/tampered/missing fixtures; code-signature match/mismatch/ad-hoc fixtures; auto-apply gate truth table; HTTPS redirect floor; SHA-256 mismatch refusal.
- Threat-model review for any auth-touching code (CLAUDE.md §7).

### Gate C — Reliability
- Check completes within deadline with stalled network; partial results surfaced; proxy applied to all sources.
- 2 concurrent full test runs green.

### Gate D — UI honesty
- No internal doc references; summary counts match row states; settings copy matches behavior; Update buttons reflect installability; Update All confirmation; relaunch option.

### Gate E — Release engineering
- `swift build`, `swift test`, `swiftlint lint` green.
- `Scripts/make-app.sh release`; `codesign -v --strict`; `plutil -lint`; live launch + clean quit; 0 crash reports.
- CLI evidence for scan/check/install dry-run/refusals.
- Release notes document ad-hoc signing caveat and known limitations.

## 5. Recommended release sequence

1. **v0.2.0 (internal/owner):** M1 correctness + M2 security/reliability + UI honesty P0s.
2. **v0.3.0 (beta):** M3 parity (menu bar, per-row source, Packages, footer, layout, release notes, migration, policy, localization, crash reporting).
3. **v1.0 (public):** M4 differentiators (helper executable, vendor APIs, rollback UI, MAS force-update, benchmark harness, golden inventory, advanced filters) + notarization decision.

## 6. Confidence

- VERIFIED: test count, source findings, competitor status, prior audit findings.
- UNKNOWN: current build/lint state (not re-run this session); whether UI P0s were fixed after 2026-10-29.
- RECOMMENDATION: release gates above are proposed, not existing policy.

## Live UI update — 2026-12-22 (E-051, E-052)

Accessibility permission was granted after the initial pass; both apps were inspected live. Updatest now shows **10 updates available, 7 need your help** (Apps/Packages/System/Search tabs; Updatest Network source; System 1 update; "Unable to check Homebrew" warning). MacUpdater shows **70 apps, 0 updates, 0 ignored/hidden**, last scan 1 day ago, next scan in 9 minutes. This supersedes the earlier "Updatest 1 update / 68 apps snapshot" figures where they differ; the stored snapshot and prior captures remain valid historical evidence. See 02 and 03 for the full live trees.

## Addendum — 2026-12-24 (combined audit verdict; E-051, E-052, E-058–E-062)

**Verdict unchanged: NOT READY for public release.** Live three-way comparison strengthens the case: Updatest finds 10 updates (7 need help), MacUpdater 0, ours 1 false positive (Parallels) + 19 unknown + at least 8 missed updates (Hopper, magpie, Rex, Orca, ChatGPT, Claude, Ghostty, T3 Code). Two comparator defects are live (demo suffix suppression; space-labeled unparseable → latent false-update risk). Reliability gaps: no download retry/resume/progress, graceful-only quit, multi-instance first-only, unbounded check fan-out, no overall timeout, proxy not on Sparkle/Electron.

**Release blockers (updated):** IR-01 MAS, IR-02 Sparkle current, IR-03 Orca, IR-04 signature verification, IR-05 EdDSA, IR-06 auto-apply, IR-09 Parallels, IR-10 Brave, IR-16 build-only, IR-17/IR-56 timeout/fan-out, IR-51 demo, IR-52 space-labeled, IR-53 download resilience, IR-54/IR-55 quit ladder/multi-instance, IR-22 installability UI. UI P0s IR-07/IR-08 are fixed in source (verify live).

**Path to release:** M1 (T1–T8) → M2 (T9–T14) → M3 (T15–T18) → M4 (T19–T20); see `26-master-action-plan.md`.
