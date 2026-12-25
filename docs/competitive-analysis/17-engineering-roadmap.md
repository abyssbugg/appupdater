# 17 — Engineering Roadmap (Phase 14)

**Scope:** Sequenced implementation roadmap to close P0/P1 gaps, reach parity, and differentiate. No code changes made in this analysis.
**Evidence:** E-011, E-013–E-020, E-028, E-038; `15-gap-analysis.md`, `16-target-architecture.md`

## 1. Roadmap principles

- **Correctness and security first** (P0), then reliability, then UI honesty/wiring, then parity, then differentiation.
- Each workstream ends with regression tests and a verification gate (swift build/test/lint + CLI evidence).
- No source changes until this analysis is accepted (per user instruction).
- Keep Core dependency-free; Sparkle self-update only.

## 2. Milestones

### M0 — Analysis sign-off (current)
- Deliver 24 docs + 5 CSVs + progress file; no source changes.
- Exit: user reviews findings and approves roadmap.

### M1 — Correctness P0 (target: 1–2 weeks)
| Item | Scope | Tests | Exit criteria |
|---|---|---|---|
| M1.1 MAS receipt fix | Scanner path `receipt` + fallback; verify MASSource runs | Fixture with real receipt layout; CLI check on TestFlight/Windows App/Urban VPN/BlueMail/Developer | All 5 show appStore current; scan.json has isMacAppStore=true |
| M1.2 Sparkle current→current | Source returns newest admissible item; oracle classifies | SparkleSourceTests current case; CLI on AdGuard/Codenotch/FreeMilk/VigilPC | All 4 current with sparkle source |
| M1.3 Orca cask mismatch | Exact bundle-ID match; no lower-version cask suppression without contradiction; team-ID/homepage evidence | Orca fixture (com.stablyai.orca vs com.plotly.orca); CLI check Orca | Orca shows update 1.4.319 (or latest) via Electron/GitHub |
| M1.4 Muse wrong cask | Exact bundle-ID match when declared; prefer Sparkle when feed exists | Muse fixture | Muse current via sparkle 18.2, not cask 4.0 |
| M1.5 Parallels hyphen build | Normalize cask `X.Y.Z-BUILD`; short/build separation | Parallels fixture; VersionOracleTests | Parallels current |
| M1.6 Brave scheme | Vendor adapter | Brave fixture | Brave current; simulated 1.102 update detected |
| M1.7 Grammarly target + feed | Parse object targets; known-feed derivation/binary scan | Grammarly fixture; FeedDerivationTests | Grammarly current via sparkle 1.219.1 |
| M1.8 ExpressVPN installer artifact | Recognize installer artifact app names | ExpressVPN fixture | ExpressVPN current via cask 14.4.0 |
| M1.9 ByteRover Electron variants | Try arm64/universal/RELEASES.json; explicit failure/attribution | ElectronSourceTests variants; ByteRover live | ByteRover current via electron (or explicit reason) |
| M1.10 Tern GitHub discovery | Bundle link scan | GithubSourceTests; Tern live | Tern current via gitHub 1.0.2/1.0.1 |
| M1.11 Sparkle build-only | Select by short, build tiebreak | AppcastParserTests | Build-only update detected |
| M1.12 Duplicate bundle IDs | Row ID = path; rules/install keyed by row | Duplicate fixture | Two copies independent |

### M2 — Security floor + reliability (target: 1–2 weeks)
| Item | Scope | Tests | Exit criteria |
|---|---|---|---|
| M2.1 Code-signature/team-ID verification | Capture team ID at scan; verify downloaded app before swap; refuse mismatch | Signed/unsigned/tampered fixtures | Mismatch refused with reason; matching passes |
| M2.2 EdDSA verification | Verify appcast `sparkle:edSignature` + `SUPublicEDKey`; SHA-256 for Sparkle artifacts | EdDSA fixtures (valid/tampered/missing) | Valid passes; tampered refused; missing marked unverified |
| M2.3 Installability-aware UI | `canUpdateInApp` from plan feasibility; disable/annotate Update… | UI tests | No offered update fails at planning |
| M2.4 Auto-apply UI + gate hardening | Global OFF + per-app OFF + receipt view; gate checks sha256, URL kind, user-space, battery/offline/running | AutoApplyTests + UI tests | All gate combinations covered; default OFF |
| M2.5 Check deadlines/cancellation | Per-source + overall deadline; partial results; proxy everywhere | Timeout tests with stalled stub | Check completes ≤60 s cold/≤30 s warm with partial status |
| M2.6 Relaunch after install | Option + default behavior | InstallCoordinatorTests | App relaunches after clicked install |
| M2.7 Update All confirmation | Confirmation dialog | UI test | No accidental bulk install |

### M3 — UI honesty + parity (target: 2–3 weeks)
| Item | Scope | Exit criteria |
|---|---|---|
| M3.1 Honesty pass | Remove doc leaks; fix "all up to date" vs "not checked"; settings copy; Settings… opens sheet | Prior audit P0s closed with tests |
| M3.2 Menu bar | Count badge + pending submenu; remove duplicate Quit | Matches Updatest |
| M3.3 Per-row source + installability | Source label, inline Update, source link variants | Matches Updatest |
| M3.4 Source-freshness footer | Cask index refresh + schedule chip | Matches Updatest |
| M3.5 ~/Applications default + system app classification | Scan roots; exclude/mark Safari | Inventory parity |
| M3.6 Packages tab + non-app software | Brew formula index + system updates | Parity with Updatest/MacUpdater |
| M3.7 Layout modes + keyboard nav/context menus + icon cache | UI polish | Accessibility audit clean |
| M3.8 Schedule depth surfaced | Offline deferral, active window | No dead policy fields |
| M3.9 Release notes webview + architecture badge + migration assistant | Parity with MacUpdater | Feature matrix rows Yes |
| M3.10 Paid-upgrade policy + per-app channel override | Policy + UI | Feature matrix rows Yes |
| M3.11 Localization (String Catalog) | English baseline + framework | Localizable |
| M3.12 Crash reporting/diagnostics export | Opt-in | Crash/install failure captured |

