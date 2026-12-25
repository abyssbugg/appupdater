# 26 — Master Action Plan (T1–T20)

**Scope:** Professional execution plan combining Audit A (2026-12-22) and Audit B (2026-12-24). Read-only research complete; this plan is the implementation contract for the next phase. No source changes have been made.
**Evidence:** E-001–E-062; `24-combined-audit-reconciliation.md`, `25-comparator-fixture-spec.md`, `file-line-evidence.csv`.

## 1. Operating rules for execution

1. **Phases sequential, tasks parallel.** M1 must be verified before M2; within a milestone, tasks with disjoint files run in parallel.
2. **Root cause only.** No bug-on-bug patching; every fix carries a regression test (red → green).
3. **Verification gate per task:** `swift build` exit 0; `swift test` all green (nonzero count, 2 concurrent runs); `swiftlint lint` 0 errors; CLI evidence for affected apps; bundle/codesign/plutil/launch gate for release PRs.
4. **No secrets, no personal data, no competitor code/assets copied.** Observe competitor UX; never copy security models or proprietary data.
5. **Auth-touching code gets a threat-model review before implementation** (CLAUDE.md §7): signature verification, EdDSA, helper activation, auto-apply.
6. **Report honestly:** confirmed / suspected / unverified; cite file:line.

## 2. Milestone M1 — Correctness (T1–T8)

| ID | Task | Files (file:line) | Tests | Acceptance criteria |
|---|---|---|---|---|
| T1 | Comparator policy + 21-case fixture matrix | `VersionComparison.swift:12-14,45,146,211,222,237-238`; `VersionOracle.swift:53-60,103-107,124-126`; `AppcastParser.swift:84-110`; `SparkleSource.swift:30,94-97,189-192` | `ComparatorFixtureTests` (CF-01…CF-21); property tests over live corpus | All 21 cases match expected policy; demo/space/build-only/nightly decisions documented; no false positives/negatives |
| T2 | MAS receipt fix | `Scanner.swift:39,94-99` | Fixture with `Contents/_MASReceipt/receipt`; CLI on TestFlight/Windows App/Urban VPN/BlueMail/Developer | scan.json `isMacAppStore=true` for 5 apps; check shows appStore current |
| T3 | Sparkle current→current | `SparkleSource.swift:30,94-97,189-192`; `AppcastParser.swift:84-110` | SparkleSourceTests current case; CLI AdGuard/Codenotch/FreeMilk/VigilPC | All 4 current with sparkle attribution; no nil-for-current |
| T4 | Identity-first cask matching | `CaskResponse.swift:110-115,134,188-205` | Orca (com.stablyai.orca vs com.plotly.orca), Muse, Telegram fixtures | Orca update 1.4.319 via Electron/GitHub; Muse current via sparkle 18.2; Telegram correct |
| T5 | Cask artifact + feed coverage | `CaskResponse.swift:42-50,110-115`; `FeedDerivation.swift:41-42` | Grammarly object target + feed; ExpressVPN installer artifact; FeedDerivationTests | Grammarly current via sparkle 1.219.1; ExpressVPN current via cask 14.4.0 |
| T6 | Electron variants + explicit outcomes | `ElectronSource.swift:17-21,163-188` | ElectronSourceTests variants; ByteRover live | Try latest-mac.yml/-arm64/-universal/RELEASES.json; 404 → explicit failure/attribution; ByteRover current or explicit reason |
| T7 | GitHub bundle-link discovery | `GithubSource.swift:24-26` | GithubSourceTests; Tern/magpie live | Tern and magpie current via GitHub (magpie 0.1.7117) |
| T8 | Golden 65-app inventory suite | `Tests/AppUpdaterCoreTests/GoldenInventoryTests.swift` (new) | 65-app fixture + synthetic edge bundles | CI catches verdict regressions; zero false positives/negatives; unknown only for no-source apps |

**M1 exit:** live check on this Mac matches or beats Updatest/MacUpdater on the 65-app inventory (no false positives; no missed updates among public sources; unknown only for no-source apps).

## 3. Milestone M2 — Security + reliability (T9–T14)

