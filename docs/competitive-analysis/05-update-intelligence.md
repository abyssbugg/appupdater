# 05 — Update Intelligence Analysis (Phase 4)

**Scope:** How each product determines the newest available version: source strategies, precedence, matching, failure handling, and coverage.
**Evidence:** E-008, E-011, E-012, E-013, E-014, E-015, E-016, E-017, E-018, E-019, E-020, E-022, E-023, E-024, E-025, E-038, E-039

## 1. Source strategies compared

| Source | AppUpdater | Updatest 3.1.3 | MacUpdater 3.5.0 |
|---|---|---|---|
| Mac App Store (iTunes lookup) | Implemented (`MASSource` + `ITunesLookup`, country=US) but **never runs** due to receipt bug | `appStore` source observed on 5+ apps | Tracks MAS apps (ut counts 1/2) |
| Homebrew Cask JSON index | `CaskIndexSource` + `CaskIndexStore` (cached, ETag revalidation); alias table (14 tokens) | `homebrew` / `homebrewCatalog` sources observed | DB-backed (Tier-1 >6,500 apps, Tier-2 >100,000 apps per bundled docs) |
| Homebrew formula API | Not used | `api` source observed (Ghostty, T3 Code, ego lite) + 205 formulae in snapshot | Non-app software list |
| Sparkle appcast | `SparkleSource` + `AppcastParser`; channel selection via `SUDefaultChannel` | `sparkle` source observed on many apps | DB + appcast (INFERRED) |
| GitHub Releases | `GithubSource` — only harvests repo from app's Sparkle feed URL | `gitHub` source observed (Code, Ghostty, Hex Fiend, Ollama, Orca, PureMac, Tern, magpie) | Observed via DB (INFERRED) |
| Electron (app-update.yml / latest-mac.yml / RELEASES.json) | `ElectronSource` — least-trusted, strictly-newer only, info-only | `electron` source observed on ~20 apps | Not observed as separate source |
| Vendor API | Not implemented | `api` source (Ghostty, T3 Code, ego lite) | DB-backed vendor data |
| Vendor website scraping | Out of scope v1 | Not observed (no scraping evidence) | Bundled `inject.js`, `readability.js`, cookie-notice blocker, `homepages.json` (2 MB) → scraping/HTML extraction infrastructure |
| Manual pin | `manual_sources.json` (github repo or cask token), owner attestation, no fallback | Not observed | Not observed |
| Own DB server | None (serverless by design) | `downloads.updatest.network` appcast + network cache; no app DB server observed | `config.json.encr` (737 KB) + DB server until 2026-12-31 (discontinued) |
| Self-update | Sparkle 2.10.1 | Sparkle 2.10.1 | Built-in Sparkle-derived updater |

## 2. Source precedence and matching

### AppUpdater
- Precedence: manual pin > MAS > cask > Sparkle > GitHub > Electron (least-trusted, consulted only when no other candidate exists and strictly newer).
- Cask matching: token/name/artifact matching + `CaskMatching.bundleIdentifiersContradict` (rejects casks whose declared `quit` bundle IDs share no vendor prefix with installed ID). **Gap:** only reads `quit` bundle IDs; casks declaring none match by artifact name alone → Orca false match (E-015) and Muse wrong cask (cask `muse` 4.0 vs installed 18.2, E-013).
- Cask artifact parsing: `CaskJSONValue.collectStrings` ignores object-form targets (`{"target":"Grammarly Desktop.app"}`) → Grammarly artifact miss (E-016).
- Cask `installer` artifacts (no `app` stanza): ExpressVPN cask uses `installer` only → no match, unknown (E-013; verified cask JSON).
- Sparkle: `SparkleSource` returns nil when no item is strictly newer than installed bundleVersion → current Sparkle apps get **zero candidates** and verdict **unknown** (AdGuard, Codenotch, FreeMilk, VigilPC; E-013). Also compares `sparkle:version` (build) against installed bundleVersion, then oracle compares short versions → build-only updates dropped (E-019).
- Sparkle feed discovery: only top-level `SUFeedURL`; Grammarly has `SUPublicEDKey` but no `SUFeedURL` (feed URL likely in code/Info.plist nested) → missed (E-016).
- GitHub: only from Sparkle feed URL; Tern has no Sparkle feed → missed (Updatest finds GitHub link in bundle; E-013).
- Electron: ByteRover has `Electron Framework.framework`, `app-update.yml`, `app.asar` but our check returned unknown (E-013) — root cause not yet verified; likely `ElectronSource` requires a field absent in its `app-update.yml` or fails silently. Updatest reports electron 4.2.0.
- MAS: disabled by receipt bug (E-018).
- Failure semantics: source failures recorded; but Sparkle "no newer item" is indistinguishable from "no source" in the verdict.

