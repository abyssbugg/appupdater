# 02 — Updatest Analysis (Phase 1–2)

**Application:** Updatest 3.1.3 (build 20261215.1548)
**Bundle:** `/Applications/Updatest.app` — `app.updatest.Updatest`
**Vendor:** Workbrew (© Workbrew 2026)
**Evidence:** E-003, E-005, E-008, E-009, E-010, E-022, E-024, E-030, E-034, E-036, E-040

## 1. Bundle and architecture inventory

| Attribute | Observation | Confidence |
|---|---|---|
| Executable | `Contents/MacOS/Updatest`, universal x86_64 + arm64 | VERIFIED (E-003) |
| Minimum OS | `LSMinimumSystemVersion` 15.0 | VERIFIED |
| UI technology | Native SwiftUI/AppKit (linked SwiftUI, AppKit, WebKit; no Electron framework) | VERIFIED (otool -L, E-003); INFERRED for SwiftUI usage |
| Embedded frameworks | `Sparkle.framework` 2.10.1 (self-update only) | VERIFIED (E-003) |
| Linked system frameworks | Foundation, AppKit, SwiftUI, WebKit, StoreKit, LocalAuthentication, CryptoKit, ServiceManagement, Network, Security, SystemConfiguration, IOKit, CFNetwork, CoreServices, CoreGraphics, DeveloperToolsSupport | VERIFIED (otool -L) |
| Entitlements | `com.apple.security.automation.apple-events` = true (hardened runtime, not sandboxed) | VERIFIED (codesign) |
| Signing | Developer ID Application: Huge Ideas (J7Y6D5GNLH); notarization ticket stapled; Gatekeeper accepted | VERIFIED |
| Resources | `AppIcon.icns`, `Assets.car`, `Credits.rtf` only; no `.lproj` app resources | VERIFIED |
| Localization | English-only resource surface (no app `.lproj`; Sparkle has its own localizations). UI strings may be compiled into the binary; no localized resources observed. | VERIFIED for resources; INFERRED for English-only UI |
| URL schemes / document types | None declared in Info.plist | VERIFIED |
| Helper apps / XPC / daemons | None in bundle (only Sparkle's Updater.app/Autoupdate/XPCServices) | VERIFIED |
| Login item | Present in System Events login items ("Updatest") | VERIFIED (E-032) |
| Background components | None installed as LaunchDaemons/LaunchAgents | VERIFIED (E-031) |
| Self-update | Sparkle 2.10.1; `SUFeedURL` https://updatest.app/download/appcast.xml; `SUPublicEDKey`; `SUEnableAutomaticChecks` true; `SUAllowsAutomaticUpdates` false; `SUScheduledCheckInterval` 14400 (4 h) | VERIFIED (Info.plist) |
| ATS | `NSAllowsArbitraryLoads` = true | VERIFIED |
| Apple Events | `NSAppleEventsUsageDescription`: permission to open/close Terminal windows after running Homebrew commands | VERIFIED |

### Dependencies and likely purpose

- **Sparkle 2.10.1** — self-update framework (appcast + EdDSA). VERIFIED embedded; purpose documented by Sparkle and Credits.rtf.
- **Homebrew / MAS CLI** — Credits.rtf credits Homebrew and `mas-cli`; published docs describe Homebrew and App Store integration. The app does not embed Homebrew or mas binaries; it invokes/reads them (INFERRED from docs + local caches; not observed executing).
- **System frameworks** — SwiftUI/AppKit UI; WebKit for release-notes/web content; StoreKit/App Store lookup; LocalAuthentication for Touch ID admin approval; CryptoKit/Security for verification; ServiceManagement for login item; Network/SystemConfiguration for connectivity.
- **No third-party UI/analytics SDKs observed** in linked libraries or bundle resources.

## 2. Local storage and preferences (observable)

| Path | Contents / purpose | Confidence |
|---|---|---|
| `~/Library/Application Support/Updatest/launch_snapshot.json` | Last scan snapshot: `applications` (68), `formulae` (205 casks/formulae), `systemUpdates`, `systemInstalledVersions`, check timestamps | VERIFIED (E-022) |
| `.../brew_api_cache.json` (~20 MB) + `brew_api_etag.txt` | Whole Homebrew cask/formula catalog cache + ETag | VERIFIED |
| `.../formula_deprecation_cache.json` | Homebrew deprecation data + ETag | VERIFIED |
| `.../github_etag_cache.json`, `github_repository_cache.json` | GitHub API ETag/repository discovery caches | VERIFIED |
| `.../updatest_network_cache.json` | Updatest Network version reports (11 bundle IDs at time of inspection) | VERIFIED |
| `.../app_preferences.json` | 122 per-app entries keyed `bundleID|path` with `notes`, `stableId` (per-app user state; no global settings found here) | VERIFIED (E-030) |
| `~/Library/Caches/app.updatest.Updatest/Cache.db` | URL cache: GitHub API/release pages, Electron `latest-mac.yml`, Sparkle appcasts, iTunes lookup, updatest.network appcast | VERIFIED (E-024) |
| `~/Library/Preferences/app.updatest.Updatest.plist` | Window frames/split view state only (5 keys) | VERIFIED |

**Observed network endpoints (from URL cache, E-024):** `api.github.com/repos/.../releases/latest`, `github.com/.../releases`, `raw.githubusercontent.com/.../appcast.xml`, Electron `latest-mac.yml` / `RELEASES.json` (including arm64/universal variants), vendor Sparkle appcasts (Grammarly, AdGuard nightly, DuckDuckGo, Rex, Signal, Hex Fiend), `itunes.apple.com/lookup?...&country=US`, `downloads.updatest.network/releases/3.1.3/appcast.xml`, `www.corecode.io/macupdater/macupdater3.xml` (MacUpdater's own feed, checked as an app).

## 3. Feature inventory (documented + observed)

Sources: published howto/changelog/integration/network pages (E-008), prior UI audit (E-009, E-010), snapshot data (E-022), local caches (E-024), bundle metadata (E-003).

### 3.1 Navigation and main surfaces

| Feature | Location | Behavior | Confidence |
|---|---|---|---|
| Apps / Packages / System sidebar | Main window sidebar (3.1.0+) | Apps = installed apps; Packages = Homebrew casks/formulae; System = macOS Software Update + Homebrew itself | VERIFIED (changelog, snapshot, prior capture) |
| Updates / Installed / Search | Top capsule tabs (prior capture) | Filter to updates, all installed, or search | OBSERVED (E-010) |
| Updates Only filter | View menu / filters (3.1.1+) | Shows only items with an update; matches sidebar count; Update All works | VERIFIED (changelog) |
| Filter / Sort / Source / Type menus | Toolbar + View menu (3.1.3) | Filter, source, type, sort; current tab options in View menu | VERIFIED (changelog, prior capture) |
| Layout modes | Toolbar List/Box (compact list/grid) | Compact list vs grid | OBSERVED (prior audit) |
| Search | Toolbar search | Finds apps and Homebrew casks (3.1.2) | VERIFIED (changelog) |
| Detail inspector | Right pane | Installed/available versions, source versions, compatibility, download URL, release notes, last checked, notices; resizable width persisted (3.1.3) | VERIFIED (website, changelog, prior capture) |
| Empty state | Detail pane | "No Selection — Select an app to view more details." | OBSERVED (E-010) |
| Footer | Bottom bar | Last check/next check, Homebrew definitions refresh, Updatest Network sync countdown; wrench, Terminal command prompt, sidebar toggle | OBSERVED (E-010) |
| Menu bar | Status item | Count badge (e.g. "⬆ 7"), "App Updates (N)" submenu listing pending apps, Refresh, Open, Settings, Check for Updates, Quit | OBSERVED (E-009, E-010) |

### 3.2 Discovery and sources

| Feature | Behavior | Confidence |
|---|---|---|
| Scan locations | `/Applications` + `~/Applications` (observed inventory includes ~/Applications apps); Settings → Discovery locations; removing a location stops watching immediately (3.1.3) | VERIFIED (snapshot, changelog) |
| Homebrew | Installed casks/formulae via Homebrew; catalog matching for non-Homebrew apps; whole catalog cached (~20 MB) with ETag; reads catalog even without Homebrew installed | VERIFIED (website, snapshot, cache) |
| Sparkle | Reads `SUFeedURL`; shows release notes; min/max macOS + hardware requirements; EdDSA; static feed guidance | VERIFIED (website integration page, cache) |
| Mac App Store | Automatic via Apple lookup; local country storefront; macOS compatibility gating | VERIFIED (website, cache iTunes country=US) |
| Electron | Reads `app-update.yml`, checks `latest-mac.yml` (arm64/x64/universal variants); SHA-512 verification; direct install when compatible | VERIFIED (website integration, cache) |
| GitHub Releases | Finds GitHub links anywhere in bundle; repo becomes source once a release matches installed version and shares app name or Mac asset name; platform filtering (no iOS/Windows releases) | VERIFIED (website integration, changelog) |
| Updatest Network | Optional paid add-on: anonymous version reports from other Macs; sources first; low-report versions hidden; betas hidden; version-only (no downloads); sharing on by default, can disable | VERIFIED (website network page) |
| Manual sources | Add Homebrew cask or GitHub repo per app; replaces a wrong GitHub match (3.1.3) | VERIFIED (howto, changelog) |
| Homebrew adoption | Adopt existing app into Homebrew cask; suggested cask or manual token; settings/data untouched; unadopt anytime; paid MAS warning | VERIFIED (howto, website) |
| System updates | macOS Software Update + Homebrew self-update; re-check apps after macOS update | VERIFIED (howto, changelog, snapshot) |
| Packages | Homebrew casks and formulae, dependencies, update/uninstall/adopt/sync | VERIFIED (website, snapshot, changelog) |
| App Store / vendor handoff | Update button behavior depends on source: Homebrew adopted → in-app install; Sparkle/Electron → open app updater; MAS → App Store; GitHub/manual/Network → browser download page | VERIFIED (howto) |

### 3.3 Update execution and safety

| Feature | Behavior | Confidence |
|---|---|---|
| Update / Update All | Per-row Update…, Update All; serial/parallel behavior not observed live | VERIFIED (UI capture, website); concurrency UNTESTED |
| In-app installs | Compatible downloads from GitHub, Electron, Homebrew catalog, Sparkle packages, added sources install directly; otherwise opens app/site | VERIFIED (integration page) |
| Verification | Checksum, version, app identity, developer signature checked before installing; failure leaves installed app unchanged | VERIFIED (integration page) |
| Admin authorization | Updates needing admin password install in Updatest; Update All asks once; optional Touch ID; password never stored | VERIFIED (website) |
| Homebrew updates | Runs Homebrew without prompting; some updates must run in Terminal; "Update in Terminal…" available; Homebrew declines show Homebrew's message (3.1.3) | VERIFIED (howto, changelog) |
| Release notes | Shown in list (toggle in Settings → General, 3.1.3) and details | VERIFIED (changelog) |
| Ignore / skip | Ignore an update or app; ignored apps excluded from Network sharing | VERIFIED (howto/network, prior audit) |
| Sync | Keep Homebrew's record current when an app updates itself (3.1.0) | VERIFIED (changelog) |
| Debug info | Show Debug Info lists latest version per source and why a found update is hidden (3.1.2) | VERIFIED (changelog) |
| Notifications | Not explicitly documented in fetched pages; menu bar count and VoiceOver count (3.1.2) are documented | UNKNOWN for notification behavior |
| Onboarding | Not documented in fetched pages; prior audit did not capture | UNKNOWN |

### 3.4 Settings (documented categories)

From changelog/howto references: Settings → General (Show release notes in list, Open at login, Appearance), Discovery (locations, "Updates for other versions of macOS"), Installation (Show App Store options for Terminal), Updatest Network (sharing), plus Homebrew adoption and manual sources. Exact pane inventory not live-observed (Accessibility blocked). Confidence: VERIFIED for named settings; UNKNOWN for complete list.

## 4. Accessibility and system integration

- Menu bar count is read by VoiceOver (3.1.2 changelog). VERIFIED (published).
- Prior audit observed accessibility tree for main window and menu bar; rows/buttons exposed. OBSERVED (E-009, E-010).
- Login item present; Apple Events entitlement for Terminal automation; no helper daemon or privileged tool in bundle. VERIFIED.
- Dark/light appearance: prior capture shows dark mode; Appearance setting exists (3.1.2 fix). VERIFIED (changelog/capture).

## 5. Strengths and weaknesses (evidence-based)

**Strengths**
- Broad source coverage: Homebrew (installed + catalog), Sparkle, MAS, Electron, GitHub, Updatest Network, manual sources, system updates (E-008, E-022).
- Rich, modern UI: Apps/Packages/System, per-row source + inline Update, Update All, menu-bar count + submenu, footer freshness chips (E-010).
- In-app verified installs including admin/Touch ID, Homebrew adoption, Sync, release notes, compatibility gating (E-008, E-036).
- Strong developer documentation (integration page) and public changelog (E-008).
- Notarized, hardened runtime, minimal entitlements, Sparkle self-update (E-003).

**Weaknesses / limits observed**
- Updatest Network is a paid server-backed add-on; version-only, no downloads; sharing on by default (privacy consideration) (E-008).
- Homebrew source failed for 28 of 68 apps in the snapshot (`failedSources: ["homebrew"]`) — likely environment/CLI state; still a coverage signal (E-022).
- Candidate updates at inspection: 2 (Hopper Disassembler, Orca); Hopper's 6.7.0 vs installed 6.7.0-demo is arguably a false positive (same demo release) (E-022, E-015).
- Localization: bundle ships no app `.lproj` resources; English-only surface observed (E-003).
- No public CLI; automation surface not documented (UNKNOWN).
- Live UI behavior (notifications, onboarding, settings panes) not verified this session due to Accessibility permission (E-021).

## Live UI observation — 2026-12-22 (Accessibility granted; E-051)

After the owner granted Accessibility permission, Updatest 3.1.3 was inspected live via its accessibility tree (window 1218x652, title "Apps – 10 updates available, 7 need your help"):

- **Sidebar:** Apps (10 updates) | Packages | System (1 update) | Search.
- **Toolbar:** Refresh, Update All; sortable columns App / Installed / Available / Source.
- **Visible update rows:**
  - Hopper Disassembler 6.7.0-demo → 6.7.0 — Homebrew Catalog — **Update** button.
  - magpie 0.1.7063 → 0.1.7117 — GitHub — **Update** button; inline release notes (Improvements/Plugins/Install, links to usemagpie.ai and GitHub release).
  - Rex 1.0.2 (2496) → 1.0.2 (2511) — Sparkle — **Update** button.
  - ChatGPT 26.1215.41732 → 26.1215.61830 — Updatest Network — **Open...** button (two-people icon).
  - Claude 19.39161.4 → 19.39161.7 — Updatest Network — **Open...**.
  - Ghostty 18457 → 19211 — Updatest Network — **Open...**.
  - Orca 1.4.316 → 1.4.319 — Electron — **Open...**; inline release notes (v1.4.318/v1.4.317, links).
  - T3 Code (Nightly) 0.1.18-nightly.20261221.6559 → 0.1.18-nightly.20261222.6627 — Updatest Network — **Open...**.
- **Status:** "Unable to check Homebrew" warning with Learn More; wrench menu; Terminal Command Prompt; sidebar toggle; "No App Selected" detail pane.
- **Interpretation:** Updatest now surfaces a **Updatest Network** source (vendor/network feed) and a **System** tab (1 update), plus a "need your help" class of updates that require manual action (Open... rather than Update). This is broader than the earlier 2026-11-05 capture and the stored snapshot (68 apps / 1 update). The live count is 10 updates (7 need help), with 3 directly actionable (Hopper, magpie, Rex) and 5 visible Open... rows (tree truncated at 219; 2 more rows not read).
- **Caveat:** the owner was interacting with the window during inspection (computer-use paused), so the tree may reflect a transient state; no actions were taken.

## Addendum — 2026-12-24 (Audit B verification; E-051, E-058, E-059)

- **Updatest Network (paid crowd-data add-on):** website pricing **$1.99/month** or **$12.99/year** (up to 3 / 10 Macs, Lemon Squeezy); free tier includes all public sources, verified installs, Update All, password updates, Homebrew packages/adoption/sync, macOS + Homebrew updates in System. Binary strings: "The Updatest Network finds updates for apps that Updatest can't check on its own. Everything else in Updatest is free."; "Activate Updatest Network"; "Your Updatest Network subscription has expired"; "Could not reach Updatest Network for license request". Live rows sourced from Updatest Network use **Open...** (not Update), consistent with "never supplies download links" (INFERRED; no direct doc quote).
- **System updates:** live **System (1 update)** tab; binary strings `https://gdmf.apple.com/v2/assets`, `https://swscan.apple.com/content/catalogs/others/index-`, `/usr/sbin/softwareupdate`, `MobileSoftwareUpdate`, `SoftwareUpdateNotesService`.
- **GitHub handling:** binary strings: "Optional. Updatest reads releases from GitHub's pages first, and asks GitHub's API only when it can't. A token lets it ask the API 5,000 times an hour instead of 60."; `X-RateLimit-Remaining`, `X-RateLimit-Reset`, `apiRateLimitedUntil`, `https://api.github.com/rate_limit`; keychain token storage.
- **ETag discipline:** `brew_api_etag.txt`, `etagCachePath`, `etag`; storage `brew_api_cache.json` + etag, `github_etag_cache.json` (E-005).
- **In-app Homebrew adoption:** strings "Adopt with Homebrew", "Bring existing apps into Homebrew", "Unadopt", "Homebrew Available option", "Adopting runs the installer again, replacing …"; live UI "Unable to check Homebrew" warning with other sources still populated (graceful degradation).
- **Install mechanism:** no helper/daemon in bundle; `NSAppleEventsUsageDescription` says "permission to open/close Terminal windows after running Homebrew commands" (AppleScript/Terminal for brew; INFERRED for exact flow).
- **Live UI (2026-12-22):** 10 updates available, 7 need your help; Apps/Packages/System/Search; rows Hopper 6.7.0-demo→6.7.0 (Homebrew Catalog, Update), magpie 0.1.7063→0.1.7117 (GitHub, Update + inline release notes), Rex 1.0.2(2496)→1.0.2(2511) (Sparkle, Update), ChatGPT/Claude/Ghostty/T3 Code via Updatest Network (Open...), Orca 1.4.316→1.4.319 (Electron, Open... + inline release notes).
