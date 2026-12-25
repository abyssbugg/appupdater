# 04 — Application Discovery Analysis (Phase 3)

**Scope:** How AppUpdater, Updatest, and MacUpdater discover installed applications and other software; what each inventory contains; where the inventories diverge.
**Evidence:** E-002, E-005, E-006, E-011, E-012, E-013, E-018, E-022, E-023, E-031, E-038, E-039

## 1. Discovery mechanisms compared

| Aspect | AppUpdater (ours) | Updatest 3.1.3 | MacUpdater 3.5.0 |
|---|---|---|---|
| Default scan roots | UI/AppState default: `/Applications` only; CLI default: `/Applications` + configured custom locations | `/Applications` + `~/Applications` (observed 68 apps incl. ChatGPT, ChatGPT Go, ChatGPT Ollama, Claude Code URL Handler) | `/Applications` + `~/Applications` + non-app software (observed 70 records incl. temurin-27 JDK, Open in ZCode.workflow) |
| Recursion | Non-recursive; `.app` bundles only | Recursive app discovery (INFERRED from inventory); also Homebrew formulae (205) and system updates in launch snapshot | Recursive app discovery (INFERRED); also non-app software list (bundled docs) |
| System apps | Includes Safari (verdict unknown) | Excludes Safari (system app) | Excludes Safari |
| MAS detection | Checks `Contents/_MASReceipt/_MASReceipt` — **wrong path**; real receipt is `Contents/_MASReceipt/receipt` | Detects App Store apps (TestFlight, Windows App, Urban VPN, BlueMail, Developer, etc. reported via `appStore` source) | Tracks App Store apps (ut counts 1/2 on those records) |
| Bundle metadata | Info.plist with fixups; CFBundleIdentifier, short version, build, SUFeedURL, SUPublicEDKey, SUDefaultChannel; signatureTeamID left nil | Info.plist + Sparkle feed + Electron metadata + GitHub links + MAS receipt | Info.plist + savedAppInfo3.plist + DB lookup |
| Duplicate bundle IDs | Rows keyed by bundleIdentifier for install/ignore/details; duplicates collide | Not observed (no duplicate IDs in this inventory) | Not observed |
| Non-app software | Not supported | Homebrew formulae (205) + system updates in snapshot | Supported (bundled docs: non-app software list; observed JDK and workflow) |
| Inventory persistence | scan.json (CLI) / in-memory + check cache | `launch_snapshot.json` (68 applications, 205 formulae, system updates) | `savedAppInfo3.plist` (70 records) |
| Custom locations | Supported (CLI + settings) | Not observed | Not observed |

**Confidence:** VERIFIED for observed inventories and code paths (E-011, E-012, E-013, E-018, E-022, E-023); INFERRED where marked.

## 2. The MAS receipt bug (P0)

`Scanner.swift` checks `Contents/_MASReceipt/_MASReceipt`. Real Mac App Store receipts are stored at `Contents/_MASReceipt/receipt` (verified on TestFlight, Windows App, Urban VPN, BlueMail, Developer — E-018). Consequences:

- `scan.json` contains **zero** entries with `isMacAppStore = true`.
- `MASSource` never runs for any app.
- Every installed MAS app is reported **unknown** ("No Source") while Updatest (`appStore`) and MacUpdater report them **current**.
- Affected in this inventory: BlueMail, Developer, TestFlight, Urban VPN, Windows App (5 apps); likely more in a typical install.

This is the single highest-impact discovery defect: it silently disables an entire source strategy and mislabels a whole class of apps.

## 3. Inventory comparison (normalized, 65 apps)

Ours: 65 apps from `/Applications` (CLI scan, E-012). Updatest: 68 apps (E-022). MacUpdater: 70 records (E-023). Differences: Updatest/MacUpdater include `~/Applications` apps (ChatGPT, ChatGPT Go, ChatGPT Ollama, Claude Code URL Handler) and exclude Safari; MacUpdater additionally includes temurin-27 JDK and Open in ZCode.workflow (non-app software). Our 65 rows:

| App | Installed (short/build) | Our verdict | Our candidates | Updatest sources | Updatest current | Updatest candidate | MacUpdater newest / hu |
|---|---|---|---|---|---|---|---|
| 1Password | 8.12.52-18.NIGHTLY | current | cask:8.12.50 | homebrew,electron | 8.12.52-18.NIGHTLY | — | 8.12.50 / no |
| AdGuard | 2.21 Nightly 8 (2654) | unknown | — | homebrew,sparkle | 2.21 Nightly 8,2654 | — | 2.20.5 / no |
| Alcove | 1.7.11 (208) | current | cask:1.7.11 | homebrew | 1.7.11,208 | — | 1.7.11 / no |
| Antigravity | 2.42.0 | current | cask:2.42.0 | homebrew,electron | 2.42.0 | — | 2.42.0 / no |
| BlueMail | 1.143.73 (23421) | unknown | — | appStore | 1.143.73,23421 | — | 1.143.73 / no |
| Brave | 159.1.101.67 (201.67) | current | cask:1.101.67.0 | homebrew,sparkle | 159.1.101.67,201.67 | — | 159.1.101.67 / no |
| ByteRover | 4.2.0 | unknown | — | electron | 4.2.0 | — | 4.2.0 / no |
| CactusVPN | 7.4 (132) | unknown | — | — | 7.4,132 | — | 7.4 / no |
| Capy | 0.13.2 | current | cask:0.13.1,unknown:0.13.2 | homebrewCatalog,electron | 0.13.1 | — | 0.13.1 / no |
| Chrome | 159.0.8154.113 (8154.113) | current | cask:159.0.8154.113 | homebrew | 159.0.8154.113,8154.113 | — | 159.0.8154.113 / no |
| Claude | 19.39161.4 | current | cask:19.39161.4 | homebrew,electron | 19.39161.4 | — | 19.39161.4 / no |
| CleanMyMac_5_CLI | 1.0.0 (10000.0.2607141452) | current | cask:1.0.0 | homebrew | 1.0.0,10000.0.2607141452 | — | 1.0.0 / no |
| Code | 1.151.1 | current | cask:1.151.1 | homebrew,electron,gitHub | 1.151.1 | — | 1.151.1 / no |
| Codenotch | 1.29.0 (31) | unknown | — | sparkle | 1.29.0,31 | — | 1.29.0 / no |
| Cursor | 3.35.19 | current | cask:3.35.11 | homebrew,electron | 3.35.11 | — | 3.35.11 / no |
| DeepSeek Harness | 0.3.0-rc.4 | current | cask:0.3.0-rc.4 | homebrewCatalog,electron | 0.3.0-rc.4 | — | 0.3.0-rc.4 / no |
| Developer | 11.1.2 (1112.2.3) | unknown | — | appStore | 11.1.2,1112.2.3 | — | 11.1.2 / no |
| Devin | 3.17.27 | current | cask:3.14.30833 | homebrewCatalog,electron | 3.17.27 | — | 3.17.22 / no |
| DuckDuckGo | 1.220.0 (907) | current | cask:1.220.0 | homebrewCatalog,sparkle | 1.220.0,907 | — | 1.220.0 / no |
| ego lite | 0.6.5.39 (6.5.39) | current | cask:0.6.5.39 | homebrewCatalog | 6.5.39,6.5.39 | — | 0.6.5.39 / no |
| ExpressVPN | 14.4.0 | unknown | — | homebrew | 14.4.0 | — | 14.4.0 / no |
| Factory | 1.38.0 (17289) | current | cask:1.38.0 | homebrew,electron | 1.38.0,17289 | — | 1.38.0 / no |
| Figma | 126.13.7 | current | cask:126.13.7 | homebrew,electron | 126.13.7 | — | 126.13.7 / no |
| Folx | 5.34 (14042) | current | cask:5.34 | homebrew,sparkle | 5.34,14042 | — | 5.34(14042) / no |
| FreeMilk | 2.6.0 (1269) | unknown | — | sparkle | 2.6.0,1269 | — | 2.5.0 / no |
| Ghostty | 1.4.0 (18457) | current | cask:1.4.0 | homebrew,sparkle,gitHub,api | 1.4.0,18457 | — | 1.4.0 / no |
| Grammarly Desktop | 1.219.1 (1.219.1.1) | unknown | — | homebrew,sparkle | 1.219.1,1.219.1.1 | — | 1.219.1 / no |
| Granola | 7.971.4 | current | cask:7.971.4,unknown:7.971.5 | homebrewCatalog,electron | 7.971.4 | — | 7.971.4 / no |
| Grok Bot | 1.14.0 | current | cask:1.14.0 | homebrew,electron | 1.14.0 | — | 1.14.0 / no |
| Hark | 0.1.29 | current | cask:0.1.29 | homebrewCatalog | 0.1.29 | — | 0.1.29 / no |
| Hex Fiend | 2.18.1 (1728795549) | current | cask:2.18.1,github:v2.18.1 | homebrew,sparkle,gitHub | 2.18.1,1728795549 | — | 2.18.1 / no |
| Hopper Disassembler | 6.7.0-demo (42.6320128) | current | cask:6.7.0 | homebrewCatalog,sparkle | 6.7.0-demo,42.6320128 | homebrewCatalog:6.7.0 | 6.7.0-demo / no |
| IceHub | 1.0.0 (1) | unknown | — | — | 1.0.0,1 | — | 1.0.0 / no |
| IDmelon Pairing Tool | 1.1.5 (6) | unknown | — | — | 1.1.5,6 | — | 1.1.5 / no |
| Kiro | 1.7.61 | current | cask:1.7.61 | homebrew,electron | 1.7.61 | — | 1.7.61 / no |
| Linear | 1.32.10 | current | cask:1.32.10 | homebrew,electron | 1.32.10 | — | 1.32.10 / no |
| MacUpdater | 3.5.0 (17599) | current | cask:3.5.0 | homebrewCatalog,sparkle | 3.5.0,17599 | — | 3.5.0 / no |
| magpie | 0.1.7063 | current | cask:0.1.7025 | homebrewCatalog,gitHub | 0.1.7063 | — | 0.1.7036 / no |
| Merlin | 1.6.8 | current | unknown:1.6.8 | electron | 1.6.8 | — | 1.6.8 / no |
| Mloca | 1.0 (1) | unknown | — | — | 1.0,1 | — | 1.0 / no |
| Muse | 18.2 (1143315753) | current | cask:4.0 | sparkle | 18.2,1143315753 | — | 18.2 / no |
| Ollama | 0.40.25 | current | cask:0.40.25 | homebrew,gitHub | 0.40.25 | — | 0.40.25 / no |
| Orca | 1.4.316 | current | cask:1.3.1,unknown:1.4.319 | electron,gitHub | 1.4.316 | electron:1.4.318,gitHub:1.4.318 | 1.4.316 / no |
| Parallels Desktop | 27.1.0 (58756) | update | cask:27.1.0-58756 | homebrewCatalog | 27.1.0,58756 | — | 27.1.0 / no |
| PureMac | 3.6.0 (35) | current | cask:3.5.0 | homebrew,gitHub | 3.6.0,35 | — | 3.5.0 / no |
| Rex | 1.0.2 (2496) | current | cask:1.0.1 | homebrewCatalog,sparkle | 1.0.2,2496 | — | 1.0.2 / no |
| Safari | 27.4 (22626.2.3.11.1) | unknown | — | — | — | — | — / — |
| Signal Beta | 8.40.0-beta.4 (1) | current | cask:8.40.0-beta.4,unknown:8.39.3 | homebrewCatalog,electron | 8.40.0-beta.4,1 | — | 8.40.0-beta.4 / no |
| Slack | 4.53.304 (453000304) | current | cask:4.53.304 | homebrew,electron | 4.53.304,453000304 | — | 4.53.304 / no |
| Spotify | 1.3.14.3042 | current | cask:1.3.14.3042 | homebrew | 1.3.14.3042 | — | 1.3.14.3042 / no |
| T3 Code (Nightly) | 0.1.18-nightly.20261221.6559 | current | cask:0.1.18-nightly.20261221.6559,unknown:0.1.17 | homebrewCatalog,electron,api | 0.1.18-nightly.20261221.6559 | — | 0.1.18-nightly.20261221.6559 / no |
| Tailscale | 1.106.7 (101.106.7) | current | cask:1.106.7 | sparkle | 1.106.7,101.106.7 | — | 1.106.7 / no |
| Telegram | 7.5.4 | current | cask:7.5.3 | — | 7.5.3 | — | 7.5.3 / no |
| Tern | 1.0.2 | unknown | — | gitHub | 1.0.1 | — | 1.0.1 / no |
| TestFlight | 4.4.0 (692.1) | unknown | — | appStore | 4.4.0,692.1 | — | 4.4.0 / no |
| The Unarchiver | 4.3.9 (147) | current | cask:4.3.9 | — | 4.3.9,147 | — | 4.3.9 / no |
| Updatest | 3.1.3 (20261215.1548) | current | cask:3.1.3 | sparkle | 3.1.3,20261215.1548 | — | 3.1.3 / no |
| Urban VPN | 2.5.2 (369) | unknown | — | appStore | 2.5.2,369 | — | 2.5.2 / no |
| VigilPC | 2.0.1 (1) | unknown | — | sparkle | 2.0.1,1 | — | 2.0.1 / no |
| Warp | 0.2026.12.16.08.18.00 | current | cask:0.2026.12.16.08.18.00 | homebrew | 0.2026.12.16.08.18.00 | — | 0.2026.12.16.08.18.00 / no |
| WhatsApp | 27.1.19 (1139994972) | current | cask:27.1.19 | homebrew,sparkle | 27.1.19,1139994972 | — | 27.1.19 / no |
| Windows App | 11.4.5 (3151) | unknown | — | appStore | 11.4.5,3151 | — | 11.4.5 / no |
| Wispr Flow | 1.6.1898 | current | cask:1.6.1898 | homebrew,electron | 1.6.1898 | — | 1.6.1898 / no |
| Xcode | 27.3 (25500.43.5) | unknown | — | — | 27.3,25500.43.5 | — | 27.3 / no |
| ZCode | 4.2.1 (4.2.1.11467) | current | cask:4.2.1 | homebrew,electron | 4.2.1,4.2.1.11467 | — | 4.2.1 / no |

