# 25 — Comparator Fixture Specification (Live-Derived)

**Scope:** Version-comparison edge cases derived from live apps on this Mac (2026-12-22/24) and the two audits; current behavior traced to source; recommended policy and regression cases.
**Evidence:** E-013, E-014, E-017, E-019, E-039, E-051, E-053 (see 22-evidence-register.md)
**Constraint:** Read-only analysis; no source changes, no builds/tests run. Behavior is traced from source, not executed.

## 1. Why this spec exists

Two live comparator defects are confirmed in source and live data:

1. **Unrecognized qualifier words collapse to release rank** (`VersionComparison.swift:12-14,45,211,222,237-238`). `6.7.0-demo` parses as `[6,7,0, 0·plain]` and compares **equal** to `6.7.0`; `1.0.0-nightly` equals `1.0.0`. Consequence: Hopper `6.7.0-demo` is suppressed while Updatest offers `6.7.0` (live E-051). This is deliberate per the file header ("informative, not order-significant"), but the product consequence is a missed update and needs an explicit policy.
2. **Space-labeled versions are unparseable** (`VersionComparison.swift:146,211`). `2.21 Nightly 8` (AdGuard, live) fails at the space; `VersionOracle` treats an unparseable installed version as "no installed version" (`VersionOracle.swift:53-60,103-107`), so **any parseable claim would surface as an update** — a false-update risk. Today AdGuard shows unknown only because `SparkleSource` returns nil for no-newer items (`SparkleSource.swift:30,94-97`); the latent risk remains.

Additional live-derived cases: Parallels hyphen-build false positive (CF-04), Brave Chromium-prefix latent false negative (CF-05), Rex/Ghostty build-only updates dropped (CF-06/07), T3 nightly date compare (CF-08), numeric prerelease deviation (CF-15), build-in-parens display form (CF-17), installed>available Devin (CF-18), Muse wrong cask (CF-21).

## 2. Fixture matrix (21 cases)

Machine-readable: [comparator-fixtures.csv](comparator-fixtures.csv).

