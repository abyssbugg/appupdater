# 23 — Unknowns and Limitations

**Scope:** Honest record of what this analysis could not verify, what was inferred, and what remains unknown about competitors and AppUpdater.
**Evidence:** E-001, E-003–E-011, E-021, E-026, E-031, E-033, E-035, E-050

## 1. Method limitations

1. **Live UI observation blocked.** macOS Accessibility permission is not granted to Capy (E-021), so Updatest 3.1.3 and MacUpdater 3.5.0 could not be driven or inspected live this session. UI findings rely on prior captures (2026-10-29, 2026-11-05; E-009, E-010, E-040), bundled docs/strings, and source review. Current UI may differ from the 2026-11-05 captures.
2. **No competitor source code.** Findings use bundle metadata, linked frameworks, bundled resources/docs, local storage, logs, published docs, and observable behavior. No decompilation or code copying.
3. **No installs/downloads/rollbacks.** All runtime install, download, rollback, and auto-apply behavior is UNTESTED for all three products. Installer findings are from source review and existing hermetic tests.
4. **Network instability.** GitHub Pages / formulae.brew.sh connections stalled (TCP SYN_SENT; E-020), inflating CLI check times (69.17 s / 65.3 s) and possibly affecting live lookups. Check timings are not a healthy-network baseline.
5. **No AppUpdater build this session.** `build/` absent (E-033); `swift test` was run (920/80 green), but `swift build`, `swiftlint`, bundle assembly, codesign, and live launch were not re-run. Prior audit evidence (E-037) is cited for those gates.
6. **No source changes.** Per user instruction, no AppUpdater source/test/script files were modified (E-050). All recommendations are proposals.

## 2. Competitor unknowns

### Updatest 3.1.3
- Exact source precedence and conflict resolution.
- Signature/artifact verification for non-Homebrew sources.
- Install mechanics for Sparkle/Electron/GitHub/App Store updates (Homebrew delegation confirmed only for casks/formulae via Apple Events description).
- Whether it scans roots beyond `/Applications` and `~/Applications`.
- Whether it has rollback/backup.
- Timeout/cancellation policy.
- Current UI state (3.1.3 build 20261215.1548 vs 2026-11-05 capture).
- Why Hopper `6.7.0-demo` → `6.7.0` is reported as an update (policy or bug).
- How it discovered Grammarly's feed and Tern's GitHub repo (cache shows URLs; discovery mechanism unknown — likely built-in mapping or bundle scan).

### MacUpdater 3.5.0
- DB lookup flow and source precedence; why 0 updates flagged (discontinued DB staleness vs genuine currency).
- Restore/rollback flow.
- Download transport and verification details.
- Helper install/activation behavior (not installed on this Mac; E-031).
- Localization discrepancy: website claims 9 languages, bundle has only Base/en (E-027).
- XPC/AppScanHelper errors in log (E-006) — impact unknown.
- Current UI state (not captured this session).

## 3. AppUpdater unknowns

- Whether prior UI P0 issues (doc leak, "all up to date" vs "not checked"; E-009) were fixed after 2026-10-29 — source review did not re-verify the rendered UI.
- Root cause of ByteRover Electron gap: feed URLs all 404 (E-041); Updatest still reports electron 4.2.0 current — likely cached/asar attribution; exact mechanism unknown.
- Muse cask 4.0 vs installed 18.2: cask declares `com.meta.endo` and `Muse.app`; likely stale/wrong cask version; not fully verified.
- Helper executable status outside Package.swift (protocol/gate/service exist in Core; no executable target in Package.swift).
- Exact behavior of `VersionOracle` for demo suffix (Hopper) — needs focused unit probe.
- Per-suite test counts (only total 920/80 verified).
- Healthy-network check time and install timings.
- Whether `build/` assembly and lint gates still pass at HEAD (not re-run).
- Whether any AppUpdater source changes exist outside this worktree (git status clean at start; E-029).

## 4. Environment and data limitations

