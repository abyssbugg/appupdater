# 12 — AppUpdater Own-Application Architecture (Phase 11)

**Scope:** Structural review of the AppUpdater repository at HEAD `2bb02f9`: targets, modules, data flow, persistence, concurrency, security boundaries, and dependencies.
**Evidence:** E-011, E-019, E-028, E-029, E-033, E-037, E-038

## 1. Repository shape

| Metric | Value |
|---|---|
| HEAD | `2bb02f9` (clean worktree at analysis start) |
| Sources | 28,753 lines across 3 targets |
| Tests | 22,772 lines, 60 test files, 920 tests / 80 suites (61.3 s) |
| Dependencies | Sparkle 2.10.1 only (exact pin; self-update only) |
| Platforms | macOS 15.0+ |
| Toolchain | swift-tools-version 6.3; Swift 6.4.4 / Xcode 27.3 |
| Build artifacts | `build/` absent (not assembled this session) |

### Targets (Package.swift)

1. **AppUpdaterCore** (library, dependency-free by design) — engine, sources, installer, schedule, rules, security panel, storefront, proxy, notifications, privileged-helper protocol/gate, terminal, vendor watch, migration, UI view-models.
2. **AppUpdaterApp** (executable, depends on Core + Sparkle) — SwiftUI/AppKit shell, AppState orchestrator, views, menu bar, settings sheets, self-update.
3. **appupdater-cli** (executable, depends on Core) — `scan`, `check`, `install` (dry-run + `--apply`), `security`, `brew-*`, `proxy` commands; honest JSON reports.
4. **AppUpdaterCoreTests** — Swift Testing suites (XCTest discovery broken on this toolchain, gotcha ledger).

## 2. Core module map

| Area | Files (lines) | Responsibility |
|---|---|---|
| **Model** | `AppModels.swift` (147), `ScheduleStore.swift` (210), `UpdateSource.swift` (13) | `InstalledApp`, `UpdateInfo`, `UpdateCheck`, `CheckSourceFailure`, schedule models, source kind enum |
| **Scan** | `Scanner.swift` (125), `ScanLocations.swift` (398), `FeedDerivation.swift` (397), `FileSystemMonitor.swift` (647), `InfoProbe.swift` (46) | Bundle enumeration, Info.plist parsing, scan roots, FSEvents inventory refresh, derived Sparkle feeds (AppCenter/DevMate/Hockey) |
| **Engine** | `UpdateCheckEngine.swift` (255), `CheckCacheStore.swift` (73), `CheckCarryOver.swift` (69) | Runs sources per app, manual-pin exclusivity, derived-feed fallback, verdict resolution, check cache/carry-over |
| **Versioning** | `VersionComparison.swift` (240), `VersionOracle.swift` (168) | `AppVersion`, `CaskVersion`, oracle precedence and strictly-greater gate |
| **Candidates** | `CandidateFilter.swift` (739) | Candidate filtering, Mach-O arch parsing/report, verdict outcomes |
| **Sources** | `Cask/` (CaskAliases 184, CaskDocumentClient 145, CaskIndexSource 72, CaskIndexStore 507, CaskResponse 308, CaskSource 191, CaskVersion 37); `Sparkle/` (AppcastParser 528, SparkleSource 210); `MAS/` (ITunesLookup 145, MASSource 64); `GitHub/GithubSource.swift` (559); `Electron/` (AsarReader 178, ElectronSource 502, ElectronYaml 296) | Source strategies |
| **Manual** | `ManualSourceResolver.swift` (185), `ManualSourceStore.swift` (394) | Owner-attested pins (github repo or cask token), no builtin fallback |
| **Installer** | `InstallPlanner.swift` (119), `InstallCoordinator.swift` (522), `Download.swift` (291), `Checksum.swift` (53), `Backup.swift` (536), `Deploy.swift` (224), `JMSU.swift` (202), `AppQuit.swift` (269), `InstallModels.swift` (203), `MASAdopt.swift` (352), `VerifiedInstallLedger.swift` (133) | Plan → download → verify → backup → quit → swap → relaunch → post-scan; MAS adoption; ledger |
| **AutoApply** | `AutoApplyGate.swift` (428), `AutoApplySettings.swift` (192), `AutoApplyOutcome.swift` (81) | Decision-14 consent gates, settings store, outcomes |
| **Schedule** | `ScheduleEngine.swift` (500), `ScheduleFileStore.swift` (138), `RuleStore.swift` (449) | Scheduled checks, catch-up, battery/offline gates, per-app rules |
| **Rules** | `RulePackStore.swift` (236), `SignedRulePack.swift` (435) | Signed rule packs |
| **Brew** | `BrewDoctor.swift` (238), `BrewFormulaIndexStore.swift` (368), `BrewPins.swift` (288) | Homebrew diagnostics, formula index, brew pins |
| **PrivilegedHelper** | `HelperProtocol.swift` (306), `HelperActivationGate.swift` (518), `HelperInstallService.swift` (268) | XPC protocol, signature/certificate activation gate, install service — **no helper executable target in Package.swift** |
| **Networking** | `ProxyConfiguration.swift` (405), `ProxySettings.swift` (280), `SystemProxyMonitor.swift` (785) | Proxy config, settings, system proxy monitoring |
| **Notifications** | `NotificationActionIDs.swift` (78), `NotificationActionPlanner.swift` (112), `NotificationActionRouter.swift` (87), `NotificationDecider.swift` (91), `NotificationNames.swift` (97) | Local notifications and action routing |
| **SecurityPanel** | `SecInspector.swift` (514), `SecReport.swift` (164) | Signature, Gatekeeper, receipt, artifact probes |
| **Storefront** | `Storefront.swift` (234), `IOSAppOnMac.swift` (637), `SetappSupport.swift` (127) | Storefront exclusion list, iOS-on-Mac, Setapp |
| **VendorWatch** | `PostInstallRescan.swift` (284), `VendorInstallerFlow.swift` (258) | Vendor installer staging/classification, post-install rescan |
| **Terminal** | `TerminalEmulator.swift` (254), `TerminalScriptBuilder.swift` (207) | Terminal command generation/emulation for staged owner commands |
| **Migration** | `SettingsMigration.swift` (299) | Settings migration |
| **UI (core)** | `ListViewModel.swift` (380), `MenuData.swift` (272) | List state, menu data |

