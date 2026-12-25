# 06 — Version Comparison Analysis (Phase 5)

**Scope:** Version parsing and comparison semantics in AppUpdater vs observed behavior of Updatest and MacUpdater; false positives/negatives; test coverage.
**Evidence:** E-011, E-013, E-014, E-015, E-016, E-017, E-019, E-028, E-038

## 1. AppUpdater comparator design (as implemented)

| Component | Behavior | File |
|---|---|---|
| `AppVersion` | Splits on `.` and `-`; strips semver `+metadata`; numeric components with zero-fill; leading zeros; suffix chain (alpha/beta/rc/nightly/demo); `v` prefix; overflow-safe | `VersionComparison.swift` |
| `VersionOracle` | Strictly-greater gate; unparseable installed version treated as "none installed" → any claim is "newer"; precedence ordering; special cases | `VersionOracle.swift` |
| `CaskVersion` | Splits on comma; strips `stable` channel label (`stable_NN`/`stable-NN`/`stableNN` → `NN`); leaves prerelease labels | `CaskVersion.swift` |
| `AppcastParser` | Parses Sparkle appcast; `selectNewest` filters items strictly newer than installed bundleVersion; channel matching via `SUDefaultChannel` | `AppcastParser.swift`, `SparkleSource.swift` |
| `CaskMatching` | `bundleIdentifiersContradict` rejects casks whose `quit` IDs share no vendor prefix with installed ID; casks declaring none unaffected | `CaskMatching` (in `CaskSource.swift`/matching) |

## 2. Verified comparison defects

### 2.1 Parallels false positive (P1)
- Installed: short `27.1.0`, build `58756`.
- Cask `parallels`: version `27.1.0-58756`.
- `CaskVersion.split` only splits on comma → `27.1.0-58756` stays one token; `AppVersion` splits on hyphen → `[27,1,0,58756]` vs installed `[27,1,0]` → **update** (E-014).
- Updatest compares `27.1.0,58756` vs `27.1.0-58756` → current; MacUpdater current.
- Root cause: cask version encodes build after hyphen; comparator treats it as a fourth version component. Fix: normalize cask hyphen-build form (`X.Y.Z-BUILD`) to `X.Y.Z,BUILD` when installed short equals `X.Y.Z` and build equals `BUILD`, or compare short version and build separately.

### 2.2 Brave version scheme (P1, latent false negative)
- Installed: short `159.1.101.67`, build `201.67`.
- Cask `brave-browser`: version `1.101.67.0,201.67`.
- Comparator compares `159.1.101.67` vs `1.101.67.0` → installed > cask → current (E-017).
- Brave's real version is 1.101.67 (Chromium 159); the plist's short version is Chromium-major-prefixed. When Brave updates to 1.102.x, cask `1.102.x` still compares < 159 → **permanent false negative**.
- Updatest homebrew source failed to parse Brave (no version), sparkle no version, api current; MacUpdater current.
- Fix: vendor-specific version mapping (Brave: compare cask version against Chromium-stripped plist version, or use build `201.67` vs cask build).

### 2.3 Hopper demo suffix (P2, competitor false positive)
- Installed `6.7.0-demo` (build 42.6320128); cask `6.7.0`.
- Ours: current (suffix chain makes demo < release? Actually 6.7.0-demo vs 6.7.0 → installed is prerelease of 6.7.0, so 6.7.0 is newer? Our verdict current means oracle treated demo as equal or greater; need to verify). Updatest reports homebrewCatalog 6.7.0 as update; MacUpdater current.
- Policy question: should a demo build be offered the paid release? MacUpdater says no; Updatest says yes. Ours says no. Document as product decision, not necessarily a bug.

### 2.4 Sparkle build-only mismatch (P1)
- `AppcastParser.selectNewest` compares `sparkle:version` (bundleVersion) against installed bundleVersion; then `VersionOracle` compares `sparkle:shortVersionString` against installed shortVersion.
- If feed has same short version but higher build, selectNewest accepts it, but oracle sees equal short versions → not newer → dropped (E-019).
- Conversely, if feed's build is lower but short version higher, selectNewest rejects it before oracle can see it.
- Fix: select newest by short version (with build as tiebreaker), then let oracle decide; or compare both fields consistently.

### 2.5 Sparkle current→nil (P0)
- `SparkleSource` returns nil when no item is strictly newer than installed bundleVersion → no candidate → verdict unknown (E-013, E-019).
- Fix: return the newest admissible item regardless of comparison; let oracle classify current vs update. This also gives source attribution for current apps.

