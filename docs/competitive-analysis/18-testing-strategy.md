# 18 — Testing Strategy (Phase 15)

**Scope:** Current test coverage, gaps, and recommended testing strategy for AppUpdater, informed by competitor behavior and the 65-app inventory.
**Evidence:** E-011, E-013–E-020, E-028, E-038

## 1. Current test state

- **920 tests in 80 suites passed** (61.3 s) on HEAD `2bb02f9` (E-028).
- 60 test files, 22,772 lines; Swift Testing (`@Test`, `#expect`) because XCTest discovery is broken on this toolchain (gotcha ledger).
- Strengths: hermetic real-disk install fixtures, HTTPS redirect floor, refusal paths, schedule snapshot-arrival waits, unique per-process temp roots, concurrency-proven (2 concurrent full runs green).
- Weaknesses: no tests for the verified P0/P1 bugs; no UI tests; no timeout/cancellation tests; no signature/EdDSA fixtures; no duplicate bundle-ID fixture; no golden inventory suite; no benchmark harness.

## 2. Test matrix

Machine-readable copy: [test-matrix.csv](test-matrix.csv).

| Area | Test Suite/File | Coverage | Status | Gap/Priority | Evidence |
|---|---|---|---|---|---|
| Scan | ScannerTests.swift | Bundle parsing, Info.plist fixups, MAS receipt (missing real path) | Existing; gap | P0: add real receipt fixture | E-028,E-018 |
| Scan | ScanLocationTests.swift | Scan roots and custom locations | Existing | P2: ~/Applications default, system app classification | E-028 |
| Scan | FeedDerivationTests.swift / FeedDerivationEngineTests.swift | AppCenter/DevMate/Hockey derivation | Existing; gap | P1: Sparkle.framework/known-feed/binary scan | E-028,E-016 |
| Scan | FileSystemMonitorTests.swift | FSEvents inventory refresh | Existing | — | E-028 |
| Scan | InfoProbeTests (in ScannerTests) | Info.plist probing | Existing | — | E-028 |
| Engine | IntegrationTests.swift | End-to-end check flows | Existing; gap | P0: MAS/Sparkle current/Orca/Parallels cases | E-028 |
| Engine | CheckCacheStoreTests.swift | Check cache | Existing | — | E-028 |
| Engine | CheckCarryOverTests.swift | Carry-over across scans | Existing | — | E-028 |
| Engine | LiveFalsePositiveTests.swift | Live false-positive guards | Existing; gap | P0: add Orca/Muse/Brave/Parallels | E-028 |
| Versioning | VersionOracleTests.swift | Numeric, zero-fill, leading zeros, suffix chain, hyphen, v prefix, garbage, overflow, precedence | Existing; gap | P1: Parallels hyphen-build, Brave scheme, demo policy, numeric prerelease, Sparkle build-only | E-028 |
| Versioning | CaskVersionTests.swift | Comma split, stable channel | Existing; gap | P1: hyphen-build, Brave | E-028 |
| Versioning | VersionShortfallNoteTests.swift | Post-install shortfall note | Existing | — | E-028 |
| Sources/Cask | CaskSourceTests.swift | Per-token cask source, contradiction checks | Existing; gap | P0: Orca/Muse exact bundle-ID | E-028 |
| Sources/Cask | CaskIndexTests.swift | Whole-index matching | Existing; gap | P0: Orca/Muse; P1: ExpressVPN installer artifact | E-028 |
| Sources/Cask | CaskDocumentClientParityTests.swift | Cask document client parity | Existing | — | E-028 |
| Sources/Cask | CaskPkgClaimTests.swift | PKG cask claims | Existing | — | E-028 |
| Sources/Sparkle | SparkleSourceTests.swift | Appcast parsing, channel selection, current→nil | Existing; gap | P0: current→current; P1: build-only, EdDSA metadata | E-028 |
| Sources/MAS | MASSourceTests.swift | iTunes lookup, MAS source | Existing; gap | P0: end-to-end with real receipt | E-028 |
| Sources/GitHub | GithubSourceTests.swift | GitHub releases | Existing; gap | P1: bundle-link discovery (Tern) | E-028 |
| Sources/Electron | ElectronSourceTests.swift | app-update.yml, latest-mac.yml, asar | Existing; gap | P1: arm64/universal/RELEASES.json, 404 attribution | E-028 |
| Sources/Manual | ManualSourceTests.swift | Manual pins, no fallback | Existing | — | E-028 |
| Candidates | CandidateFilterTests.swift | Candidate filtering, Mach-O arch | Existing | — | E-028 |
| Installer | InstallPlannerTests.swift | Plan derivation, kind(from:) | Existing | — | E-028 |
| Installer | InstallCoordinatorTests.swift | Hermetic real-disk apply, backup, refusal, hijack | Existing; gap | P1: relaunch, signature verification, EdDSA | E-028 |
| Installer | DownloadTests.swift | HTTPS-only, redirects, SHA-256 | Existing; gap | P0: EdDSA; P1: proxy | E-028 |
| Installer | HTTPSRedirectFloorTests.swift | Redirect floor | Existing | — | E-028 |
| Installer | BackupTests.swift | Backup/restore, retention | Existing | — | E-028 |
| Installer | DeployTests.swift | Deploy/swap | Existing; gap | P0: signature/team-ID verification | E-028 |
| Installer | AppQuitTests.swift | Quit running app | Existing | — | E-028 |
| Installer | MASAdoptTests.swift | MAS adoption | Existing | — | E-028 |
| Installer | VerifiedInstallLedgerTests.swift | Install ledger | Existing | — | E-028 |
| AutoApply | AutoApplyTests.swift | Gate/settings/outcomes | Existing; gap | P0: UI wiring, sha256/query-hint checks | E-028 |
| Schedule | ScheduleEngineTests.swift | Scheduled fires, catch-up, battery | Existing; gap | P1: offline deferral/active window surfaced | E-028 |
| Schedule | ScheduleFileStoreTests.swift | Schedule persistence | Existing | — | E-028 |
| Schedule | RuleStoreTests.swift | Rules persistence | Existing; gap | P1: duplicate bundle-ID rules | E-028 |
| Rules | RulePackWiringTests.swift / SignedRulePackTests.swift | Signed rule packs | Existing | — | E-028 |
| Brew | BrewDoctorTests.swift / BrewFormulaIndexStoreTests.swift / BrewPinsTests.swift / BrewPinWatcherTests.swift | Homebrew diagnostics/formula index/pins | Existing | P2: Packages tab/non-app software | E-028 |
| Networking | ProxySubsystemTests.swift | Proxy config/settings/monitor | Existing; gap | P1: proxy applied to Sparkle/Electron | E-028 |
| Notifications | NotificationActionTests.swift / NotificationDeciderTests.swift / NotificationNamesTests.swift | Notifications/actions | Existing | — | E-028 |
| SecurityPanel | SecPanelParseTests.swift / SecurityPanelLiveTests.swift | Security panel probes | Existing | — | E-028 |
| Storefront | StorefrontTests.swift / IOSAppOnMacTests.swift / SetappSupportTests.swift | Storefront/iOS-on-Mac/Setapp | Existing | — | E-028 |
| VendorWatch | VendorWatchTests.swift | Vendor installer staging/post-install rescan | Existing | — | E-028 |
| Terminal | TerminalScriptTests.swift | Terminal script builder | Existing | — | E-028 |
| PrivilegedHelper | HelperProtocolTests.swift / HelperActivationGateTests.swift / HelperInstallServiceTests.swift | Helper protocol/gate/service | Existing; gap | P2: helper executable target | E-028 |
| Migration | MigrationTests.swift | Settings migration | Existing | — | E-028 |
| UI | ListViewModelTests.swift / MenuDataTests.swift | List/menu view models | Existing; gap | P1: menu-bar badge/submenu, installability-aware rows | E-028 |
| UI | GlueWireJSONTests.swift | Glue JSON wiring | Existing | — | E-028 |
| UI | UI view tests (views) | SwiftUI views | Gap | P1: honesty P0s, auto-apply UI, schedule depth, Update All confirmation | E-009,E-019 |
| Performance | Benchmark harness | Scan/check/install timings | Gap | P2: add CLI --benchmark + CI | E-020 |
| Reliability | Timeout/cancellation tests | Stalled network, partial results | Gap | P1: add stalled URLProtocol tests | E-020 |
| Reliability | Duplicate bundle-ID fixture | Two copies same bundle ID | Gap | P1: add | E-019 |
| Security | Signature/EdDSA fixtures | Signed/unsigned/tampered artifacts | Gap | P0: add | E-019 |
| Regression | Golden 65-app inventory | Real-world verdicts | Gap | P1: add golden suite | E-013 |