- Inventory is one machine's 65 apps; not representative of all users. Competitor inventories (68/70) include `~/Applications` and non-app software, so counts are not directly comparable without normalization.
- Cask index snapshot is from this session; cask versions change frequently.
- Some live probes (curl) succeeded for Grammarly/ByteRover; GitHub Pages/formulae.brew.sh stalled.
- Personal data (serials, UUIDs, license keys, emails) excluded from all reports.

## 5. Items explicitly marked UNTESTED

- All downloads, installs, updates, uninstalls, rollbacks, auto-apply runs.
- Competitor launch time, memory, CPU, battery, network bytes.
- AppUpdater launch time, memory, CPU, install duration.
- UI keyboard navigation, accessibility flows, localization.
- Signature/EdDSA verification (not implemented yet).
- Timeout/cancellation behavior (not implemented yet).
- Proxy behavior across all sources.
- Privileged helper install/activation.
- MAS force-update/MAS→vendor replacement.
- Crash reporting/diagnostics.

## 6. How to close the unknowns

1. Grant Accessibility permission to Capy (or run a manual UI audit) and capture current Updatest 3.1.3 / MacUpdater 3.5.0 surfaces.
2. Re-run `swift build`, `swift test`, `swiftlint lint`, `Scripts/make-app.sh release`, codesign/plutil/launch gates at HEAD.
3. Run CLI check on a healthy network; record baseline timings.
4. Trace ByteRover Electron failure and Muse cask provenance with focused probes.
5. Probe `VersionOracle` demo-suffix behavior with a unit test.
6. After M1/M2 fixes, run the 65-app golden inventory and compare against Updatest/MacUpdater verdicts.
7. If competitor internals matter, use only lawful observation (published docs, bundle metadata, logs) — no decompilation or credential bypass.

## 7. Confidence statement

Every substantive claim in this analysis carries an evidence ID and confidence label. Where evidence was unavailable, the item is marked UNKNOWN or UNTESTED rather than guessed. The analysis is read-only and did not modify AppUpdater source, competitor bundles, or system state.

## Live UI update — 2026-12-22 (E-051, E-052)

Accessibility permission was granted after the initial pass; both apps were inspected live. Updatest now shows **10 updates available, 7 need your help** (Apps/Packages/System/Search tabs; Updatest Network source; System 1 update; "Unable to check Homebrew" warning). MacUpdater shows **70 apps, 0 updates, 0 ignored/hidden**, last scan 1 day ago, next scan in 9 minutes. This supersedes the earlier "Updatest 1 update / 68 apps snapshot" figures where they differ; the stored snapshot and prior captures remain valid historical evidence. See 02 and 03 for the full live trees.

## Addendum — 2026-12-24

- **Live UI limitation resolved:** Accessibility permission was granted; Updatest and MacUpdater were inspected live on 2026-12-22 (E-051, E-052). Remaining live gaps: Updatest full inventory count not enumerated (tree truncated at 219); MacUpdater row enumeration truncated at 544 (1500 ms AX limit); owner was interacting with Updatest during capture (paused once, no actions taken).
- **UI P0s resolved in source:** prior doc leak and "all up to date" contradiction are fixed in source (E-061); live AppUpdater UI not re-verified because `build/` is absent.
- **New unknowns:** whether Updatest Network crowd data can be replicated serverlessly without copying proprietary data; exact Updatest "Verified installs" security model (unobservable); whether Apple Developer enrollment will be pursued (notarization abandoned per locked decision 9; affects helper activation); exact Updatest full inventory count; whether MacUpdater's 0 updates reflects genuine currency or discontinued DB staleness.
- **Audit B claims not fully reproduced:** "28 sampled MacUpdater rows / 7 Updatest rows match on-disk names" (we verified counts and visible rows, not the full sample); "ChatGPT MAS multi-track 1.2026.342 ≠ 26.1215.x" (ChatGPT is in ~/Applications; Updatest Network reports 26.1215.x; MAS multi-track not independently re-verified); "Updatest Network never supplies download links" (INFERRED from Open... semantics + strings, no direct doc quote).
- **No builds/tests/installs** were run in either audit; all runtime install/download/rollback behavior remains UNTESTED.
