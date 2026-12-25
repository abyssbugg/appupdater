# 11 — Reliability and Edge Cases (Phase 10)

**Scope:** Failure modes, edge cases, and robustness of AppUpdater vs Updatest/MacUpdater, with a test/verification matrix.
**Evidence:** E-005, E-006, E-011, E-012, E-013, E-014, E-015, E-016, E-017, E-018, E-019, E-020, E-023, E-025, E-028, E-031, E-035

## 1. Edge-case matrix

| Case | AppUpdater behavior | Updatest behavior | MacUpdater behavior | Status |
|---|---|---|---|---|
| MAS app installed | Receipt path wrong → unknown | appStore source → current | Tracks → current | **BUG (P0)** |
| Current Sparkle-only app | Source returns nil → unknown | sparkle source shows installed version → current | current | **BUG (P0)** |
| Same-name cask for different app (Orca) | False match; suppresses real update | electron/gitHub → update 1.4.318 | current 1.4.316 | **BUG (P0)** |
| Same-name cask wrong version (Muse) | Matched cask 4.0; current by luck | sparkle 18.2 | 18.2 | **BUG (P1)** |
| Cask hyphen build (Parallels) | False update | current | current | **BUG (P1)** |
| Vendor version scheme (Brave) | Compares 159.x vs 1.x → current; latent false negative | homebrew parse fail; api current | current | **BUG (P1)** |
| Cask target object (Grammarly) | Artifact miss → unknown | homebrew+sparkle → current | current | **BUG (P1)** |
| Cask installer-only artifact (ExpressVPN) | No match → unknown | homebrew → current | current | **BUG (P1)** |
| Electron app detection (ByteRover) | Unknown | electron → current | current | **BUG (P1)** |
| GitHub link in bundle, no Sparkle feed (Tern) | Unknown | gitHub → 1.0.1 | 1.0.1 | **GAP (P1)** |
| Sparkle feed without top-level SUFeedURL (Grammarly) | Unknown | sparkle → current | current | **BUG (P1)** |
| Sparkle build-only update | Dropped (selectNewest vs oracle mismatch) | Unknown | Unknown | **BUG (P1)** |
| Demo build vs paid release (Hopper) | current | update 6.7.0 | current | Policy decision |
| Duplicate bundle IDs | Rules/install keyed by bundleIdentifier → collide | Not observed | Not observed | **BUG (P1)** |
| App in ~/Applications | Not scanned by default | Scanned | Scanned | **GAP (P1)** |
| System app (Safari) | Included → unknown | Excluded | Excluded | **GAP (P2)** |
| Non-app software (Homebrew formulae, JDK, workflows) | Not supported | 205 formulae + system updates | Non-app list | **GAP (P2)** |
| Network stall / slow host | Check hangs 65–69 s; cask timeout 15 s/300 s; no overall timeout | Cached (brew_api_cache ~20 MB, ETag) | DB-backed; scan 11–44 s | **BUG (P1)** |
| Proxy configured | Not applied to Sparkle/Electron | Unknown | Unknown | **BUG (P1)** |
| Sparkle update install | Refused (sha256Missing); EdDSA not implemented | Unknown | Unknown | **GAP (P0/P1)** |
| Downloaded app signature | Not verified; signatureTeamID nil | Unknown | Unknown | **SECURITY GAP (P0)** |
| Auto-apply | Unwired in UI; gate incomplete | Not observed | Not observed | **BUG (P1)** |
| Update All | No confirmation | Update All present | Manual Update per row | UX gap |
| Relaunch after install | relaunchRequested false | Unknown | Unknown | **BUG (P1)** |
| Version read-back shortfall (cmux) | Detected and noted in receipt | Unknown | Unknown | Handled |
| Backup prune failure | Receipt note, never abort | N/A | N/A | Handled |
| Refusal paths | Exit 3 / exit 2; no output file written | Unknown | Unknown | Handled |
| Helper/XPC failure | N/A (no helper yet) | N/A | Log shows XPC testConnection error and AppScanHelper assertion failures | Competitor issue |
| Discontinued DB | N/A | N/A | DB server until 2026-12-31; no maintenance | Competitor risk |
| Crash reporting | None | None | CrashHelper.app | Gap (P2) |
| Localization | None | English-only resources | Bundle en/Base; website claims 9 | Gap (P2) |

## 2. Reliability observations from competitor storage/logs

- **Updatest:** `launch_snapshot.json` (68 apps, 205 formulae, system updates), `brew_api_cache.json` (~20 MB) + ETag, `formula_deprecation_cache.json`, `github_etag_cache.json`, `github_repository_cache.json`, `updatest_network_cache.json` (11 bundle IDs), `app_preferences.json` (122 per-app entries with notes/stableId), `Cache.db` (E-005, E-022, E-024, E-030). Caching is extensive; no crash logs observed.
- **MacUpdater:** `savedAppInfo3.plist` (70 records, 0 flagged updates, ut counts 5:52/2:8/1:5/0:5, su True 8), `persistentCache.dict`, `MacUpdater.log` 1.6 MB with "finished scanning 70 apps in 11 seconds" and 44 seconds, "assertion failed AppScanHelper" errors, XPC `testConnection` error, domains corecode.io/devmate/grammarly/tailscale/github (E-006, E-023, E-025). Discontinued 2026-01-01; DB server until 2026-12-31 (E-035).
- **AppUpdater:** 920 tests / 80 suites green (E-028); hermetic real-disk fixture tests for install coordinator; refusal paths byte-identical; no crash reports in prior audit; no telemetry/crash reporter.

## 3. Test coverage gaps (from E-028 and source review)

Missing tests for: Parallels hyphen build, Brave scheme, demo suffix policy, semver numeric prerelease, Sparkle current→nil, Sparkle build-only, MAS receipt path, Orca cask mismatch, Grammarly target artifact, ExpressVPN installer artifact, ByteRover Electron detection, Tern GitHub discovery, duplicate bundle IDs, auto-apply UI wiring, check timeout/cancellation, proxy application to all sources, signature/team-ID verification, EdDSA verification, relaunch after install, Update All confirmation.

## 4. Recommendations

1. Add regression tests for every verified bug before fixing (red → green).
2. Add a "source coverage" test fixture set using the 65-app inventory as golden data (with synthetic bundles for MAS/Sparkle/Electron/GitHub/cask edge shapes).
3. Add timeout/cancellation tests with stub URLProtocol that never responds.
4. Add signature-verification tests with signed/unsigned/tampered fixtures.
5. Add duplicate-bundle-ID fixture (two copies of same app in different folders).
6. Add auto-apply UI + gate tests (global OFF, per-app OFF, both ON, sha256 missing, query-hint URL).
7. Add crash reporting/telemetry (opt-in) for install failures.

## 5. Confidence and unknowns

- VERIFIED: all AppUpdater behaviors cited from source/tests; competitor storage/log contents.
- INFERRED: competitor handling of edge cases not directly observed.
- UNTESTED: live install/rollback/auto-apply/network-failure behavior for all three products.
- UNKNOWN: Updatest/MacUpdater signature verification and timeout policies.