| Case | App | Installed | Claim | Source | Parse/Compare | Current behavior | Live benchmark | Recommended policy/fix | Evidence |
|---|---|---|---|---|---|---|---|---|---|
| CF-01 | Hopper Disassembler | 6.7.0-demo | 6.7.0 | cask | equal (demo collapses to plain) | current (suppressed) | Updatest offers 6.7.0; MacUpdater current | POLICY: treat demo as distinct SKU/prerelease or suppress with explicit reason; never silent equal | VersionComparison.swift:12-14,45,211,222,237-238; live Updatest tree E-051 |
| CF-02 | AdGuard | 2.21 Nightly 8 | 2.21 | hypothetical cask | installed unparseable (space) | false update risk (any parseable claim eligible) | No live claim today (Sparkle returns nil) | Normalize spaces/channel labels; never treat unparseable installed as none | VersionComparison.swift:146,211; VersionOracle.swift:53-60,103-107; live check E-039 |
| CF-03 | AdGuard | 2.21 Nightly 8 | 2.21 Nightly 8 | Sparkle | both unparseable | current (no attribution) | Updatest sparkle current | Parse channel-in-version; preserve attribution | VersionComparison.swift:146,211; VersionOracle.swift:56; E-013 |
| CF-04 | Parallels Desktop | 27.1.0 (build 58756) | 27.1.0-58756 | cask | claim [27,1,0,58756] > installed [27,1,0] | update (false positive) | Updatest/MacUpdater current | Normalize cask hyphen-build; compare short/build separately | VersionComparison.swift:146; CaskVersion.swift; E-014 |
| CF-05 | Brave Browser | 159.1.101.67 (build 201.67) | 1.101.67.0,201.67 | cask | installed 159 > claim 1 | current (latent false negative) | Updatest/MacUpdater current | Vendor adapter: compare 1.101.67.0 vs 1.101.67.0; 1.102 -> update | VersionComparison.swift:146; E-017 |
| CF-06 | Rex | 1.0.2 (build 2496) | 1.0.2 (sparkle:version 2511) | Sparkle | selectNewest accepts 2511>2496; oracle short 1.0.2==1.0.2 drops | current (missed build-only update) | Updatest offers 1.0.2 (2511) | Compare build as tiebreaker; offer build-only update | AppcastParser.swift:84-110; SparkleSource.swift:94-97,189-192; VersionOracle.swift:124-126; E-051 |
| CF-07 | Ghostty | 1.4.0 (build 18457) | 1.4.0 (build 19211) | Updatest Network | short equal; build ignored | current (missed) | Updatest offers 19211 | Build-aware comparison + source with build metadata | VersionOracle.swift:124-126; E-051 |
| CF-08 | T3 Code (Nightly) | 0.1.18-nightly.20261221.6559 | 0.1.18-nightly.20261222.6627 | Updatest Network | numeric date 20261222 > 20261221 | would be update if claim present; our cask only has installed | Updatest offers newer nightly | Add source/build metadata; keep numeric compare | VersionComparison.swift:146; E-051 |
| CF-09 | T3 Code (Nightly) | 0.1.18-nightly.20261221.6559 | 0.1.17 | cask stable | 18 > 17 | current (correct) | Updatest current | Keep | VersionComparison.swift:146; E-013 |
| CF-10 | Signal Beta | 8.40.0-beta.4 | 8.40.0-beta.4 | cask | beta equal | current | Updatest current | Keep | VersionComparison.swift:45,222; E-013 |
| CF-11 | Semver metadata | 1.1.10+8 | 1.1.10 | cask | +8 stripped | current (fixed 2026-10-30) | — | Keep regression test | VersionComparison.swift:129-135; E-019 |
| CF-12 | Leading zeros/zero-fill | 1.02 | 1.2.0 | cask | canonical digits + zero-fill | equal | — | Keep | VersionComparison.swift:61,66-70,160-170 |
| CF-13 | v-prefix | v1.2.3 | 1.2.3 | cask | v stripped | equal | — | Keep | VersionComparison.swift:121-125 |
| CF-14 | Unknown-word-with-digits | 1x5 | 1.5 | cask | installed unparseable -> claim eligible | false update risk | — | Refuse/flag unparseable installed; do not treat as none | VersionComparison.swift:151,224; VersionOracle.swift:59,103-107 |
| CF-15 | Numeric prerelease | 1.0.0-1 | 1.0.0-alpha | cask | numeric 1 > alpha 0 | 1.0.0-1 greater (semver says lower) | — | Document deviation or implement semver numeric rule | VersionComparison.swift:45,66-70,211-224 |
| CF-16 | Nightly word | 1.0.0-nightly | 1.0.0 | cask | nightly unknown word -> plain | equal (suppressed) | — | POLICY: treat nightly as prerelease/channel or document | VersionComparison.swift:12-14,45,222,237-238 |
| CF-17 | Build-in-parens display | 1.0.2 (2496) | 1.0.2 (2511) | display | space makes unparseable | not used by scanner (short/build separate) | Updatest displays this form | Never feed display strings to comparator; parse short/build fields | VersionComparison.swift:146,211; Scanner.swift |
| CF-18 | Devin installed>available | 3.17.27 | 3.14.30833 | cask | installed > claim | current (correct; no downgrade) | MacUpdater newest 3.17.22, no update | Keep | VersionOracle.swift:125; E-013 |
| CF-19 | Warp stable label | 0.2026.12.16.08.18.00 | 0.2026.12.16.08.18.00 | cask | CaskVersion strips stable label | equal current | Updatest/MacUpdater current | Keep | CaskVersion.swift; E-013 |
| CF-20 | 1Password nightly | 8.12.52-18.NIGHTLY | 8.12.50 | cask | installed > claim | current | Updatest/MacUpdater current | Keep | VersionComparison.swift:146; E-013 |
| CF-21 | Muse wrong cask | 18.2 | 4.0 | cask | installed > claim | current (wrong source attribution) | Updatest sparkle 18.2 | Identity-first matching; prefer Sparkle | CaskResponse.swift:188-205; E-013,E-045 |

## 3. Policy decisions required (owner)