### M4 — Differentiators + hardening (target: 2–3 weeks)
| Item | Scope | Exit criteria |
|---|---|---|
| M4.1 Privileged helper executable | SMAppService daemon + activation gate wiring per threat model | Helper installs/updates with signature gate; PKG staged-only for auto-apply |
| M4.2 Vendor API adapters | Ghostty, T3 Code, ego lite | Parity with Updatest api |
| M4.3 Rollback/restore UI | Restore from backup | Tested restore |
| M4.4 MAS force-update UI | MAS→vendor replacement flow | Tested staging |
| M4.5 Benchmark harness + CI | CLI --benchmark; CI thresholds | Baseline recorded |
| M4.6 Advanced filters/temporary ignores/tags | MacUpdater parity | Feature matrix rows Yes |
| M4.7 Golden inventory regression suite | 65-app fixture + synthetic edge bundles | CI catches regressions |

## 3. Sequencing and dependencies

```mermaid
flowchart LR
  M0[M0 Analysis sign-off] --> M1[M1 Correctness P0]
  M1 --> M2[M2 Security + reliability]
  M2 --> M3[M3 UI honesty + parity]
  M3 --> M4[M4 Differentiators]
  M1 --> M3
  M2 --> M4
```

- M1.1 (MAS) and M1.2 (Sparkle) unblock accurate inventory for M3.5/M3.6.
- M1.3/M1.4 (matching) depend on identity capture (M2.1 team ID) for best results; can start with bundle-ID exact match.
- M2.3 depends on M2.1/M2.2 verification outcomes.
- M2.4 depends on M2.1/M2.2 and M2.3.
- M3.1 can run in parallel with M1 (view-layer only).

## 4. Effort estimates (indicative, not commitments)

| Milestone | Items | Estimate |
|---|---|---|
| M1 Correctness P0 | 12 | 1–2 weeks |
| M2 Security + reliability | 7 | 1–2 weeks |
| M3 UI honesty + parity | 12 | 2–3 weeks |
| M4 Differentiators | 7 | 2–3 weeks |
| **Total** | **38** | **6–10 weeks** |

## 5. Definition of done (per item)

1. Root cause fixed (no workaround).
2. Regression test red→green.
3. `swift build`, `swift test` (all suites), `swiftlint lint` (0 errors) green.
4. CLI evidence captured for affected apps (scan/check/install dry-run).
5. Docs updated (AGENTS.md gotcha ledger if durable; README/feature docs).
6. No regression in golden inventory suite.

## 6. Risks and contingencies

| Risk | Contingency |
|---|---|
| Signature verification rejects legitimate ad-hoc/vendor apps | Match installed app's requirement; explicit owner override with receipt; fixtures |
| EdDSA missing on some feeds | Mark unverified; require owner confirmation; never silently install |
| Stricter cask matching increases unknowns | Evidence chain + explicit unsupported reasons; golden tests |
| Network stalls in CI | Stub URLProtocol; deadline tests; no live network in unit tests |
| Scope creep in parity | Freeze M3 scope to view-layer + data; defer M4 items |

## 7. Confidence

- VERIFIED: current gaps and test inventory.
- ESTIMATE: effort ranges are indicative, not measured.
- UNKNOWN: vendor API availability; helper signing requirements.

## Addendum — 2026-12-24 (T1–T20 master plan; E-053–E-062)

The combined audit condenses the roadmap into **20 tasks (T1–T20)** across M1–M4 in `26-master-action-plan.md`:

- **M1 Correctness (T1–T8):** comparator policy + 21-case fixtures; MAS receipt; Sparkle current→current; identity-first cask matching; cask artifact/feed coverage; Electron variants; GitHub bundle-link discovery; golden 65-app inventory suite.
- **M2 Security + reliability (T9–T14):** code-signature/team-ID verification; EdDSA + Sparkle SHA-256; installability-aware UI + Update All confirmation + relaunch; auto-apply UI + gate hardening; DownloadManager v2 (retry/resume/progress); quit escalation ladder + multi-instance + bounded concurrency/deadline + proxy.
- **M3 UI honesty + parity (T15–T18):** honesty/menu bar/per-row source/footer; ~/Applications + system apps + Packages/System tabs; power features/polish; privileged helper executable.
- **M4 Differentiation (T19–T20):** vendor API adapters + Updatest Network equivalent evaluation; rollback UI + MAS force-update UI + benchmark harness + filters/tags/ignores + positioning.

**Fastest wins:** T1 (comparator fixtures + demo/space/build-only fixes) and T2 (MAS receipt) are small, test-contained, and remove both a missed-update and a false-update class. T3/T4/T5/T6/T7 can run in parallel (disjoint files). T8 golden inventory should land early to measure every fix against live verdicts.