## 3. Recommended test pyramid

### 3.1 Unit tests (fast, deterministic)
- **Versioning:** property-based tests over a corpus of real version strings (from this inventory + cask JSON + appcast samples); vendor adapters (Brave, Parallels, Warp, 1Password, Signal, T3); demo/trial policy; numeric prerelease; build-only.
- **Sources:** each source returns typed `SourceOutcome`; fixtures for MAS receipt, Sparkle current/build-only/channel/EdDSA, cask object target/installer artifact/exact bundle ID, Electron variants/404, GitHub bundle links, manual pin exclusivity.
- **Matching:** identity-first matching table tests (bundle ID exact, team ID, homepage, name-only contradiction); Orca/Muse/Telegram/Parallels/Brave/Grammarly/ExpressVPN fixtures.
- **Engine:** deadline/cancellation with stalled URLProtocol; partial results; proxy injection; verdict derivation truth table.

### 3.2 Integration tests (hermetic, real disk)
- InstallCoordinator: signed/unsigned/tampered artifacts; EdDSA valid/tampered/missing; backup/restore; relaunch; post-scan shortfall; refusal paths byte-identical.
- Auto-apply: all gate combinations (global OFF/ON × per-app OFF/ON × sha256 missing × query-hint URL × battery/offline/running × privileged path).
- Schedule: offline deferral, active window, catch-up, battery.
- Duplicate bundle IDs: two copies in different folders, independent rules/install/selection.

