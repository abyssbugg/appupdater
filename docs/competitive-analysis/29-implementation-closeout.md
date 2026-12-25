# 29 — Implementation close-out (M1–M4, T1–T20)

**Date:** 2026-12-24
**Status:** implemented, tested, release-built and live-launched; committed and pushed on `feat/updatest-parity-closeout` (PR #4).

## What shipped

### M1 — Correctness
- Comparator policy + golden fixtures (`VersionComparison`, `VersionOracle`, `ComparatorFixtureTests`, `GoldenInventoryTests`).
- Real MAS receipt detection, Sparkle newest-admissible claim, cask identity/artifact matching, Electron feed variants, GitHub bundle scan (up to 512 MB), cask index timeout 120s.
- Live CLI check verified honest verdicts across the installed inventory.

### M2 — Security / reliability
- Threat model: `27-threat-model-m2.md`.
- Code-signature probe/verifier (`CodeSignature.swift`), scanner captures signature identity + `SUPublicEDKey`, swap verifies staged signature identity.
- EdDSA verification restored in the downloader; auto-apply gate requires SHA-256 or EdDSA proof and uses the shared planner kind resolver.
- DownloadManager v2: retry/backoff for transient errors, Range resume (206/416), progress callback, computed SHA-256, partial flush, cleanup on failure (`DownloadV2Tests`).
- Quit escalation ladder: AppleScript → terminate → opt-in forceTerminate, all instances swept (`AppQuitTests`).
- Engine concurrency: sliding window (default 6), 180s deadline, partial results with honest failed verdicts (`EngineConcurrencyTests`).
- Proxy session wired into Sparkle/Electron/VendorAPI sources and CLI.
- Installability UI, Update All confirmation, relaunch option, opt-in force quit toggle, AutoApplySettingsSheet.

### M3 — UI honesty + parity
- User-facing text sanitizer (`UserFacingTextTests`), security panel sanitization.
- Settings overview sheet, menu-bar Settings routing, cask catalog freshness chip.
- Default scan roots `/Applications` + `~/Applications`; system-app badge; read-only Packages tab (Homebrew formulae + catalog search) and System tab (`softwareupdate --list`).
- Icon cache, list/box layouts, keyboard navigation, context menus, release-notes WKWebView (JS disabled, https links external), diagnostics snapshot + crash-report filename listing, settings migration check surface, paid-upgrade policy (`UpgradePolicyTests`).
- Per-app Sparkle channel override store + UI (`ChannelOverrideStoreTests`, Sparkle override tests).
- Schedule depth surfaced in UI: offline deferral + active window with validation.
- Localization: String Catalog (`Localizable.xcstrings`) compiled to en/es `Localizable.strings` and copied into the assembled app bundle.
- Built-dormant `AppUpdaterHelper` executable (T18): speaks HelperRequest/HelperResponse, always refuses honestly, never runs `installer(8)` or SMAppService.

### M4 — Differentiation
- Vendor API adapters (T19): `VendorAPISource` for Ghostty and T3 Code public GitHub Releases, `.vendor` source kind ranked above cask, channel policy, asset pick, build parse, 7 tests. ego lite deliberately excluded after live verification showed its GitHub releases are the separately-versioned ego-browser Skill package, not the app; cask remains its source. Evaluation memo: `28-vendor-api-and-network-evaluation.md`.
- Rollback UI (T20): `BackupRestore.swift` (list backups, verified restore, running-app refusal, overwrite guard, displaced-copy retention), `BackupsSheet`, AppState restore flow, 5 restore tests, CLI `backups` / `restore`.
- MAS force-update UI: explicit force-override toggle + destructive confirmation in the detail card; force decision still stages the owner-run command with warning receipts.
- Benchmark harness: `BenchmarkHarness` + CLI `benchmark` / `--benchmark` with thresholds, wired into CircleCI (`swift run appupdater-cli --benchmark`); inventory scan optimized with metadata-only signature probe (live scan 29.4s → 248ms).
- Tags: `TagStore` (persisted `tags.json`), tag badges, tag filter, context-menu tag toggles, detail-pane tag editor; 4 tests.
- Positioning README updated.

## Verification evidence

- `swift test`: **1028 tests / 95 suites passed** (`/tmp/ca-test-final2.log`), plus **two concurrent full runs both green** (`/tmp/ca-conc1.log`, `/tmp/ca-conc2.log`, exit 0:0).
- `swiftlint lint`: **0 serious errors** (271 style warnings; `/tmp/ca-lint-t20b.log`).
- `Scripts/make-app.sh release`: assembled `build/AppUpdater.app`; resource bundle present with en/es `Localizable.strings`.
- `codesign -v --strict build/AppUpdater.app`: OK.
- `plutil -lint build/AppUpdater.app/Contents/Info.plist`: OK.
- Live launch: process observed; clean quit via AppleScript; no AppUpdater crash reports.
- `swift run appupdater-cli benchmark` / `--benchmark`: exit 0, all five thresholds pass (inventory scan 248ms / 69 apps).
- `swift run appupdater-cli backups`: exit 0, lists real backups with metadata.
- `swift run appupdater-cli restore --backup <temp zip> --to <temp dir>`: exit 0, verified receipt; missing zip exits 3.
- `AppUpdaterHelper --version`: protocol 1 built dormant; invalid JSON and valid request both refuse honestly (exit 2).
- Live `check`: T3 Code Nightly resolves `0.1.18-nightly.20261223.6701` from vendor API (cask stale at `20261221.6559`); Orca update via Electron; Tern update via GitHub; Ghostty/ego lite/ByteRover/Grammarly/Rex/magpie current.

## Honest remaining limits

- No UI screenshot/visual runtime verification was performed in this session (device workspace has no remote desktop); UI changes are build-verified, unit-tested where core logic exists, and the assembled app was live-launched/quit cleanly.
- ego lite's vendor update endpoint is a custom JSON API with no public schema; it is not queried (cask remains its source).
- Ghostty's public GitHub Releases currently expose only a `tip` prerelease; the stable vendor target returns no candidate and cask remains the source.
- Privileged helper stays built-dormant (no SMAppService registration, no installer execution); PKG/vendor flows stage owner-run commands.
- Notarization remains abandoned per owner directive; release builds are ad-hoc signed with the documented Gatekeeper caveat.
- Working tree is intentionally uncommitted; no PR was opened.
