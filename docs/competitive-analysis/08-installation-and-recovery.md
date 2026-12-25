# 08 — Installation and Recovery Analysis (Phase 7)

**Scope:** How each product installs updates, handles running apps, backs up, rolls back, elevates privileges, and recovers from failure.
**Evidence:** E-003, E-004, E-006, E-007, E-011, E-019, E-023, E-026, E-031, E-035, E-038
**Constraint:** No installs, updates, uninstalls, or rollbacks were performed. Runtime install behavior is UNTESTED; findings are from source review and bundled docs.

## 1. AppUpdater install pipeline (source review)

| Stage | Implementation | Notes |
|---|---|---|
| Planning | `InstallPlanner` pure planner; 9-step dmg plan; `applied:false` dry-run; refusal exit codes (3 = not updateable, 2 = unknown app) | Dry-run proves plan, not apply (gotcha ledger) |
| Preconditions | Verdict must be update; SHA-256 required; artifact kind resolved by shared `InstallPlanner.kind(from:)` | Sparkle → `sha256Missing` refusal |
| Download | HTTPS-only; SHA-256 verify | EdDSA not active (D-01) |
| Backup | `Backup.swift` — ditto create/extract, `unzip -l` list; backup retention `retentionKeep` default 3, pruned best-effort after green apply; prune failure = receipt note, never abort; refusals never prune | Backups dir exists; empty in observed state (E-006 for MacUpdater; ours no backups yet) |
| Quit running app | Quit-running-app flow reused from MacUpdater-style gates (locked decision 14) | Not runtime-tested |
| Swap | JMSUPlainInstaller-style atomic swap; `FileManager.replaceItemAt`/`moveItem`; JMSU checks CFBundleIdentifier only | No code-signature check (D-02) |
| Trash | `FileManager.trashItem` with `NSURL?` inout; user's real Trash never touched in tests | Hermetic fixture tests only |
| Relaunch | `relaunchRequested` observed false after clicked install (E-019) | No relaunch after clicked install |
| Post-scan | Re-scan after apply; `InstallCoordinator.versionShortfallNote` when read-back version < claimed (cmux case) | Honest receipt |
| Receipts | Full verbatim receipts; `InstallOutcome.retentionNote` additive Codable field | — |
| Privileged installs | PKG/privileged paths never auto-applied; staged owner commands only; SMAppService daemon is Phase 2 (not implemented) | Locked decision 6/14 |
| Auto-apply | `AutoApplySettingsStore` + `AutoApplyGate` + `runAutoApplyPass` exist; **not wired to any UI**; only `scheduledFire` runs pass; gate doesn't check sha256 or query-hint URLs (uses pathExtension only) | Locked decision 14 requires global + per-app opt-in both default OFF |
| MAS | Inform-only display + force-update path incl. MAS→vendor-download replacement (locked decision 4) | Not implemented in this codebase state (INFERRED from source review) |

## 2. Competitor install behavior

### Updatest 3.1.3
- No helper tool/daemon; uses Homebrew via Terminal/Apple Events for cask/formula updates (E-003).
- Sparkle/Electron/GitHub/App Store updates: likely native download + install or vendor updater (INFERRED; not observed).
- No backup/rollback evidence in storage (no backups dir observed) (E-005).
- No privileged helper → no password-less PKG installs (INFERRED).
- Published docs describe "how it works" and integration (E-008); no rollback documentation observed.

### MacUpdater 3.5.0
- Privileged helper `com.corecode.MacUpdaterPrivilegedInstallHelperTool2` + LaunchDaemon + `SMPrivilegedExecutables`; helper **not installed** on this Mac (E-004, E-031) → installs on demand with admin approval (INFERRED).
- Bundled `macupdater_install` standalone installer; `macupdater_client` CLI with `list/scan/update` and `--force-*` options (E-026); `macupdater_install --help` failed loading `config.json.encr` (E-026).
- Backups: bundled docs describe backups; `backups` dirs observed empty (E-006).
- Bundled docs: helper/FDA requirements, paid upgrades, beta policy (E-007).
- Discontinued 2026-01-01; no maintenance; DB server until 2026-12-31 (E-035).
- CrashHelper.app bundled → crash reporting (E-004).
- Log shows "assertion failed AppScanHelper" errors and XPC `testConnection` error (E-006) — helper/XPC robustness issues observed in logs.

## 3. Recovery and rollback comparison

| Capability | AppUpdater | Updatest | MacUpdater |
|---|---|---|---|
| Pre-install backup | Yes (ditto zip/dmg; retention default 3) | Not observed | Yes (bundled docs; backups dirs empty) |
| Rollback/restore | Backup exists; restore path not surfaced in UI (INFERRED) | Not observed | Bundled docs describe backups; restore flow UNKNOWN |
| Atomic swap | JMSU-style | Homebrew/vendor (INFERRED) | Helper-based (INFERRED) |
| Version shortfall detection | Yes (`versionShortfallNote`, cmux case) | Unknown | Unknown |
| Crash reporting | None observed | None observed | CrashHelper.app |
| Relaunch after update | `relaunchRequested` false (gap) | Unknown | Unknown |
| Privileged install | Phase 2 (not implemented) | Homebrew/sudo | SMAppService helper |
| Auto-apply | Implemented but unwired; gates incomplete | Not observed | Not observed (MacUpdater is click-driven per docs) |

## 4. Findings

| ID | Severity | Finding |
|---|---|---|
| I-01 | P0 | No code-signature/team-ID verification before replace (D-02) |
| I-02 | P1 | Auto-apply unwired in UI; gate lacks sha256/query-hint checks; only scheduled fire runs pass |
| I-03 | P1 | `canUpdateInApp` offers Sparkle/unknown updates that fail at planning |
| I-04 | P1 | No relaunch after clicked install (`relaunchRequested: false`) |
| I-05 | P1 | Duplicate bundle IDs collide in install/ignore/details keying |
| I-06 | P2 | No restore/rollback UI for backups |
| I-07 | P2 | Privileged install path not implemented (Phase 2); PKG/privileged updates staged only |
| I-08 | P2 | MAS force-update/MAS→vendor replacement not implemented |
| I-09 | P2 | No crash reporting/telemetry for install failures |

## 5. Confidence and unknowns

- VERIFIED: AppUpdater source behavior and tests (E-019, E-028); MacUpdater bundle/helper/docs (E-004, E-007, E-026, E-031); Updatest bundle (E-003).
- INFERRED: Updatest Homebrew delegation; MacUpdater helper on-demand install; rollback flows.
- UNTESTED: all real installs, rollbacks, quit-running-app flows, privileged installs, auto-apply.
- UNKNOWN: Updatest install mechanics for non-Homebrew sources; MacUpdater restore flow.