| ID | Task | Files (file:line) | Tests | Acceptance criteria |
|---|---|---|---|---|
| T9 | Code-signature/team-ID verification | `Scanner.swift` (capture team ID/designated requirement); `JMSU.swift:29,73-86,162`; `Deploy.swift` | Signed/unsigned/tampered/ad-hoc fixtures | Downloaded app signature/team ID matches installed app; mismatch refused with reason; receipt records facts |
| T10 | EdDSA + Sparkle SHA-256 | `Download.swift:22-24`; `SparkleSource.swift:111`; `InstallPlanner.swift:74-75` | EdDSA valid/tampered/missing fixtures; Sparkle artifact SHA-256 | Valid passes; tampered refused; missing marked unverified; Sparkle installable when verified |
| T11 | Installability-aware UI + Update All confirmation + relaunch | `MainShared.swift:115`; `AppListPane.swift:153,338`; `AppState+Install.swift`; `AppQuit.swift` relaunch seam | UI tests; InstallCoordinatorTests | Update… disabled/annotated with reason when not installable; Update All asks confirmation; relaunch option works |
| T12 | Auto-apply UI + gate hardening | `AutoApplyGate.swift`; `AutoApplySettings.swift`; `AppState+Decision14.swift:27,49-50`; new settings view | AutoApplyTests + UI tests | Global master OFF + per-app opt-in OFF default; receipt view; gate checks sha256, URL kind via `InstallPlanner.kind(from:)`, user-space only, battery/offline/running |
| T13 | DownloadManager v2 | `Download.swift:42-52,74-103` | Retry/backoff/resume/progress tests with stub URLProtocol | Retry with backoff; resume where server supports; progress reported; no partial artifacts left |
| T14 | Quit escalation ladder + multi-instance + concurrency cap/deadline + proxy | `AppQuit.swift:50-68,218-226`; `UpdateCheckEngine.swift:145-151`; `CaskIndexStore.swift:143-149`; `AppState+GlueSupport.swift:172,175` | AppQuitTests; timeout tests; proxy tests | AppleScript quit → terminate → forceTerminate (opt-in) with receipt; all instances swept; bounded concurrency + overall deadline; partial results; proxy on all sources |

**M2 exit:** security floor enforced end-to-end; auto-apply consent boundary complete; check completes within deadline under stalled network; quit/relaunch reliable.

## 4. Milestone M3 — UI honesty + parity (T15–T18)

| ID | Task | Files (file:line) | Tests | Acceptance criteria |
|---|---|---|---|---|
| T15 | UI honesty + menu bar + per-row source + footer | `SecurityPanelCard.swift:166-205`; `AppListPane.swift:225-236,330`; `MenuBarView.swift:22,48,71,88-90`; `MainWindowView.swift:192-195` | UI copy tests; menu-bar tests | No doc leaks; summary matches row states; count badge + pending submenu; single Quit; Settings opens sheet; per-row source + inline Update; freshness footer |
| T16 | Scan roots + system apps + Packages/System tabs | `AppState.swift:311`; `Main.swift:304-310`; `ScanLocations.swift`; `BrewFormulaIndexStore.swift`; new SystemUpdateSource | ScanLocationTests; Packages/System UI tests | ~/Applications scanned by default; Safari/system apps classified; Packages tab (formulae) + System tab (gdmf/swscan or explicit out-of-scope) |
| T17 | Power features + polish | Views; `RuleStore.swift`; `ScheduleSettingsView.swift:43-45,118,164`; `SettingsMigration.swift`; new String Catalog | UI tests; accessibility audit | Layout modes; keyboard/context menus; icon cache; release notes webview; migration assistant; paid-upgrade policy; channel override; schedule depth surfaced; localization; crash reporting/diagnostics |
| T18 | Privileged helper executable + SMAppService | `Package.swift`; `Core/PrivilegedHelper/*` | HelperProtocol/ActivationGate/InstallService tests; threat-model review | Helper target builds; signature/certificate activation gate; PKG/privileged staged-only for auto-apply |

**M3 exit:** feature matrix parity rows Yes; no honesty contradictions; accessibility audit clean.

## 5. Milestone M4 — Differentiation (T19–T20)