## 3. App shell map

| Area | Files (lines) | Responsibility |
|---|---|---|
| State | `AppState.swift` (986), `AppState+Adopt.swift` (35), `+CheckCache.swift` (58), `+Decision14.swift` (111), `+GlueSupport.swift` (280), `+Install.swift` (66), `+Polish.swift` (173), `AppUIStateStores.swift` (212) | Orchestrator: scan, check, install, schedule, auto-apply, notifications, proxy, rules |
| App | `AppUpdaterApp.swift` (76), `SelfUpdateCoordinator.swift` (30), `SeamRouter.swift` (68), `ProxySession.swift` (143), `NotificationResponseDelegate.swift` (61) | Scenes, Sparkle self-update, seams, proxy session, notification delegate |
| Views | `Main/MainWindowView.swift` (306), `AppListPane.swift` (387), `AppDetailPane.swift` (436), `DetailUpdateStatus.swift` (98), `MainShared.swift` (157), `MenuBarView.swift` (117), `ScheduleSettingsView.swift` (167), `SecurityPanelCard.swift` (455), `GluePanels.swift` (427), `BrewPinsSheet.swift` (380), `HelperStatusSheet.swift` (112), `LocationSettingsView.swift` (188), `ManualSourceSheet.swift` (258), `ProxySettingsSheet.swift` (419), `RulePacksSheet.swift` (104), `WelcomeTourView.swift` (102) | UI surfaces |
| CLI | `Main.swift` (727), `GlueCLI.swift` (668) | Command parsing, JSON reports, glue commands |

## 4. Data flow

```mermaid
flowchart LR
  A[Scan roots] --> B[Scanner]
  B --> C[InstalledApp list]
  C --> D[UpdateCheckEngine]
  D --> E[ManualSourceResolver]
  D --> F[MASSource]
  D --> G[CaskIndexSource / CaskSource]
  D --> H[SparkleSource + FeedDerivation]
  D --> I[GithubSource]
  D --> J[ElectronSource]
  E & F & G & H & I & J --> K[Candidates]
  K --> L[VersionOracle]
  L --> M[UpdateCheck verdict]
  M --> N[AppState / ListViewModel]
  N --> O[MainWindowView / MenuBarView]
  M --> P[InstallPlanner]
  P --> Q[InstallCoordinator]
  Q --> R[Download + Checksum]
  R --> S[Backup]
  S --> T[AppQuit]
  T --> U[JMSU swap]
  U --> V[PostInstallRescan + receipt]
```

