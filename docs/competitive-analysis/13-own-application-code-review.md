# 13 — AppUpdater Code Review (Phase 11)

**Scope:** Defect and risk review of AppUpdater source at HEAD `2bb02f9`, focused on correctness, security, reliability, and maintainability. No source changes made.
**Evidence:** E-011, E-012, E-013, E-014, E-015, E-016, E-017, E-018, E-019, E-020, E-028, E-038

## 1. Severity summary

| Severity | Count | IDs |
|---|---|---|
| P0 (critical: wrong verdicts, security floor, core source disabled) | 6 | CR-01 … CR-06 |
| P1 (high: false positives/negatives, reliability, consent wiring) | 14 | CR-07 … CR-20 |
| P2 (medium: parity, UX, maintainability) | 12 | CR-21 … CR-32 |
| P3 (low: polish) | 4 | CR-33 … CR-36 |

## 2. P0 findings

### CR-01 — MAS receipt path wrong; MAS source never runs
- **File:** `Sources/AppUpdaterCore/Scan/Scanner.swift`
- **Evidence:** E-018. Checks `Contents/_MASReceipt/_MASReceipt`; real path is `Contents/_MASReceipt/receipt`.
- **Impact:** zero `isMacAppStore=true` in scan.json; `MASSource` dead; 5 apps unknown vs competitors current.
- **Fix:** check `receipt` (fallback `_MASReceipt` for legacy); add fixture test with real receipt layout; verify `MASSource` runs end-to-end.

### CR-02 — Sparkle current apps reported unknown
- **File:** `Sources/AppUpdaterCore/UpdateSources/Sparkle/SparkleSource.swift`, `AppcastParser.swift`
- **Evidence:** E-013, E-019. `selectNewest` filters strictly-newer items; source returns nil when none → zero candidates → verdict unknown.
- **Impact:** AdGuard, Codenotch, FreeMilk, VigilPC unknown; source attribution lost for all current Sparkle apps.
- **Fix:** return newest admissible item regardless of comparison; let `VersionOracle` classify current/update.

### CR-03 — Orca false cask match suppresses real update
- **File:** `CaskResponse.swift` / `CaskMatching` / `CandidateFilter.swift`
- **Evidence:** E-015. Cask `orca` is Plotly Orca (1.3.1, `com.plotly.orca`); installed `com.stablyai.orca` 1.4.316. Cask declares no `quit` bundle ID → `bundleIdentifiersContradict` cannot reject; artifact name `orca.app` matches. Top-precedence cask 1.3.1 suppresses Electron/GitHub 1.4.319 → verdict current.
- **Impact:** real update hidden (false negative).
- **Fix:** require exact bundle-ID match when cask declares IDs; when cask declares none, require artifact name + vendor/team-ID or homepage evidence; never let a lower-version cask suppress a higher-version higher-trust source without contradiction check; add Orca fixture.

### CR-04 — No code-signature/team-ID verification of downloaded app
- **Files:** `Installer/Deploy.swift`, `JMSU.swift`, `Scanner.swift`
- **Evidence:** E-019. No `SecStaticCode`/`codesign` in Installer/Engine/Scan; `signatureTeamID` nil; JMSU checks CFBundleIdentifier only; "authenticity confirmed at mount time" is only `hdiutil attach` success.
- **Impact:** violates security floor intent; SHA-256-matching but differently-signed app would be installed.
- **Fix:** capture installed app's team ID/designated requirement at scan; verify downloaded app's signature/team ID matches before swap; refuse on mismatch; add signed/unsigned/tampered fixtures.

### CR-05 — EdDSA verification not implemented; Sparkle installs offered but refused
- **Files:** `Installer/Download.swift`, `SparkleSource.swift`, `InstallPlanner.swift`, `AppState`/`MainWindowView`
- **Evidence:** E-019. Download.swift documents EdDSA NOT active; SparkleSource sets `sha256Hex=nil` → `sha256Missing`; `canUpdateInApp = updateAvailable && !isMacAppStore` ignores sha256/kind → UI offers Update…/Update All that fail.
- **Impact:** Sparkle updates detect-only; misleading UI; security floor incomplete.
- **Fix:** implement EdDSA verification against appcast `sparkle:edSignature` + `SUPublicEDKey`; compute SHA-256 for Sparkle artifacts; make `canUpdateInApp` require installability; annotate UI with reason.

