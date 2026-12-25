# 31 — Full-Project Audit (read-only, 2026-12-25)

> **Post-audit update (2026-12-25):** the parity branch has since advanced past `c557bd7` — the 5-file WIP noted in §2 was committed as `2ed162c` (custom mas path honored by MAS actions + environment probe), and the MAS CLI update flow now implements Updatest's two-way behavior (direct Terminal run when terminal alerts are suppressed; otherwise a Run in Terminal / Copy Command confirmation; App Store fallback). The audit's findings and recommendations otherwise stand.


**Scope:** the entire AppUpdater project, audited read-only end to end: `main` @ `2bb02f9` and the parity branch `feat/updatest-parity-closeout` @ `c557bd7` (PR #4 head), all 262 Swift files / ~73,960 LOC, the test corpus, CI, release plumbing, docs corpus, and the external toolchains (Codacy, CircleCI). Nothing was modified, built, or run beyond read-only analysis. Companion documents: [25-updatest-deep-study.md](25-updatest-deep-study.md) (§18 resolved unknowns, §19 residual list), [30-parity-closeout.md](30-parity-closeout.md) (parity branch's own evidence).

---

## 1. Executive verdict

The project is in the strongest shape of its life. The parity branch has closed **every one of the ten verified residuals** from the Updatest teardown — including the two install-time security gates (developer-signature match, staged-artifact Gatekeeper pre-assessment) — carries **1,111 @Test methods in 85 files (last full-run evidence: 1,108 tests / 104 suites green)**, holds the repo's own lint gate at **0 error-severity hits**, and Codacy grades `main` at **96/A**. The Updatest 3.1.3 feature surface is now matched in full discoverable scope, with the project structurally **ahead** of Updatest on receipts/audit, automation, security depth, and test discipline. The honest remaining risks are operational (an unreviewed 11-commit PR, Codacy gate-policy noise, dormant helper awaiting a Developer ID decision), not architectural.

## 2. Repository state

| Item | Value |
|---|---|
| `main` | `2bb02f9` — icon feature; last common baseline |
| Parity branch | `feat/updatest-parity-closeout` @ `c557bd7`, **11 commits ahead of main**, PR #4 **OPEN / MERGEABLE** |
| PR #4 delta | 208 files changed, +29,510 / −1,587 |
| External checks on PR #4 | Codacy `ACTION_REQUIRED` (characterized in §6), cubic AI reviewer `NEUTRAL`, CodeRabbit + Sourcery `SKIPPED` |
| Parity worktree | 5 files with uncommitted WIP (AppState+Parity, SettingsAdvancedView, AppActionCommands, EnvironmentStatus, ParityServicesTests) — active work-in-progress, observed and left untouched |
| CI | CircleCI `build-and-test` on `m4pro.medium` / Xcode 27.2.0, honesty contract encoded in `.circleci/config.yml` (nonzero-test-count gate, toolchain evidence, lint correctness gate) |

## 3. Architecture map (branch tip)

262 Swift files, ~73,960 LOC. `AppUpdaterCore` is the zero-UI engine; `AppUpdaterApp` the SwiftUI+AppKit shell; `appupdater-cli` the automation surface.

| Module | Files | LOC | Role |
|---|---|---|---|
| `UpdateSources/` | 17 | 5,301 | Cask (index+aliases+version quirk), Sparkle (appcast+channels), MAS (iTunes), GitHub (releases, ETag, PAT, asset digests), Electron (app-update.yml/asar + provider taxonomy), VendorAPI |
| `Installer/` | 13 | 3,969 | Planner (pure), Coordinator, Download (HTTPS floor, streaming sha256, retry/backoff/Range-resume), Checksum, Backup/Restore, Deploy, **JMSU** (atomic swap + signature + Gatekeeper pre-swap), GatekeeperCheck, MASAdopt, VerifiedInstallLedger |
| `Parity/` | 21 | 4,123 | Updatest-parity services: IgnoreStore (expiring), UpdateQueue, AppNotes, CommunityVersionSource, EnvironmentStatus, NavigationState, ReleaseNotes, SoftwareUpdateNotes, SystemUpdate, SudoTouchID, GitHubToken, LaunchAtLogin, ManagedUpdater (Adobe), HomebrewPackageService, VersionExplanation, ConsoleLogStore, Permissions, AppCategory |
| `Engine/` | 4 | 751 | Per-app multi-source check with soft-timeout, metrics, carry-over cache |
| `Scan/` | 7 | 1,892 | Scanner, InfoProbe, ScanLocations, FeedDerivation, CodeSignature (probe + verifier) |
| `Versioning/` | 3 | 527 | VersionOracle (precedence, strictly-greater gate, token comparator) |
| `Schedule/` | 4 | 1,332 | ScheduleEngine, policy/store, rules, tags |
| `AutoApply/` | 3 | 722 | Consent gate (pure, LOCKED decision 14), outcome receipts |
| `Networking/` | 3 | 1,470 | Proxy (HTTP/HTTPS/SOCKS/PAC), system proxy monitor |
| `PrivilegedHelper/` | 3 | 1,092 | Dormant helper + fail-closed activation gate (Developer-ID class required) |
| `Storefront/` | 3 | 998 | MAS/Setapp/iOS-app-on-Mac classification |
| `VendorWatch/` | 2 | 542 | Vendor-installer staging + post-install rescan |
| `SecurityPanel/` | 2 | 678 | codesign/spctl display surface |
| `Candidates/`, `Rules/`, `Migration/`, `Notifications/`, `Model/`, `Manual/`, `Terminal/`, `Benchmark/`, `UI/` | 18 | ~4,500 | Candidate filter, rule/tag packs, settings-migration envelope, notifications, models, manual pins, terminal handoff, benchmark harness, menu data |
| `AppUpdaterApp/` (+43 Views) | 63 | ~16,600 | State orchestrators (AppState + 10 extensions), Updatest-style UI (sidebar/tabs/detail/settings/welcome), UpdateQueue, Sparkle self-update, seam router |
| `appupdater-cli/` | 2 | 1,540 | Verbs: scan, check, install (--apply/--dry-run), security, rules-pack, helper-status, brew-pins/doctor/index, diagnostics, benchmark, backups, restore |

## 4. The install chain (audited, step by step)

Planner (pure; HTTPS-intent + digest-required) → Download (fail-fast preflight, redirect-level HTTPS enforcement, streaming sha256, Content-Length cross-check, zip PK magic, dmg `koly` trailer, retry/backoff/Range-resume) → CandidateFilter (arch/installer-bundle drops) → Coordinator (download → verify → backup → quit-ladder → swap) → **JMSU swap**: bundle-identity equality → **STEP 2a code-signature identity match** (`CodeSignatureVerifier.verify`: tampered-staged refused even with matching team; unsigned→signed and signed→unsigned refused; unsigned→unsigned allowed and recorded) → **STEP 2a-bis Gatekeeper pre-assessment** (`GatekeeperPolicy.verify`: no-downgrade matrix — staged-rejected/installed-accepted refuses; staged-unknown/installed-accepted refuses; probe failure never silently accepted) → unquarantine → atomic swap → relaunch → post-scan → receipt. Every gate is seam-injected and unit-tested with stub runners; refusals precede any disk mutation.

## 5. Updatest parity reconciliation @ `c557bd7`

All ten items from the teardown residual list ([25 §19](25-updatest-deep-study.md)), verified one-by-one in the branch tip:

1. **Install-time developer-signature match** — ✅ `CodeSignatureVerifier` (landed in `f749915`; my §19 initial miss — the verifier lives in `Scan/`, not `Installer/`; wired as swap STEP 2a).
2. **Gatekeeper pre-assessment of the staged artifact** — ✅ `GatekeeperCheck.swift` + `GatekeeperPolicy` no-downgrade matrix, wired as swap STEP 2a-bis, `GatekeeperCheckTests` (148 lines).
3. **GitHub asset digests** — ✅ `GithubSource` consumes the API `sha256:` digest (page-first path mirroring Updatest).
4. **Artifact magic validation** — ✅ zip PK, pkg `xar!`, dmg `koly` trailer (`Download.swift` + `InstallCoordinator`, `DMGMagicTests`).
5. **phasedRolloutInterval + installationType** — ✅ `AppcastParser` fields + `SparkleSource` display.
6. **Soft-timeout feed checks** — ✅ `fetchWithSoftTimeout` in `UpdateCheckEngine` (slow source = recorded failure, batch continues).
7. **Electron provider taxonomy** — ✅ `ElectronYaml` (generic/github/s3/spaces/keygen/snapStore/squirrelServer/custom) + `ElectronProviderTests`.
8. **Environment probes** — ✅ `EnvironmentStatus` (hasMicrosoftAutoUpdate, defaultBrowserName, mas depth) + tests.
9. **Per-app/per-source telemetry** — ✅ `UpdateCheckMetrics` (SourceTiming, AppCheckTiming, slowest attribution) + tests.
10. **Navigation-state persistence** — ✅ `NavigationState` (filters/sort/tab/route envelope) + tests.

By-design divergences (not gaps): license-gated Network API → serverless `CommunityVersionSource`; no crowd telemetry; staged owner-run commands for privileged paths (helper dormant pending Developer ID).

## 6. Quality assessment

**Tests:** 1,111 `@Test` in 85 files, 102 `@Suite` markers; last committed full-run evidence 1,108 tests / 104 suites green at the residual-close commit (30-parity-closeout log). Hermetic fixtures (URLProtocol stubs, temp workspaces, cross-process-safe roots). Coverage **quality** is strong; no coverage *percentage* is measured anywhere (Codacy shows `None`) — the one measurable test-gap.

**Lint:** repo gate 0 errors at the tip (force_cast/force_try/force_unwrapping = errors; style = warnings, tests partially excluded by policy).

**Codacy:** `main` = grade 96/A, 302 issues / 42,144 LOC (~7.2/kLoC), duplication 10% (at its goal ceiling), complex files 38%. PR #4 adds **94 new findings**, characterized honestly:
- **Zero critical/security findings.** The `High`-severity items are `force_unwrapping` **in test files only** (URLProtocol stub literals), which the repo's own policy deliberately tolerates in tests.
- The bulk is Info-level style (line_length, file_length, static-over-final-class in test stubs, identifier_name).
- **Genuine maintainability warnings worth one cleanup pass:** cyclomatic complexity hot spots — `VersionOracle.resolve` (19), `AppQuit.quitWithOutcome` (14), `ManagedUpdater.detect` (14), `MenuData.scheduleLines` (12), `GithubSource.pickAsset` (11); parameter counts 6–7 in CLI `runRestore` and `GithubSource.buildInfo`; `GithubSource` type body 521 lines; `String(decoding:)` → failable-init suggestion in `GithubSource:566`.
- Codacy's gate policy (`ACTION_REQUIRED`) is therefore **calibration noise, not a quality signal** — the owner should either relax the gate's Info/Warning thresholds to match the repo's documented policy or accept the noise consciously.

**Debt markers:** exactly 1 TODO in Sources (grep-verified). Doc-comment discipline is exceptional — every module carries contract headers with provenance and honesty boundaries.

## 7. Security posture (audit result)

- **Download floor:** HTTPS-only including redirect hops (per-task delegate), sha256-while-streaming, Content-Length cross-check, magic checks, digest-less artifacts refused.
- **Identity continuity:** team-ID + designated-requirement match before swap; tamper → refuse; downgrade matrix documented per branch.
- **Gatekeeper:** pre-swap no-downgrade policy; probe failure never equals acceptance.
- **Privileged path:** helper dormant and fail-closed (requires Developer-ID class signature to ever activate; no SMAppService registration today); PKG/vendor flows stage owner-run commands; threat model reviewed at `docs/threat-model/PRIVILEGED-HELPER-REVIEW.md`.
- **Secrets:** none in repo (EdDSA private key in keychain; `make-release.sh` refuses dirty trees / non-advancing builds; GitHub token Keychain-only).

## 8. Where the project leads Updatest 3.1.3

Verbatim step receipts (their UI logs only), exportable audit trail, CLI + JSON automation surface (they have none), documented distributed notifications, serverless community feed without a license gate, deeper install-time verification (theirs: signature-match + Gatekeeper; ours adds zip/pkg/dmg magic re-verification + tamper-refusal + no-downgrade matrix + rollback), 1,100+ test suites' worth of regression armor vs their unknown, and a fully documented public architecture.

## 9. Remaining risks / honest limits

1. **PR #4 is large (11 commits, +29.5k) and unreviewed by the owner** — the parity lane's own closeout docs are the only review record. Recommend the owner read the README capability table + §5 reconciliation above, then merge.
2. **Uncommitted WIP in the parity worktree** (5 files) — post-`c557bd7` work not yet pushed; do not merge assuming it is included.
3. **Helper activation** remains blocked on the Developer-ID enrollment decision (external).
4. **Notarization** abandoned by owner directive (documented caveat stands).
5. **No coverage metric** is collected anywhere; CI could publish one cheaply via Swift Testing + a coverage reporter if wanted.
6. **Codacy gate noise** will keep `ACTION_REQUIRED` on every PR until thresholds are recalibrated.
7. **Complexity hot spots** (§6) deserve one refactor pass before the codebase doubles again.
8. **Self-update feed** is still the owner-hosted appcast on GitHub Releases — fine for v0.x; a controlled-update-rollback story (two-version feed history) is worth deciding before v1.

## 10. Recommended next actions

1. Owner reviews and merges PR #4 (mergeable; CI green on the repo's own gates; Codacy noise characterized in §6).
2. Push or discard the 5-file WIP in the parity worktree before merging.
3. Release v0.2.0 from the branch via `Scripts/make-release.sh` (guards already in place).
4. One-pass refactor of the five complexity hot spots + GithubSource split.
5. Decide Codacy gate policy (calibrate to the repo's documented lint policy).
6. Optional: coverage reporting in CI; feed-rollback story for self-update.