### Updatest
- Observed sources per app: `homebrew`, `homebrewCatalog`, `sparkle`, `electron`, `gitHub`, `appStore`, `api` (E-022, E-024).
- Network cache (`Cache.db`) URLs: GitHub API/releases, Electron `latest-mac.yml`/`RELEASES.json`, Sparkle appcasts, iTunes lookup `country=US`, `downloads.updatest.network` appcast, `corecode` MacUpdater feed (E-024).
- `updatest_network_cache.json` holds 11 bundle IDs (E-005); `github_repository_cache.json`, `github_etag_cache.json`, `brew_api_cache.json` (~20 MB), `formula_deprecation_cache.json`.
- Reports source versions equal to installed (e.g., AdGuard sparkle 2.21 Nightly 8,2654; Grammarly sparkle 1.219.1,1.219.1.1) → verdict current, unlike our Sparkle nil behavior.
- Hopper: Updatest reports `homebrewCatalog:6.7.0` as an update against installed `6.7.0-demo` (arguable false positive; MacUpdater and ours say current).
- Orca: Updatest reports electron/gitHub 1.4.318 vs installed 1.4.316 (update); MacUpdater says 1.4.316 current; ours says current due to wrong cask suppression.
- Brave: Updatest homebrew source failed to parse (no version), sparkle no version, api current; MacUpdater current; ours current via wrong scheme comparison (latent false negative).

### MacUpdater
- DB-backed (Tier-1 >6,500 apps, Tier-2 >100,000 apps; bundled docs E-007/E-035).
- `savedAppInfo3.plist`: 70 records; 0 flagged updates (`hu=0`); `ut` counts 5:52, 2:8, 1:5, 0:5; `su` True 8 (E-023).
- Bundled `homepages.json` (2 MB), `config.json.encr` (737 KB), `inject.js`, `readability.js`, cookie-notice blocker → vendor page scraping infrastructure.
- Log shows domains contacted: corecode.io, devmate, grammarly, tailscale, github, etc. (E-025).
- Discontinued 2026-01-01; DB server until 2026-12-31; no maintenance (E-035).
- No update flagged for any app in this inventory, including Hopper (6.7.0-demo) and Parallels (27.1.0).

## 3. Coverage scorecard (this inventory)

| Category | Count | Apps |
|---|---|---|
| Correctly current via cask | 35 | 1Password, Alcove, Antigravity, Capy, Chrome, Claude, CleanMyMac_5_CLI, Code, Cursor, DeepSeek Harness, Devin, DuckDuckGo, ego lite, Factory, Figma, Folx, Ghostty, Granola, Grok Bot, Hark, Hex Fiend, Hopper, Kiro, Linear, MacUpdater, magpie, Merlin, Muse, Ollama, PureMac, Rex, Signal Beta, Slack, Spotify, T3 Code, Tailscale, Telegram, The Unarchiver, Updatest, Warp, WhatsApp, Wispr Flow, ZCode (some via Electron/unknown candidates) |
| Correctly current via Sparkle | 0 | — (Sparkle-only current apps are unknown) |
| Correctly current via MAS | 0 | — (MAS disabled) |
| Unknown due to MAS bug | 5 | BlueMail, Developer, TestFlight, Urban VPN, Windows App |
| Unknown due to Sparkle current→nil | 4 | AdGuard, Codenotch, FreeMilk, VigilPC |
| Unknown due to cask/feed/GitHub/Electron gaps | 4 | Grammarly, ExpressVPN, ByteRover, Tern |
| Unknown, no public source (matches competitors) | 5 | CactusVPN, IceHub, IDmelon, Mloca, Xcode |
| Unknown, system app (competitors exclude) | 1 | Safari |
| False update | 1 | Parallels Desktop (27.1.0 vs cask 27.1.0-58756) |
| False negative (suppressed real update) | 1 | Orca (cask 1.3.1 suppresses Electron/GitHub 1.4.319) |
| Latent false negative | 1 | Brave (159.1.101.67 vs cask 1.101.67.0) |
| Wrong source attribution (no false verdict) | 1 | Muse (cask 4.0 vs installed 18.2) |

## 4. Network behavior and reliability

- CLI `check` took **69.17 s** for 65 apps and **65.3 s** for 5 apps (E-020). `lsof` showed TCP `SYN_SENT` to 185.199.109–111.153:443 (GitHub Pages / formulae.brew.sh) — cask index revalidation hangs.
- `CaskIndexStore` timeouts: 15 s connect / 300 s resource; `SparkleSource` uses default ephemeral session (60 s); `checkAll` awaits all tasks in an unbounded TaskGroup with no overall timeout or cancellation (E-019).
- `SparkleSource` and `ElectronSource` are constructed without the proxy-configured session → proxy settings not applied uniformly (E-019).
- Updatest caches aggressively (`brew_api_cache.json` ~20 MB, ETag caches, `updatest_network_cache.json`, `Cache.db`) → fast repeat checks (INFERRED; not measured live).
- MacUpdater log: "finished scanning 70 apps in 11 seconds" and 44 seconds (E-006) — scan timing, not network check timing.

## 5. Findings (ranked)