### CR-06 — Auto-apply consent boundary not wired; gate incomplete
- **Files:** `AutoApply/AutoApplyGate.swift`, `AutoApplySettings.swift`, `AppState+Decision14.swift`, views
- **Evidence:** E-019. Stores/gate/pass exist; no view references `autoApplyEnabled`/`isOptedIn`/`lastAutoApplyReceipt`; no settings sheet; only `scheduledFire` runs pass; gate doesn't check sha256 or query-hint URLs (pathExtension only).
- **Impact:** locked decision 14 unimplemented in UI; if enabled via defaults, gate weaker than required.
- **Fix:** build settings UI (global master OFF + per-app opt-in OFF + receipt view); harden gate (sha256 required, URL kind via shared `InstallPlanner.kind(from:)`, user-space only); tests for all gate combinations.

## 3. P1 findings

| ID | Finding | File(s) | Evidence | Fix |
|---|---|---|---|---|
| CR-07 | Parallels false positive: cask `27.1.0-58756` vs installed `27.1.0` (build 58756) → hyphen split makes 4th component | `VersionComparison.swift`, `CaskVersion.swift` | E-014 | Normalize cask hyphen-build; compare short/build separately |
| CR-08 | Brave scheme mismatch: plist `159.1.101.67` vs cask `1.101.67.0` → latent false negative | `VersionComparison.swift` | E-017 | Vendor adapter (Chromium major prefix) |
| CR-09 | Grammarly missed: cask target object ignored + Sparkle feed not discovered | `CaskResponse.swift`, `FeedDerivation.swift`, `Scanner.swift` | E-016 | Parse object targets; add known-feed derivation/binary scan |
| CR-10 | ExpressVPN cask `installer` artifact not matched | `CaskResponse.swift` | E-013 | Recognize installer artifact app names |
| CR-11 | ByteRover Electron feed 404 → unknown; only `latest-mac.yml` tried | `ElectronSource.swift` | E-013, E-020 | Try arm64/universal/RELEASES.json variants; fallback attribution |
| CR-12 | Tern GitHub discovery gap: only harvests repo from Sparkle feed | `GithubSource.swift` | E-013 | Scan bundle for GitHub links (Info.plist, strings, app-update.yml) |
| CR-13 | Muse matched to wrong cask (4.0 vs 18.2) | `CaskResponse.swift` | E-013 | Exact bundle-ID match when declared; prefer Sparkle when feed exists |
| CR-14 | Sparkle build-only mismatch dropped | `AppcastParser.swift`, `VersionOracle.swift` | E-019 | Select by short version, build tiebreak |
| CR-15 | No overall check timeout; cask revalidation stalls 60–300 s | `UpdateCheckEngine.swift`, `CaskIndexStore.swift` | E-020 | Per-source + overall deadline; cancellation; partial results |
| CR-16 | Proxy not applied to Sparkle/Electron sources | `AppState.swift`, `SparkleSource.swift`, `ElectronSource.swift` | E-019 | Inject proxy session into all sources |
| CR-17 | Duplicate bundle IDs collide in install/ignore/details | `AppState.swift`, `RuleStore.swift` | E-019 | Key by row id/path |
| CR-18 | No relaunch after clicked install | `AppState+Install.swift` | E-019 | Relaunch option |
| CR-19 | MenuBarView "Settings…" only shows main window | `MenuBarView.swift` | E-019 | Open settings sheet |
| CR-20 | Schedule depth not surfaced; copy contradicts behavior | `ScheduleSettingsView.swift`, `SchedulePolicy` | E-019 | Expose offline deferral/active window; fix copy |

## 4. P2 findings

| ID | Finding | File(s) | Fix |
|---|---|---|---|
| CR-21 | No auto-apply UI/receipt view | Views | Add settings + receipt |
| CR-22 | No Update All confirmation | `MainWindowView`/`AppListPane` | Add confirmation |
| CR-23 | No keyboard navigation/context menus on custom rows | `AppListPane.swift` | Add focus/keyboard/context menu |
| CR-24 | No Packages/System tabs; no non-app software | Views, Core | Add brew formula/system updates |
| CR-25 | No icon cache | `AppListPane` | Cache NSWorkspace icons |
| CR-26 | No per-app channel override | Core/UI | Add channel setting |
| CR-27 | No paid/major-upgrade policy | Core/UI | Add policy + badge |
| CR-28 | No architecture badge/migration assistant | Core/UI | Add Mach-O arch badge + migration flow |
| CR-29 | No localization | Resources | Add String Catalog |
| CR-30 | No crash reporting/telemetry | App | Opt-in crash reporter |
| CR-31 | No restore/rollback UI for backups | Views | Add restore flow |
| CR-32 | Privileged helper has no executable target | Package.swift, PrivilegedHelper | Add helper target + SMAppService wiring |