## 4. Verdict distribution and coverage

| Metric | AppUpdater | Updatest | MacUpdater |
|---|---|---|---|
| Apps inventoried | 65 | 68 | 70 records |
| Apps with at least one source candidate | 46 (45 current + 1 update) | 63 of 68 (5 no source: CactusVPN, IceHub, IDmelon, Mloca, Xcode) | 65 of 70 (5 no source: Safari excluded; CactusVPN/IceHub/IDmelon/Mloca/Xcode listed with version but no update) |
| Unknown / no source | 19 | 5 | 5 |
| Reported updates | 1 (Parallels — false positive) | 1 (Hopper — arguable false positive) | 0 |
| MAS apps correctly identified | 0 | 5+ | 5+ |

**Interpretation:** Our unknown rate (19/65 = 29%) is inflated by three distinct causes: (a) MAS receipt bug (5 apps), (b) Sparkle current→unknown (AdGuard, Codenotch, FreeMilk, VigilPC = 4 apps), (c) cask/Electron/GitHub matching gaps (Grammarly, ExpressVPN, ByteRover, Tern = 4 apps), plus 5 apps genuinely without public sources (CactusVPN, IceHub, IDmelon, Mloca, Xcode) and Safari (system app). Fixing (a)–(c) would reduce unknowns from 19 to 6 (5 no-source + Safari), matching competitor coverage.