### 3.3 Golden inventory tests
- Fixture set of 65 real apps (metadata only, no binaries) + synthetic edge bundles; expected verdicts/sources; run in CI without network (stubbed responses).
- Assert: no false positives, no false negatives, unknown only for no-source apps; source attribution matches expected.

### 3.4 UI tests
- Honesty: no internal doc references; "all up to date" only when all checked current; "not checked" distinct.
- Menu bar: count badge, pending submenu, single Quit, Settings opens sheet.
- Main window: per-row source, installability-aware Update button, Update All confirmation, source-freshness footer, keyboard nav/context menus.
- Settings: auto-apply global/per-app/receipt, schedule depth, locations, proxy, rules, brew pins, helper status.
- Accessibility audit: labels, traits, focus noise.

### 3.5 Performance/benchmark tests
- CLI `--benchmark`: scan, check warm/cold, install plan; CI thresholds (e.g., scan <2 s, check warm <10 s, cold <30 s on healthy network).
- Memory/CPU sampling via `ps`/Instruments in a manual or scheduled job.

### 3.6 Security tests
- HTTPS redirect floor (existing) + proxy.
- SHA-256 mismatch refusal.
- EdDSA valid/tampered/missing.
- Code-signature/team-ID match/mismatch/ad-hoc.
- Helper activation gate: signature/certificate kinds, refusal reasons.
- Auto-apply gate re-validation at execution.

## 4. Test data strategy

- **Synthetic bundles** for MAS receipt, Sparkle appcast, Electron app-update.yml/asar, cask JSON shapes; never depend on live network in unit tests.
- **Recorded fixtures** from this analysis (cask JSON for Orca/Muse/ExpressVPN/Grammarly, appcast XML for Grammarly/AdGuard, app-update.yml for ByteRover) stored under `Tests/Fixtures/` with provenance comments.
- **No personal data** in fixtures (no serials, emails, license keys).
- **Live smoke tests** separate from unit suite (opt-in env var), covering the 65-app inventory.

## 5. CI gates

1. `swift build` exit 0.
2. `swift test` all green, nonzero test count, 2 concurrent runs green (flake-proof).
3. `swiftlint lint` 0 error-severity hits.
4. Golden inventory suite green.
5. Benchmark thresholds (non-blocking initially, then blocking).
6. `Scripts/make-app.sh release` + codesign/plutil/launch gate for release PRs.

## 6. Coverage targets

| Area | Target |
|---|---|
| Versioning | ≥95% line/branch; property tests |
| Sources | ≥90%; every source outcome path |
| Installer | ≥90%; every refusal/verification path |
| Auto-apply | 100% gate combinations |
| UI view models | ≥85% |
| UI views | Key flows via UI tests |
| Engine | ≥90%; timeout/cancellation paths |

## 7. Confidence

- VERIFIED: current test count/suites and existing suite names (E-028).
- GAP: missing tests listed above are verified by source/test-file review.
- UNKNOWN: exact per-suite test counts (not enumerated in this pass).