## 5. P3 findings

| ID | Finding | Fix |
|---|---|---|
| CR-33 | Toolbar overflow unlabeled icons (E-009) | Labels/tooltips |
| CR-34 | Sort control labeled "Abc" (E-009) | Rename |
| CR-35 | List off-by-one item count (E-009) | Fix count |
| CR-36 | A11y "focused" noise on all cells (E-009) | Fix accessibility traits |

## 6. Code quality observations

- **Strengths:** clear doc headers stating policy and honesty boundaries; pure planner/executor split; dependency-free Core; extensive Swift Testing suites; gotcha ledger; consistent naming; refusal paths tested; no force-unwrap lint errors.
- **Weaknesses:** several source implementations encode "v1 limitation" comments that silently drop candidates (Sparkle nil, Electron single variant, GitHub Sparkle-only, cask target object) — these should be explicit "unsupported" outcomes rather than nil; identity keyed by bundleIdentifier; UI copy drift; dead policy fields; no overall timeout; no telemetry.
- **Test gaps:** see `11-reliability-and-edge-cases.md` §3 and `18-testing-strategy.md`.

## 7. Confidence

- VERIFIED: all findings from source reads, CLI outputs, and cask/bundle probes (E-013–E-020, E-038).
- INFERRED: impact severity where runtime behavior not exercised (e.g., CR-04 exploitability).
- UNKNOWN: whether some P0 UI issues (U-01/U-02) were fixed after 2026-10-29; helper target status outside Package.swift.

## Addendum — 2026-12-24 (Audit B findings + file:line citations; E-053–E-062)

**New findings (CR-37…CR-45):**

| ID | Severity | Finding | File:Line | Fix |
|---|---|---|---|---|
| CR-37 | P1 | Demo suffix `6.7.0-demo` equals `6.7.0`; Hopper update suppressed | `VersionComparison.swift:12-14,45,211,222,237-238` | Explicit demo/SKU policy; never silent equal |
| CR-38 | P1 | Space-labeled `2.21 Nightly 8` unparseable; unparseable installed treated as no version → latent false update | `VersionComparison.swift:146,211`; `VersionOracle.swift:53-60,103-107` | Normalize spaces/channel; refuse unparseable installed |
| CR-39 | P1 | Download has no retry/resume/progress | `Download.swift:42-52,74-103` | DownloadManager v2 |
| CR-40 | P1 | Graceful-only quit aborts installs for modal apps | `AppQuit.swift:50-62,218-226` | Quit escalation ladder (opt-in force) with receipt |
| CR-41 | P1 | Multi-instance quit only asks first instance | `AppQuit.swift:64-68` | Sweep all instances; verify none remain |
| CR-42 | P1 | Unbounded check fan-out (no concurrency cap) | `UpdateCheckEngine.swift:145-151` | Bounded concurrency + overall deadline |
| CR-43 | P2 | Numeric prerelease differs from semver | `VersionComparison.swift:45,66-70,211-224` | Semver numeric rule or document |
| CR-44 | P2 | Nightly/stable words collapse to release rank | `VersionComparison.swift:12-14,45,222,237-238` | Channel-aware policy |
| CR-45 | P0 (fixed in source) | Prior UI doc leak + "all up to date" vs "not checked" | `SecurityPanelCard.swift:166-205`; `AppListPane.swift:225-236`; `MenuBarView.swift:22` | Keep regression tests |

**Updated severity counts (including addendum):** P0 8 (6 open + 2 fixed in source), P1 26, P2 23, Info 6 (63 total). Full file:line mapping: `file-line-evidence.csv`.

**Verified file:line citations for existing findings:** MAS `Scanner.swift:39,94-99`; Sparkle nil `SparkleSource.swift:30,94-97,189-192`; cask matching `CaskResponse.swift:110-115,134,188-205`; EdDSA `Download.swift:22-24`; sha256Missing `InstallPlanner.swift:74-75`; canUpdateInApp `MainShared.swift:115`; auto-apply `AppState+Decision14.swift:27,49-50`; proxy `AppState+GlueSupport.swift:172,175`; scan roots `AppState.swift:311`; duplicate IDs `AppState.swift:476,511-513,675,857,906,982`; MenuBar Settings `MenuBarView.swift:48,88-90`; schedule depth `ScheduleSettingsView.swift:43-45,118,164`; GithubSource `GithubSource.swift:24-26`; Electron `ElectronSource.swift:17-21,163-188`; FeedDerivation `FeedDerivation.swift:41-42`; CaskIndexStore timeouts `CaskIndexStore.swift:143-149`.