## 5. Persistence and state

| Store | Location | Notes |
|---|---|---|
| Cask index cache | `~/Library/Application Support/AppUpdater/cask.json` | ETag revalidation; 15 s connect / 300 s resource timeouts |
| Check cache | `CheckCacheStore` (in-memory/file) | Carry-over across scans |
| Schedule | `ScheduleFileStore` (`schedule.json`) | lastFireAt, lastFireWasCatchUp, appsChecked |
| Rules | `RuleStore` (`rules.json`) | Atomic save via stage-then-swap |
| Manual sources | `manual_sources.json` | Owner pins |
| Auto-apply settings | `AutoApplySettingsStore` | Global + per-app opt-in, default OFF |
| Verified install ledger | `VerifiedInstallLedger` | Install receipts |
| Backups | Backup directory | Retention default 3 |
| Proxy settings | `ProxySettings` | Applied via `ProxySession` (not all sources) |
| Brew pins | `BrewPins` | Homebrew formula pins |

## 6. Concurrency and isolation

- Swift 6 strict concurrency; `Sendable` models; actors for stores (`CaskIndexStore`, `BrewFormulaIndexStore`).
- `UpdateCheckEngine.checkAll` uses a TaskGroup awaiting all app checks — no overall deadline/cancellation (E-019, E-020).
- `ScheduleEngine` emits snapshots via AsyncStream; tests wait for snapshot arrival (gotcha ledger).
- `AppState` is `@MainActor`; install work hops to background tasks; UI state via stores.
- `FileSystemMonitor` FSEvents refresh is inventory-only (locked decision 13).

## 7. Security architecture

| Boundary | Implementation | Gap |
|---|---|---|
| HTTPS-only | Per-task redirect delegate + final URL scheme check | Proxy not applied to Sparkle/Electron |
| Artifact integrity | SHA-256 required | EdDSA not implemented; Sparkle detect-only |
| App authenticity | None | No `SecStaticCode`/team-ID check; `signatureTeamID` nil |
| Privileged ops | Helper protocol + activation gate + install service in Core; no helper executable target; PKG/privileged staged only | Phase 2 incomplete |
| Auto-apply consent | Global + per-app opt-in default OFF; gate exists | Not wired to UI; gate lacks sha256/query-hint checks |
| Manual pins | Owner attestation, no fallback | — |
| Rule packs | Signed rule packs | — |
| Terminal commands | Per-use consent, script builder | — |
| Self-update | Sparkle 2.10.1, EdDSA public key | — |

## 8. Architecture strengths

1. **Clean separation**: Core is dependency-free and testable; App and CLI are thin shells.
2. **Honest modeling**: `UpdateInfo` carries source, provenance, detail, sha256, minimum OS; failures are first-class; verdicts distinguish current/update/unknown.
3. **Safety-first installer**: planner/executor split, shared `kind(from:)`, backups, receipts, refusal exit codes, hermetic real-disk tests.
4. **Deep domain coverage**: storefront, Setapp, iOS-on-Mac, MAS adoption, vendor watch, brew pins, signed rule packs, proxy subsystem, notifications, security panel — beyond both competitors in transparency.
5. **Strong test discipline**: 920 tests/80 suites, concurrency-proven, gotcha ledger encoded in AGENTS.md.

## 9. Architecture weaknesses

1. **Source coverage gaps** (MAS receipt, Sparkle nil, cask matching, Electron variants, GitHub discovery, feed derivation).
2. **No overall check deadline**; cask revalidation can stall checks.
3. **Security floor incomplete**: EdDSA and code-signature verification missing; helper not executable yet.
4. **Auto-apply half-wired**: core exists, UI missing, gate incomplete.
5. **Duplicate bundle-ID identity model**: keying by bundleIdentifier instead of row/path.
6. **UI state drift**: P0 honesty/leak issues observed; settings copy contradicts behavior.
7. **No telemetry/crash reporting**; no localization; no icon cache.
8. **Competitor parity gaps**: Packages tab, non-app software, layout modes, per-app channel override, paid-upgrade policy, migration assistant.

## 10. Confidence

- VERIFIED: file inventory, line counts, Package.swift, module signatures, test count (E-011, E-028, E-038).
- INFERRED: some runtime interactions (e.g., exact AppState wiring) from source reading.
- UNKNOWN: helper executable build status outside Package.swift; runtime behavior not exercised this session.