## 5. Discovery gaps and recommendations

1. **Fix MAS receipt detection** (P0): check `Contents/_MASReceipt/receipt` (and legacy `_MASReceipt` only as fallback). Add fixture test with a real receipt layout.
2. **Scan `~/Applications` by default** (P1): align with competitors; keep custom roots.
3. **Exclude system apps** (P2): Safari and other Apple system apps should be classified (system / not-updatable) rather than unknown; competitors exclude them.
4. **Non-app software** (P2, differentiator): Homebrew formulae and system updates are in Updatest's snapshot and MacUpdater's inventory; ours has none. Decide scope explicitly.
5. **Duplicate bundle IDs** (P1): key rows by path/id, not bundleIdentifier; rules and install requests should target the row.
6. **Signature/team ID capture** (P1): scanner leaves `signatureTeamID` nil; needed for installer authenticity verification and cask matching.
7. **Recursive discovery** (P2): nested apps in subfolders are missed; competitors' inventories suggest broader discovery.
8. **Inventory persistence** (P2): persist last scan for fast startup and offline display (Updatest launch_snapshot, MacUpdater savedAppInfo3).

## 6. Confidence and unknowns

- VERIFIED: our scan output (65 apps), MAS receipt path bug, inventory table, competitor counts.
- INFERRED: competitor recursion and exact root list (from inventory contents; no live UI).
- UNKNOWN: whether Updatest scans additional roots beyond `/Applications` and `~/Applications`; whether MacUpdater scans other volumes; exact system-app exclusion rules.

## Live UI update — 2026-12-22 (E-051, E-052)

Accessibility permission was granted after the initial pass; both apps were inspected live. Updatest now shows **10 updates available, 7 need your help** (Apps/Packages/System/Search tabs; Updatest Network source; System 1 update; "Unable to check Homebrew" warning). MacUpdater shows **70 apps, 0 updates, 0 ignored/hidden**, last scan 1 day ago, next scan in 9 minutes. This supersedes the earlier "Updatest 1 update / 68 apps snapshot" figures where they differ; the stored snapshot and prior captures remain valid historical evidence. See 02 and 03 for the full live trees.

## Addendum — 2026-12-24 (E-051, E-052, E-062)

- **Ground truth counts:** `/Applications` 64 `.app` + `/Applications/Utilities/Feedback Assistant.app` = **65** (our scan); `~/Applications` now **5** `.app` (ChatGPT, ChatGPT Go, ChatGPT Ollama, Claude Code URL Handler, Hisagi — Audit B saw 4 before Hisagi); `/System/Applications` **47** `.app`. Competitors exclude system apps and include `~/Applications`.
- **Live inventories:** Updatest shows **10 updates available, 7 need your help** (Apps/Packages/System/Search; System 1 update); MacUpdater shows **70 apps, 0 ignored, 0 hidden, 0 updates**; ours 65 apps, 1 false update (Parallels), 19 unknown.
- **MAS multi-track:** ChatGPT lives in `~/Applications` and is not the App Store train; Updatest reports it via Updatest Network (26.1215.41732→26.1215.61830), MacUpdater shows 26.1215.41732 current. Our MAS source never runs due to the receipt path bug (`Scanner.swift:39,94-99`).
- **System apps:** Safari is included by our scanner and reported unknown; both competitors exclude it. Recommend classifying system apps rather than listing them as unknown.
