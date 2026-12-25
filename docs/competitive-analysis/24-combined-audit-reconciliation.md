# 24 — Combined Audit Reconciliation (Audit A + Audit B)

**Scope:** Reconcile the 2026-12-22 audit (Audit A: this thread's 24 docs + 5 CSVs) with the 2026-12-24 audit summary (Audit B: 15 issues, live fixtures, competitor findings). Verify every Audit B claim against source, live apps, and bundles; correct both audits where needed; produce one canonical professional record.
**Mode:** Read-only. No source/test/script changes, no builds, no installs/updates, no competitor modifications.
**Evidence:** E-001–E-052 plus E-053–E-062 (new, below).

## 1. Executive reconciliation

Both audits agree on the essentials: AppUpdater has the strongest architecture and security-first design of the three, but it is **not release-ready**; Updatest is the strongest living competitor; MacUpdater is discontinued and its DB server stops 2026-12-31. Audit B adds three important live findings Audit A under-weighted or missed:

1. **Demo suffix suppression is live and user-visible** — Hopper `6.7.0-demo` compares equal to `6.7.0` (`VersionComparison.swift:12-14,45,211,222,237-238`), so our app says current while Updatest offers `6.7.0` (E-051). Audit A called this a policy question; Audit B calls it a defect. Reconciliation: behavior is VERIFIED; it is a **product policy defect** (silent equality) and should be fixed with an explicit demo/SKU policy.
2. **Space-labeled versions are unparseable and create a latent false-update class** — `2.21 Nightly 8` (AdGuard) fails parsing at the space (`VersionComparison.swift:146,211`); `VersionOracle` treats unparseable installed as "no installed version" (`VersionOracle.swift:53-60,103-107`). Audit A saw AdGuard as unknown because Sparkle returns nil (`SparkleSource.swift:30,94-97`); Audit B's false-update risk is real **if any parseable claim exists**. Both are true; document as latent P1.
3. **Reliability/ergonomics gaps are broader than Audit A's list** — no download retry/resume/progress (`Download.swift:42-52,74-103`), graceful-only quit aborts on modal apps (`AppQuit.swift:50-62,218-226`), multi-instance only asks the first instance (`AppQuit.swift:64-68`), unbounded check fan-out (`UpdateCheckEngine.swift:145-151`). Audit A had no-overall-timeout and no-resume; Audit B's quit ladder and multi-instance findings are VERIFIED and added.

Audit A adds findings Audit B did not emphasize and that remain P0: **MAS receipt path bug** (`Scanner.swift:39,94-99`), **Sparkle current→unknown** (`SparkleSource.swift:30,94-97`), **Orca false cask match** (`CaskResponse.swift:188-205`), **no code-signature/team-ID verification** (`JMSU.swift:29,73-86`), **EdDSA not implemented** (`Download.swift:22-24`), **auto-apply UI unwired** (`AppState+Decision14.swift:27,49-50`). These stay P0.

Audit A's two prior-audit UI P0s are **fixed in source** as of 2026-12-24: storefront caption is plain language (`SecurityPanelCard.swift:166-205`) and summary says "Not Checked Yet"/"No Updates Available" with "X of Y apps checked" (`AppListPane.swift:225-236`, `MenuBarView.swift:22`). Marked FIXED IN SOURCE (live UI not re-verified because `build/` is absent).

## 2. Audit B claim verification

| # | Audit B claim | Verdict | Evidence |
|---|---|---|---|
| B-01 | MacUpdater 3 discontinued 2026-01-01; DB server until 2026-12-31 | **VERIFIED** | Bundled readme: "discontinued on 2026-01-01… database server will be kept running until 2026-12-31" (E-035) |
| B-02 | Updatest sources: cask+formula JSON, GitHub Releases, MAS iTunes, Electron, Sparkle, macOS system updates | **VERIFIED** | Binary strings + Cache.db URLs + live UI (E-024, E-043, E-051) |
| B-03 | Updatest macOS System updates (System tab live; gdmf/swscan endpoints) | **VERIFIED** | Live UI "System (1 update)" (E-051); strings `https://gdmf.apple.com/v2/assets`, `https://swscan.apple.com/content/catalogs/others/index-`, `/usr/sbin/softwareupdate`, `MobileSoftwareUpdate` |
| B-04 | Updatest Network paid crowd-data add-on, $1.99/mo, never supplies download links | **VERIFIED (price/feature); INFERRED (no download links)** | updatest.app/network: Monthly $1.99/mo, Yearly $12.99/yr, "Update detection for apps with no update source"; live rows use **Open...** not Update (E-051); strings "The Updatest Network finds updates for apps that Updatest can't check on its own. Everything else in Updatest is free." |
| B-05 | Updatest GitHub rate-limit/PAT handling | **VERIFIED** | Strings: "Optional. Updatest reads releases from GitHub's pages first, and asks GitHub's API only when it can't. A token lets it ask the API 5,000 times an hour instead of 60."; `X-RateLimit-Remaining`, `X-RateLimit-Reset`, `apiRateLimitedUntil`, `https://api.github.com/rate_limit` |
| B-06 | Updatest ETag discipline | **VERIFIED** | Strings `brew_api_etag.txt`, `etagCachePath`, `etag`; storage `brew_api_cache.json` + etag, `github_etag_cache.json` (E-005) |
| B-07 | Updatest in-app Homebrew adoption | **VERIFIED** | Strings "Adopt with Homebrew", "Bring existing apps into Homebrew", "Unadopt", "Homebrew Available option", "Adopting runs the installer again" |
| B-08 | Updatest installs via Terminal AppleScript for brew; no privileged helper | **VERIFIED (no helper); INFERRED (AppleScript)** | Bundle has no helper/daemon (E-003, E-031); `NSAppleEventsUsageDescription` says "permission to open/close Terminal windows after running Homebrew commands" |
| B-09 | Live formulae.brew.sh outage; Updatest showed "Unable to check Homebrew" while other sources kept working | **VERIFIED** | Live UI warning "Unable to check Homebrew" + rows still populated (E-051); Audit A independently saw TCP SYN_SENT to formulae.brew.sh (E-020) |
| B-10 | magpie row matches GitHub latest release | **VERIFIED** | Live Updatest row magpie 0.1.7063 → 0.1.7117 GitHub with release-notes link to `github.com/yetone/magpie-releases/releases/tag/v0.1.7117` (E-051) |
| B-11 | ChatGPT is not the App Store train (1.2026.342 ≠ 26.1215.x); both competitors handle multi-track | **PARTIALLY VERIFIED** | ChatGPT lives in `~/Applications` (not our default scan); live Updatest shows ChatGPT 26.1215.41732 → 26.1215.61830 via Updatest Network; MacUpdater shows 26.1215.41732 current (E-051/E-052). MAS multi-track not independently re-verified this pass. |
| B-12 | 10 live odd version shapes; 12-case test spec | **VERIFIED (shapes); EXPANDED** | Audit A built 21-case spec `25-comparator-fixture-spec.md` + `comparator-fixtures.csv` (CF-01…CF-21) |
| B-13 | Ground truth 65 + 4 + 47 apps; 28 MacUpdater rows / 7 Updatest rows match on-disk names | **PARTIALLY VERIFIED** | /Applications 64 .app + Utilities 1 = 65; `~/Applications` now **5** .app (ChatGPT, ChatGPT Go, ChatGPT Ollama, Claude Code URL Handler, Hisagi); /System/Applications 47. MacUpdater live 70 apps; Updatest live 10 updates (E-051/E-052). Row-name sampling not re-run exhaustively. |
| B-14 | Demo suffix compares equal to bare release, suppressing updates Updatest offers | **VERIFIED** | `VersionComparison.swift:12-14,45,211,222,237-238`; live Hopper 6.7.0-demo vs Updatest 6.7.0 (E-051); CF-01 |
| B-15 | Space-labeled versions (AdGuard 2.21 Nightly 8) bypass strictly-greater gate (false-update risk) | **VERIFIED (latent)** | `VersionComparison.swift:146,211`; `VersionOracle.swift:53-60,103-107`; live AdGuard unknown today because Sparkle returns nil (`SparkleSource.swift:30,94-97`); CF-02/03 |
| B-16 | Downloads have no retry/resume/progress | **VERIFIED** | `Download.swift:42-52,74-103` (streaming + SHA-256 only; no retry/resume/progress) |
| B-17 | Graceful-only quit aborts installs for modal apps | **VERIFIED (by design)** | `AppQuit.swift:50-62,218-226` (no force-kill; `quitTimedOut`); MacUpdater has 3-rung ladder (binary strings `_terminateOrForceTerminate:`, `forceTerminate`, `AppQuitHelper`) |
| B-18 | `~/Applications` missing from default scan roots | **VERIFIED** | `AppState.swift:311`; `Main.swift:304-310`; `ScanLocations.swift` |
| B-19 | Unbounded check fan-out | **VERIFIED** | `UpdateCheckEngine.swift:145-151` (withTaskGroup + addTask per app; no cap/timeout) |
| B-20 | 15 issues with file:line citations | **SUPERSEDED** | Audit A has 36 CRs + 50 IRs; combined register now 63 IRs with `file-line-evidence.csv` |
| B-21 | MacUpdater 3-rung quit ladder | **VERIFIED** | Binary strings `_terminateOrForceTerminate:`, `forceTerminate`, `quitRunningApp:pathsThatReceivedQuitEvent:`, `AppQuitHelper`, `QuitRunningApp: modal started/ended`; docs `--force-quit-running-apps` |
| B-22 | MacUpdater privileged daemon, backups, auto-update options | **VERIFIED** | Helper binary + LaunchDaemon (E-004); docs HiddenOptionQuitAppsForAutoUpdate, HiddenOptionAutoUpdateAfterManualScan, zero-click AutoUpdates, Quit Running Apps - Multi Update = Auto Quit |
| B-23 | Updatest per-source transparency (Update vs Open), inline release notes | **VERIFIED** | Live rows: Hopper/magpie/Rex Update; ChatGPT/Claude/Ghostty/Orca/T3 Open...; inline release notes for magpie/Orca (E-051) |
| B-24 | Missing: system updates, batch update with single consent, download progress/retry/resume, in-app formulae list, cask depends_on labeling, notarized distribution | **PARTIALLY VERIFIED** | System updates: missing (Updatest System tab); batch update: Update All exists but no confirmation (`AppListPane.swift:153,338`); download retry/resume/progress: missing; in-app formulae: partial (`BrewPinsSheet.swift`, `BrewFormulaIndexStore.swift`); depends_on: not implemented (CaskResponse has no depends_on); notarization: ad-hoc (locked decision 9) |
| B-25 | Architectural additions: DownloadManager v2, QuitEscalation ladder, CompatibilityGate, SystemUpdateSource, identity consolidation, one-click rollback | **PROPOSAL (not implemented)** | Verified absent: no DownloadManager v2, no quit ladder, no CompatibilityGate, no SystemUpdateSource, identity keyed by bundle ID (`AppState.swift:476,511-513,675,857,906,982`), no rollback UI |
| B-26 | M1 T1–T3 comparator fixes + 12-case matrix; T4–T8 download/quit/multi-instance/~/Applications/concurrency | **ALIGNED** | Audit A M1/M2 covers same; master plan `26-master-action-plan.md` sequences T1–T20 |
| B-27 | 20 tasks across M1–M4 | **ALIGNED** | Audit A backlog 40 items; master plan condenses to 20 tasks T1–T20 with file:line and tests |
| B-28 | Receipts/provenance, no-server, HTTPS floor, CLI/notification surface, honesty taxonomy as differentiation | **VERIFIED (existing features)** | Receipts/ledger, HTTPS redirect floor, CLI, notification names, honesty verdicts exist (E-019, E-037) |
| B-29 | Apple Developer enrollment is the only external blocker (notarization + helper activation) | **PARTIALLY VERIFIED** | Notarization abandoned by locked decision 9; helper activation may require Developer ID; owner decision, not a code blocker for ad-hoc distribution |

## 3. Corrections to Audit A

| Audit A statement | Correction (2026-12-24) | Evidence |
|---|---|---|
| Prior UI P0 doc leak + "all up to date" vs "not checked" open | **Fixed in source**: plain-language storefront caption; "Not Checked Yet"/"No Updates Available" + "X of Y apps checked" | `SecurityPanelCard.swift:166-205`; `AppListPane.swift:225-236`; `MenuBarView.swift:22` |
| Updatest 1 update (Hopper) / 68 apps snapshot | Live Updatest shows **10 updates available, 7 need your help**; Apps/Packages/System/Search; Updatest Network source; System 1 update | E-051 |
| MacUpdater 70 records, 0 updates | Live MacUpdater confirms 70 apps, 0 updates, 0 ignored/hidden; last scan 1 day ago, next in 9 min | E-052 |
| ~/Applications 4 apps | Now **5** .app (Hisagi added); 65 + 5 + 47 ground truth | `ls ~/Applications` |
| Hopper demo = policy question only | Also a live missed update vs Updatest; needs explicit SKU policy | CF-01; E-051 |
| AdGuard unknown due to Sparkle nil | True today; plus latent false-update risk if any parseable claim exists (space-labeled installed) | CF-02/03 |
| No overall timeout / no resume | Confirmed; add unbounded fan-out, no progress, graceful-only quit, multi-instance first-only | `UpdateCheckEngine.swift:145-151`; `Download.swift`; `AppQuit.swift:50-68` |
| Tern GitHub discovery gap | Also affects **magpie** (Updatest offers 0.1.7117 GitHub; ours current via cask 0.1.7025) | E-051; check.json |
| Rex current via cask 1.0.1 | Live Updatest offers **1.0.2 (2511)** Sparkle build-only; ours misses | CF-06; E-051 |
| Orca current via cask suppression | Live Updatest offers **1.4.319** Electron; ours misses | CF-03/Orca; E-051 |
| No Updatest Network equivalent | Updatest Network $1.99/mo / $12.99/yr; live rows via Open... | updatest.app/network; E-051 |

## 4. Live three-way verdict snapshot (2026-12-22/24)

| App | Ours (check.json) | Updatest live | MacUpdater live | Verdict |
|---|---|---|---|---|
| Hopper Disassembler | current (cask 6.7.0; demo equal) | **update 6.7.0** (Homebrew Catalog) | current | Missed update (demo policy) |
| magpie | current (cask 0.1.7025) | **update 0.1.7117** (GitHub) | 0.1.7036 current | Missed update (GitHub discovery) |
| Rex | current (cask 1.0.1) | **update 1.0.2 (2511)** (Sparkle) | 1.0.2 current | Missed build-only update |
| Orca | current (cask 1.3.1 suppresses 1.4.319) | **update 1.4.319** (Electron) | 1.4.316 current | Missed update (cask mismatch) |
| ChatGPT | not scanned (~/Applications) | **update 26.1215.61830** (Updatest Network) | 26.1215.41732 current | Missing source + scan root |
| Claude | current (cask 19.39161.4) | **update 19.39161.7** (Updatest Network) | 19.39161.4 current | Missing source |
| Ghostty | current (cask 1.4.0) | **update 18457→19211** (Updatest Network) | 1.4.0 current | Missing source/build |
| T3 Code (Nightly) | current (cask same) | **update 0.1.18-nightly.20261222.6627** (Updatest Network) | same current | Missing source |
| Parallels | **update (false positive)** | current | current | False positive |
| AdGuard | unknown (Sparkle nil) | current | current | Mislabeled |
| TestFlight/Windows App/Urban VPN/BlueMail/Developer | unknown (MAS bug) | current (appStore) | current | MAS bug |
| Grammarly/ExpressVPN/ByteRover/Tern | unknown | current | current | Source gaps |

**Live score:** Updatest 10 updates (7 need help); MacUpdater 0; ours 1 false positive + 19 unknown, with at least 8 real updates missed (Hopper, magpie, Rex, Orca, ChatGPT, Claude, Ghostty, T3 Code). This is the clearest evidence that correctness fixes come before parity features.

## 5. Combined severity register

| Severity | Count | IDs |
|---|---|---|
| P0 | 8 | IR-01 MAS, IR-02 Sparkle current, IR-03 Orca, IR-04 signature, IR-05 EdDSA, IR-06 auto-apply, IR-07/08 UI honesty (fixed in source) |
| P1 | 26 | IR-09…IR-26, IR-51…IR-56, IR-61, IR-62 |
| P2 | 23 | IR-27…IR-44, IR-57…IR-60, IR-63 |
| Info | 6 | IR-45…IR-50 |

File:line citations for every issue: [file-line-evidence.csv](file-line-evidence.csv).

## 6. Policy decisions required

1. **Demo/trial SKU** (Hopper): explicit policy — offer upgrade, suppress with reason, or label paid upgrade. Recommended: label "Upgrade available" (MacUpdater-style paid-upgrade policy).
2. **Channel words** (nightly/stable/dev/preview): channel-aware comparison; never silent equality.
3. **Space/channel-in-version** (AdGuard): normalize whitespace + extract channel label; never treat unparseable installed as "no version".
4. **Build-only updates** (Rex/Ghostty): compare build as tiebreaker; surface build-only updates when source provides build.
5. **Numeric prerelease** (semver vs current): implement semver numeric rule or document deviation.
6. **Updatest Network equivalent**: evaluate serverless vendor API adapters vs paid crowd data; do not copy proprietary data.
7. **Notarization/Developer ID**: locked decision 9 says abandoned; revisit only if distribution grows (also affects helper activation).

## 7. Professional verdict

- **Architecture:** A (clean Core, strong tests, security-first design, deep domain coverage).
- **Correctness:** D (live: 1 false positive, 19 unknown, 8+ missed updates; two comparator defects; MAS/Sparkle/cask/Electron/GitHub gaps).
- **Security floor:** C (HTTPS + SHA-256 strong; EdDSA and code-signature verification missing; auto-apply gate incomplete).
- **Reliability:** C (no retry/resume/progress, graceful-only quit, unbounded fan-out, no overall timeout, proxy gap).
- **Parity/UX:** B- (near-pixel main window, security panel unique; missing menu-bar badge/submenu, Packages/System, Updatest Network, source-freshness footer, layout modes, release notes, migration assistant, localization, crash reporting).
- **Release readiness:** NOT READY. Fix M1 (correctness) + M2 (security/reliability) before any public release claim.

## 8. New evidence (E-053–E-062)

| ID | Evidence | Confidence |
|---|---|---|
| E-053 | Demo suffix: `6.7.0-demo` parses as [6,7,0,0·plain] and equals `6.7.0`; Hopper live Updatest offers 6.7.0 | VERIFIED (source + live) |
| E-054 | Space-labeled `2.21 Nightly 8` unparseable; unparseable installed treated as no version; latent false-update risk | VERIFIED (source) |
| E-055 | Download.swift has no retry/resume/progress; streaming + SHA-256 only | VERIFIED (source) |
| E-056 | AppQuit graceful-only, no force-kill, first-instance-only, quitTimedOut | VERIFIED (source) |
| E-057 | UpdateCheckEngine.checkAll unbounded TaskGroup; no concurrency cap/timeout | VERIFIED (source) |
| E-058 | Updatest Network pricing $1.99/mo, $12.99/yr; free tier includes all sources/verified installs/Update All/Homebrew adoption/System; live rows Open... | VERIFIED (website + live) |
| E-059 | Updatest binary strings: gdmf.apple.com/v2/assets, swscan.apple.com catalogs, /usr/sbin/softwareupdate, MobileSoftwareUpdate; GitHub token 5,000/hr vs 60; brew_api_etag.txt/etagCachePath; Adopt with Homebrew | VERIFIED (strings) |
| E-060 | MacUpdater binary strings: _terminateOrForceTerminate:, forceTerminate, quitRunningApp:pathsThatReceivedQuitEvent:, AppQuitHelper; docs HiddenOptionQuitAppsForAutoUpdate, HiddenOptionAutoUpdateAfterManualScan | VERIFIED (strings/docs) |
| E-061 | UI P0s fixed in source: plain-language storefront caption; "Not Checked Yet"/"No Updates Available" + "X of Y apps checked" | VERIFIED (source) |
| E-062 | App counts: /Applications 64 .app + Utilities 1 = 65; ~/Applications 5 .app; /System/Applications 47; MacUpdater live 70 apps/0 updates; Updatest live 10 updates (7 need help) | VERIFIED (filesystem + live) |

## 9. Confidence

- VERIFIED: all claims above with file:line, live UI trees, bundle strings, website pricing, filesystem counts.
- INFERRED: Updatest "never supplies download links" (Open... semantics + strings); AppleScript brew install mechanism (usage description + no helper).
- UNKNOWN: Updatest full inventory count live; MacUpdater full row enumeration (tree truncated); whether Updatest Network data could be replicated serverlessly without copying proprietary data.

## 10. Independent subagent verification (2026-12-24)

Three read-only subagents were run in parallel on the shared machine; their reports were spot-checked against source before integration.

**Comparator subagent (verified):**
- Confirmed `6.7.0-demo` → `[6,7,0, 0·plain]` equals `6.7.0`; the equality is **pinned by an existing test** `plainQualifierEqualsRelease` (`Tests/AppUpdaterCoreTests/VersionOracleTests.swift:79-85`), so changing it is a deliberate policy change, not a bug-on-bug patch.
- Confirmed `2.21 Nightly 8` unparseable at the space (`VersionComparison.swift:146,203-217`); unknown word with digits also nil (`:224`); `isParseable == false` (`:98`).
- Confirmed parser mechanics: trim `:123-124,191-196`; v-prefix `:126-130`; +metadata `:132-139`; digit requirement `:141-144`; split `:146`; component `:203-239`; zero-fill compare `:161-171`; lexicographic fallback `:172-182`; `isUpdateAvailable` `VersionOracle.swift:53-61`; `resolve` `:83-150`.
- Confirmed additional risk cases: garbage installed (`garbage` vs `1.0`) and unknown-word-with-digits (`1x5` vs `1.5`) both make installed unparseable → any parseable claim eligible (`VersionOracle.swift:53-60,103-108,124-127`).
- Confirmed CF-06 Rex build-only: `selectNewest` accepts 2511>2496 (`AppcastParser.swift:84-119`), SparkleSource emits short 1.0.2/build 2511 (`SparkleSource.swift:90-98,125-131,164-167`), oracle compares short 1.0.2==1.0.2 → nil (`VersionOracle.swift:114-127`).
- Confirmed CF-05 Brave: `159 > 1` → claim less → current; latent false negative (`CaskVersion.swift:12-18`; `CaskSource.swift:157-166`).
- Confirmed CF-07 T3 nightly vs stable: 18 > 17 → current; CF-08 beta equal; CF-09 +metadata stripped; CF-11 leading zeros; CF-12 zero-fill; CF-13 v-prefix; CF-15 overflow-safe digit compare.

**Reliability subagent (verified):**
- Download: one request, one `session.bytes(for:delegate:)` (`Download.swift:42-48,96-103`); no retry/resume/progress/timeout; failure cleanup `:151-187`; redirect floor `:282-292`; `InstallCoordinator` defaults `.shared` (`InstallCoordinator.swift:94-101`); DownloadTests has no retry/resume/progress/timeout cases.
- AppQuit: graceful-only `AppQuit.swift:50-62`; default terminate `:137-145`; first matching instance `:211-216`; one terminate `:218`; absence poll `:224-247`; `quitTimedOut` `:225-227`; tests first-match-only `AppQuitTests.swift:100-119`, timeout `:126-148`.
- checkAll: `withTaskGroup` `UpdateCheckEngine.swift:147-154`, one task per app `:148-150`, awaits all `:151-153`; no limit/timeout; derived feeds capped at 3 `:44-45,108`.
- Scan roots: `AppState.swift:311`, `effectiveScanDirectories` `:561-572`; `ScanLocations.swift:7-11,259-262`; CLI `Main.swift:304-320`.
- canUpdateInApp: `MainShared.swift:115`; `updateAvailable` `ScheduleStore.swift:187-190`; planner enforces later `InstallPlanner.swift:57-76`.
- Proxy: Cask/MAS/GitHub/manual get session (`AppState+GlueSupport.swift:168-174`; `AppState.swift:350,525-526,779-780`); Sparkle/Electron do not (`:172,175`; own ephemeral sessions `SparkleSource.swift:71-78`, `ElectronSource.swift:373-380`); downloader/coordinator use `.shared` (`InstallCoordinator.swift:94-101`; `AppState+Install.swift:60-62`; `AppState+Decision14.swift:65-67`; `Main.swift:473-476`).
- Signature: Deploy has no codesign/spctl/pkgutil (`Deploy.swift:71-107`); JMSU only CFBundleIdentifier (`JMSU.swift:73-91,154-166`); comments claim DMG authenticity at mount time (`Download.swift:170-172`; `InstallCoordinator.swift:258-263`) but Deploy only mounts/copies.
- Relaunch: default false (`InstallCoordinator.swift:151`); app clicked/auto-apply pass false (`AppState+Install.swift:60-62`; `AppState+Decision14.swift:65-67`); CLI `--relaunch` `Main.swift:154,246-247,294,473-476`.
- Inconsistencies: `ScheduleSettingsView.swift:101-105` says "nothing is ever applied by itself" while auto-apply runs at `AppState.swift:538-539`; `AppState.swift:488-490` says automatic path never installs; `InstallPlanner.swift:74` accepts whitespace-only sha while `Download.swift:91-94` rejects it.

**Competitor subagent:** stopped after first-hand verification; §2 (B-01…B-29) was verified directly via bundle strings, updatest.app/network, bundled docs, and live UI trees (E-051, E-052, E-058–E-060).