| Decision | Options | Recommendation |
|---|---|---|
| Demo/trial SKU (CF-01) | (a) treat `-demo` as prerelease so release is offered; (b) keep suppressed with explicit "demo SKU" reason; (c) surface as "Upgrade (paid)" | (c) explicit SKU policy: never silently equal; show "Upgrade available" with paid-upgrade labeling (MacUpdater-style) |
| Channel words (nightly/stable/dev/preview) (CF-16) | (a) prerelease rank; (b) channel-aware compare; (c) ignore (current) | (b) channel-aware: compare same channel numerically; cross-channel only with explicit policy |
| Space/channel-in-version (CF-02/03) | (a) normalize spaces to separators; (b) parse channel label separately; (c) refuse | (a)+(b): normalize whitespace, extract channel label, keep attribution |
| Build-only updates (CF-06/07) | (a) compare build as tiebreaker; (b) ignore build | (a): short first, build tiebreak; surface build-only update when source provides build |
| Numeric prerelease (CF-15) | (a) semver rule (numeric < non-numeric); (b) keep numeric compare | (a) semver rule, or document deviation with test |
| Unparseable installed (CF-02/14) | (a) treat as no version (current); (b) refuse to claim update; (c) flag "unparseable" | (b): never claim an update when installed cannot be ranked; surface "version unreadable" |

## 4. Regression test plan (no source changes yet)

- Add `ComparatorFixtureTests` with the 21 cases above; each asserts parseability, compare order, `isUpdateAvailable`, and `resolve` outcome.
- Add property tests over the live corpus (65 apps + cask versions + appcast samples).
- Add golden inventory test: expected verdicts for the 65-app inventory (no false positives, no false negatives; unknown only for no-source apps).
- Add build-only Sparkle fixture (Rex 1.0.2 2496→2511) and Ghostty 18457→19211.
- Add unparseable-installed fixture (AdGuard 2.21 Nightly 8) with a parseable claim to prove no false update.
- Add demo/nightly policy fixtures after owner decision.

## 5. Current vs expected summary

| Case | Current | Expected after fix |
|---|---|---|
| CF-01 Hopper demo | current (suppressed) | policy: upgrade or explicit reason |
| CF-02 AdGuard space + parseable claim | false update risk | current (no false update) |
| CF-03 AdGuard space equal | current, no attribution | current with attribution |
| CF-04 Parallels | update (false positive) | current |
| CF-05 Brave | current (latent false negative) | current; 1.102 update detected |
| CF-06 Rex build-only | current (missed) | update 1.0.2 (2511) |
| CF-07 Ghostty build-only | current (missed) | update 1.4.0 (19211) |
| CF-08 T3 nightly newer | current (no source) | update if source provides |
| CF-14 unknown-word-with-digits | false update risk | unparseable/refuse |
| CF-15 numeric prerelease | 1.0.0-1 > 1.0.0-alpha | semver rule or documented |
| CF-16 nightly word | equal to release | policy/channel |
| CF-21 Muse | current via wrong cask | current via Sparkle 18.2 |

## 6. Confidence

- VERIFIED: source behavior (file:line), live app versions, live Updatest/MacUpdater rows (E-051/E-052), check.json candidates (E-039).
- TRACED, NOT EXECUTED: comparator outcomes are derived from source; no test run this session.
- POLICY: decisions in §3 require owner sign-off.

## 7. Addendum — exact parser citations and test pin (2026-12-24)

- Parser mechanics: trim `VersionComparison.swift:123-124,191-196`; v-prefix `:126-130`; +metadata `:132-139`; digit requirement `:141-144`; split on `.`/`-` `:146`; component grammar `:203-239`; zero-fill compare `:161-171`; lexicographic fallback `:172-182`; `isUpdateAvailable` `VersionOracle.swift:53-61`; `resolve` `:83-150`.
- **Demo equality is pinned by an existing test:** `plainQualifierEqualsRelease` (`Tests/AppUpdaterCoreTests/VersionOracleTests.swift:79-85`) asserts `1.0plain == 1.0` and `1.0x == 1.0`. Changing demo behavior is a deliberate policy change requiring updating that test and documenting the new rule — not a silent fix.
- Additional risk cases confirmed: garbage installed (`garbage` vs `1.0`) and unknown-word-with-digits (`1x5` vs `1.5`) both make installed unparseable → any parseable claim eligible (`VersionOracle.swift:53-60,103-108,124-127`).
- Build-only Rex trace: `AppcastParser.swift:84-119` accepts 2511>2496; `SparkleSource.swift:90-98,125-131,164-167` emits short 1.0.2/build 2511; `VersionOracle.swift:114-127` compares short 1.0.2==1.0.2 → nil.
- Brave trace: `CaskVersion.swift:12-18`; `CaskSource.swift:157-166`; `VersionComparison.swift:146,161-171`; `VersionOracle.swift:53-61,124-127`.