| ID | Task | Files | Tests | Acceptance criteria |
|---|---|---|---|---|
| T19 | Vendor API adapters + Updatest Network equivalent evaluation | New `UpdateSources/VendorAPI/`; docs | Vendor API tests; evaluation memo | Ghostty/T3 Code/ego lite parity; serverless equivalent evaluated without copying proprietary data |
| T20 | Rollback UI + MAS force-update UI + benchmark harness + advanced filters/tags/ignores + positioning | `Backup.swift`; `MASAdopt.swift`; `Main.swift`; `RuleStore.swift`; README | Restore tests; benchmark CI; UI tests | Restore from backup; MAS→vendor replacement staged; CLI --benchmark thresholds; filters/tags/ignores; positioning updated |

**M4 exit:** differentiation pillars shipped; release gates green.

## 6. Sequencing

```mermaid
flowchart LR
  M1[M1 Correctness T1-T8] --> M2[M2 Security+Reliability T9-T14]
  M2 --> M3[M3 UI Honesty+Parity T15-T18]
  M3 --> M4[M4 Differentiation T19-T20]
  T1 --> T8
  T2 --> T16
  T9 --> T12
  T10 --> T11
  T13 --> T14
```

- T1 first: comparator is the trust core; T2/T3/T4/T5/T6/T7 can run in parallel (disjoint files).
- T8 after T1–T7.
- T9/T10 before T11/T12; T13/T14 parallel.
- T15 can start in parallel with M1 (view-layer only).
- T16 depends on T2 (MAS) and T8 (golden inventory).

## 7. Effort estimate (indicative)

| Milestone | Tasks | Estimate |
|---|---|---|
| M1 Correctness | T1–T8 | 2–3 weeks |
| M2 Security + reliability | T9–T14 | 2–3 weeks |
| M3 UI honesty + parity | T15–T18 | 3–4 weeks |
| M4 Differentiation | T19–T20 | 2–3 weeks |
| **Total** | **20 tasks** | **9–13 weeks** |

## 8. Risk register

| Risk | Likelihood | Impact | Mitigation |
|---|---|---|---|
| Signature verification rejects legitimate ad-hoc/vendor apps | Medium | High | Match installed app's team ID/designated requirement; explicit owner override with receipt; fixtures |
| EdDSA missing on some feeds | Medium | Medium | Mark unverified; require owner confirmation; never silently install |
| Stricter cask matching increases unknowns | Medium | Medium | Evidence chain + explicit unsupported reasons; golden inventory tests |
| Demo/channel policy wrong for users | Medium | Medium | Owner decision; label paid upgrade; configurable policy |
| Updatest Network data cannot be replicated serverlessly | High | Medium | Vendor API adapters + manual pins; document gap; never copy proprietary data |
| Network stalls in CI | Medium | Medium | Stub URLProtocol; deadline tests; no live network in unit tests |
| Helper activation requires Developer ID | Medium | Medium | Owner decision on enrollment; keep ad-hoc distribution caveat |
| Scope creep in M3 | High | Medium | Freeze M3 scope; defer M4 items |

## 9. Definition of done (per task)

1. Root cause fixed; no workaround.
2. Regression test red → green.
3. `swift build`, `swift test` (all suites, 2 concurrent runs), `swiftlint lint` (0 errors) green.
4. CLI evidence captured for affected apps (scan/check/install dry-run).
5. Golden inventory suite green.
6. Docs updated (AGENTS.md gotcha ledger if durable; README/feature docs; evidence register).
7. No secrets/personal data; no competitor code/assets copied.

## 10. Immediate next actions (after owner sign-off)

1. Approve policy decisions in `25-comparator-fixture-spec.md` §3 (demo, channel words, space labels, build-only, numeric prerelease, unparseable installed).
2. Start T1 (comparator fixtures + fixes) and T2 (MAS receipt) in parallel.
3. Add T8 golden inventory harness early so every subsequent fix is measured against live verdicts.
4. Schedule threat-model review for T9/T10/T12/T18 before implementation.
5. Re-run live three-way comparison after M1 to prove parity/beat on the 65-app inventory.

## 11. Confidence

- VERIFIED: current gaps and file:line citations (E-019, E-053–E-062).
- ESTIMATE: effort ranges are indicative, not measured.
- UNKNOWN: vendor API availability; Updatest Network replication feasibility; owner policy decisions.