| ID | Severity | Finding | Evidence |
|---|---|---|---|
| F-01 | P0 | MAS receipt path wrong → MAS source never runs; 5 apps unknown | E-018 |
| F-02 | P0 | Sparkle current→unknown: source returns nil when no newer item; 4 apps mislabeled | E-013, E-019 |
| F-03 | P0 | Orca false cask match suppresses real Electron/GitHub update 1.4.319 | E-015 |
| F-04 | P1 | Parallels false positive from hyphen build suffix comparison | E-014 |
| F-05 | P1 | Grammarly missed: cask target object ignored + Sparkle feed not discovered | E-016 |
| F-06 | P1 | Brave version scheme mismatch (plist 159.1.101.67 vs cask 1.101.67.0) → latent false negative | E-017 |
| F-07 | P1 | ExpressVPN cask `installer` artifact not matched → unknown | E-013 |
| F-08 | P1 | ByteRover Electron detection gap → unknown | E-013 |
| F-09 | P1 | Tern GitHub discovery gap (only Sparkle feed harvest) → unknown | E-013 |
| F-10 | P1 | Muse matched to wrong cask (4.0 vs 18.2) — same-name collision | E-013 |
| F-11 | P1 | Sparkle build-only mismatch dropped (selectNewest compares build, oracle compares short) | E-019 |
| F-12 | P1 | No overall check timeout; cask revalidation can stall 60–300 s; proxy not applied to all sources | E-020 |
| F-13 | P2 | Updatest reports Hopper 6.7.0 as update vs 6.7.0-demo (demo-suffix policy needed) | E-013 |
| F-14 | P2 | No vendor API source (Updatest `api` for Ghostty, T3 Code, ego lite) | E-013, E-022 |
| F-15 | P2 | No non-app software (Homebrew formulae, system updates) | E-022, E-023 |

## 6. Confidence and unknowns

- VERIFIED: our source code paths, check.json outputs, cask JSON for ExpressVPN/Muse, bundle metadata for ByteRover/Tern, Updatest/MacUpdater storage contents.
- INFERRED: Updatest precedence order and caching behavior; MacUpdater DB lookup flow.
- UNKNOWN: ByteRover Electron failure root cause (not yet traced); exact Updatest source precedence; whether MacUpdater's 0 updates is due to discontinued DB staleness or genuine currency.

## Live UI update — 2026-12-22 (E-051, E-052)

Accessibility permission was granted after the initial pass; both apps were inspected live. Updatest now shows **10 updates available, 7 need your help** (Apps/Packages/System/Search tabs; Updatest Network source; System 1 update; "Unable to check Homebrew" warning). MacUpdater shows **70 apps, 0 updates, 0 ignored/hidden**, last scan 1 day ago, next scan in 9 minutes. This supersedes the earlier "Updatest 1 update / 68 apps snapshot" figures where they differ; the stored snapshot and prior captures remain valid historical evidence. See 02 and 03 for the full live trees.

## Addendum — 2026-12-24 (live three-way comparison; E-051, E-052, E-058, E-059)

**Live missed updates vs Updatest (2026-12-22):**

| App | Ours | Updatest live | Root cause |
|---|---|---|---|
| Hopper Disassembler | current (cask 6.7.0) | update 6.7.0 (Homebrew Catalog) | `-demo` collapses to plain → equal (`VersionComparison.swift:12-14,45,211,222,237-238`) |
| magpie | current (cask 0.1.7025) | update 0.1.7117 (GitHub) | GitHub discovery only from Sparkle feed (`GithubSource.swift:24-26`) |
| Rex | current (cask 1.0.1) | update 1.0.2 (2511) (Sparkle) | build-only update dropped (`AppcastParser.swift:84-110`; `VersionOracle.swift:124-126`) |
| Orca | current (cask 1.3.1 suppresses 1.4.319) | update 1.4.319 (Electron) | cask name match without bundle-ID contradiction (`CaskResponse.swift:188-205`) |
| ChatGPT | not scanned (~/Applications) | update 26.1215.61830 (Updatest Network) | scan root + missing crowd/vendor source |
| Claude | current (cask 19.39161.4) | update 19.39161.7 (Updatest Network) | missing crowd/vendor source |
| Ghostty | current (cask 1.4.0) | update 18457→19211 (Updatest Network) | missing source/build metadata |
| T3 Code (Nightly) | current (cask same) | update 0.1.18-nightly.20261222.6627 (Updatest Network) | missing source |

**Competitor capabilities verified:** Updatest Network $1.99/mo or $12.99/yr (crowd data; Open... semantics); System updates via gdmf/swscan/softwareupdate; GitHub token 5,000/hr vs 60 + rate-limit headers; ETag discipline; in-app Homebrew adoption; verified-installs marketing claim (security model unobservable). MacUpdater: 3-rung quit ladder, hidden auto-update options, DB until 2026-12-31.

**Implication:** our source coverage is not yet competitive on live data; fix M1 correctness (T1–T8) before parity work.