### 2.6 Muse wrong cask (P1)
- Installed `com.meta.endo` 18.2 (1143315753); cask `muse` 4.0 declares `quit com.meta.endo` and `app Muse.app` (muse.ai app).
- Cask matched by name/artifact; version 4.0 < 18.2 → current by luck. If installed version were < 4.0, false update. Also wrong source attribution (cask instead of Sparkle 18.2).
- Fix: when cask declares bundle IDs, require exact match (not just vendor-prefix non-contradiction) for same-name casks; or prefer Sparkle when feed exists and cask version is implausibly lower.

### 2.7 Semver metadata and prerelease
- `+metadata` stripped (semver §10) — fixed 2026-10-30 (gotcha ledger).
- Numeric prerelease identifiers (`1.0.0-1` vs `1.0.0-alpha`) — test coverage exists? VersionOracleTests cover suffix chain; numeric prerelease semantics not explicitly tested (E-028). Recommend adding.

## 3. Test coverage assessment

| Area | Existing tests | Gaps |
|---|---|---|
| Numeric/zero-fill/leading zeros | Yes | — |
| Suffix chain (alpha/beta/rc/nightly/demo) | Yes | Demo vs release policy; numeric prerelease |
| Hyphen splitting | Yes | Cask hyphen-build (Parallels) |
| `v` prefix, garbage, overflow | Yes | — |
| Precedence | Yes | — |
| Cask comma split, stable channel | Yes | Brave scheme; hyphen-build |
| Semver `+metadata` | Yes (regression) | — |
| Sparkle build-only | No | Add |
| Sparkle current→nil | No | Add |
| MAS receipt path | No | Add |
| Orca cask mismatch | No | Add |
| Grammarly target artifact | No | Add |
| ExpressVPN installer artifact | No | Add |
| Duplicate bundle IDs | No | Add |

## 4. Recommended comparator architecture

1. **Normalize per source** into a `VersionClaim` with explicit fields: `shortVersion`, `buildVersion`, `channel`, `scheme` (semver / sparkle / cask / vendor), `raw`.
2. **Vendor scheme adapters** (Brave, Parallels, Warp stable, 1Password nightly, Signal beta, T3 nightly) that map raw strings to comparable tuples.
3. **Compare short first, build as tiebreaker**; never mix build into short tuple.
4. **Demo/trial policy** explicit: demo < release or demo = separate product (configurable).
5. **Never return nil for "no newer"** — always return the newest claim; oracle decides current/update/unknown.
6. **Property-based tests** across real-world version strings harvested from this inventory (65 apps + cask versions) to prevent regressions.

## 5. Confidence and unknowns

- VERIFIED: Parallels, Brave, Orca, Muse, Sparkle nil behavior, test inventory.
- INFERRED: Hopper demo policy (ours current vs Updatest update); exact oracle behavior for demo suffix needs a focused unit probe.
- UNKNOWN: Updatest/MacUpdater internal comparator rules beyond observed verdicts.

## Addendum — 2026-12-24 (Audit B comparator findings; E-053, E-054)

Two live comparator defects are confirmed in source and live data; full 21-case spec in `25-comparator-fixture-spec.md` + `comparator-fixtures.csv`:

1. **Demo suffix equals release (CF-01):** `6.7.0-demo` parses as `[6,7,0, 0·plain]` and compares equal to `6.7.0` (`VersionComparison.swift:12-14,45,211,222,237-238`). Hopper is suppressed while Updatest offers 6.7.0. Deliberate per header ("unrecognized qualifier words collapse into release rank") but a product-policy defect; needs explicit demo/SKU policy.
2. **Space-labeled version unparseable (CF-02/03):** `2.21 Nightly 8` fails at the space (`VersionComparison.swift:146,211`); `VersionOracle` treats unparseable installed as "no installed version" (`VersionOracle.swift:53-60,103-107`), so any parseable claim would surface as an update — latent false-update risk. AdGuard is unknown today only because Sparkle returns nil for no-newer items (`SparkleSource.swift:30,94-97`).
3. **Build-only updates dropped (CF-06/07):** Rex 1.0.2 (2496→2511) and Ghostty 1.4.0 (18457→19211) are offered by Updatest but dropped because `selectNewest` compares build while `VersionOracle.resolve` compares short (`AppcastParser.swift:84-110`; `VersionOracle.swift:124-126`).
4. **Numeric prerelease deviation (CF-15):** `1.0.0-1` > `1.0.0-alpha` in our comparator; semver says numeric identifiers have lower precedence. Document or fix.
5. **Nightly/stable words (CF-16):** `1.0.0-nightly` equals `1.0.0`; channel-aware policy needed.
