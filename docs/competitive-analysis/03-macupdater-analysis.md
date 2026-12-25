# 03 — MacUpdater Analysis (Phase 1–2)

**Application:** MacUpdater 3.5.0 (build 17599) — "Final Edition", discontinued 2026-01-01
**Bundle:** `/Applications/MacUpdater.app` — `com.corecode.MacUpdater`
**Vendor:** CoreCode Limited (© 2025)
**Evidence:** E-004, E-006, E-007, E-010, E-023, E-025, E-026, E-027, E-031, E-035, E-040

## 1. Bundle and architecture inventory

| Attribute | Observation | Confidence |
|---|---|---|
| Executable | `Contents/MacOS/MacUpdater`, universal x86_64 + arm64 | VERIFIED (E-004) |
| Minimum OS | `LSMinimumSystemVersion` 12.4 (Info.plist); bundled readme says macOS 13 Ventura | VERIFIED (discrepancy noted) |
| UI technology | Native AppKit (linked AppKit, QuartzCore, WebKit; nib-based; `NSPrincipalClass` JMDocklessApplication; `NSMainNibFile` MainMenu) | VERIFIED |
| Embedded frameworks | None (no Sparkle.framework in bundle); self-update via built-in Sparkle-derived code (Info.plist SUFeedURL/SUPublicEDKey/SUPublicDSAKeyFile) | VERIFIED (no framework; INFERRED built-in updater) |
| Linked system frameworks | Foundation, AppKit, ApplicationServices, CoreFoundation, CoreGraphics, CoreServices, DiskArbitration, IOKit, QuartzCore, Security, ServiceManagement, SystemConfiguration, UniformTypeIdentifiers, UserNotifications, WebKit, libxml2, libcompression, libz | VERIFIED (otool -L) |
| Entitlements | `com.apple.security.automation.apple-events` = true (hardened runtime, not sandboxed) | VERIFIED |
| Signing | Developer ID Application: CoreCode Limited (9D78DG5ACV); notarized; Gatekeeper accepted | VERIFIED |
| Helper tool | `Contents/Resources/com.corecode.MacUpdaterPrivilegedInstallHelperTool2` (universal, Developer ID, LaunchDaemon plist in `Contents/Library/LaunchDaemons/`, MachServices, `SMPrivilegedExecutables` in Info.plist) | VERIFIED |
| Other bundled executables | `installHelperTool` (unprivileged worker), `macupdater_client` (CLI), `macupdater_install` (standalone installer), `MacUpdaterInstallHelper.app`, `CrashHelper.app` | VERIFIED |
| Resources | `config.json.encr` (737 KB encrypted config), `countries.csv`, `countries_bad.txt`, `homepages.json` (2 MB), `inject.js`, `readability.js`, `content-blocker-cookie-notices.json.lzma`, `dsa_pub.pem`, fonts (Barlow), nibs, bundled HTML docs (readme/faq/history/privacy/credits) | VERIFIED |
| Localization | Bundle contains only `Base.lproj` and `en.lproj`; website lists 9 languages (English, Spanish, Ukrainian, Brazilian Portuguese, Italian, Chinese, German, French, Dutch) | VERIFIED (bundle); discrepancy with website noted |
| URL schemes | `macupdater-license`, `macupdaterlicense` (role Viewer) | VERIFIED |
| Document types | None declared | VERIFIED |
| Login item | Present ("MacUpdater") | VERIFIED (E-032) |
| Helper installed? | No: no LaunchDaemon or PrivilegedHelperTools entry for MacUpdater on this Mac | VERIFIED (E-031) |
| Self-update | `SUFeedURL` https://www.corecode.io/macupdater/macupdater3.xml; `SUPublicEDKey`; legacy `SUPublicDSAKeyFile` dsa_pub.pem | VERIFIED |

### Dependencies and likely purpose

- **WebKit + readability.js + inject.js + content-blocker-cookie-notices** — webview scraping tier for vendor pages/release notes (documented in prior repo research; INFERRED from resources).
- **UserNotifications** — update/scan notifications.
- **ServiceManagement + LaunchDaemon helper** — privileged installs without password (documented in FAQ/readme).
- **DiskArbitration / IOKit** — disk image/volume handling.
- **libxml2** — XML parsing (Sparkle feeds).
- **libcompression / libz** — archive handling.
- **No third-party frameworks embedded**; all code in main binary/helpers.

## 2. Local storage and preferences (observable)

| Path | Contents / purpose | Confidence |
|---|---|---|
| `~/Library/Application Support/MacUpdater/savedAppInfo3.plist` | 70 per-app records: `bid`, `n`, `p`, `v`, `sv`, `bv`, `nv`/`ns` (newest), `hu` (has update), `ut` (update type), `st`, `su`, `mi`, `ig` (ignore key), dates, icon data | VERIFIED (E-023) |
| `.../persistentCache.dict` | NSKeyedArchiver cache (645 KB) | VERIFIED |
| `.../MacUpdater.log` | Event log (1.6 MB); scan timings, errors, notifications, URLs | VERIFIED (E-006, E-025) |
| `.../NewDownloadBackups/`, `.../OldAppBackups/` | Backup directories (empty at inspection) | VERIFIED |
| `defaults com.corecode.MacUpdater` | Mostly `corelib_*` logging keys + window frames + `firstrun_3.5.0_usages`; hidden options documented in readme are not set | VERIFIED (E-006) |
| `/Library/LaunchDaemons/...` | No MacUpdater helper installed | VERIFIED (E-031) |

**Observed log facts (E-006, E-025):** "finished scanning 70 apps in 11 seconds" (2026-12-21 03:04) and "finished scanning 70 apps in 44 seconds" (06:18); repeated `assertion failed +[AppScanHelper scanAppAtPath:...]` errors; `testConnection: exiting with ERROR` XPC error; domains contacted include corecode.io, s3-us-west-2.amazonaws.com, staticcdn.duckduckgo.com, updateinfo.devmate.com, download-mac.grammarly.com, pkgs.tailscale.com, cdn.electronic.us, updatest.app, github.com, repoprompt.s3.us-east-2.amazonaws.com, hopperapp.com.

## 3. Product status (critical context)

Bundled readme/history/FAQ (E-007, E-035):

- MacUpdater 3 was **discontinued on 2026-01-01**; 3.5.0 (Jan 2026) is the final release, free-to-use including former "Pro" features.
- Daily maintenance stopped; "we don't verify updates anymore"; updatable app count drops from ~7,000 to ~3,500 and decreases; database server kept running only until **2026-12-31**; more false positives expected without maintenance.
- No MacUpdater 4; vendor invites licensing/acquisition.
- FAQ states Tier-1 support >6,500 apps (fully automatic updates) and Tier-2 >100,000 apps (version info only, not updatable); config contains manually curated entries for >60,000 apps updated ~12×/day (pre-discontinuation).
- At inspection, saved data has **0 apps flagged with updates** (`hu=0` for all 70), consistent with stale/deprecated backend (E-023).

## 4. Feature inventory (documented + observed)

Sources: bundled readme/FAQ/history (E-007), localizable strings (E-007), prior UI capture (E-010), saved data/log (E-006, E-023).

### 4.1 Main window and navigation

| Feature | Behavior | Confidence |
|---|---|---|
| Apps / Discover toolbar | Apps list; Discover tab (prior capture) | OBSERVED (E-010) |
| All Apps / Outdated Apps segmented | Toggle list scope | OBSERVED (E-010) |
| Filter popup | Show all / hide Mac App Store / hide non-automatically-updatable / Custom… (7-axis advanced filters, presets) | VERIFIED (readme, strings, history) |
| Search field | Always-visible search | OBSERVED (E-010) |
| Columns | Application, Installed Version, Newest Version, Info, Update; sortable (incl. release date, manufacturer via icon column) | VERIFIED (readme, capture) |
| Info button | Gray/blue/red; opens app info window (current/newest version, release notes, explanations) | VERIFIED (readme, strings) |
| Row update button | Update / Upgrade / Manual Update / Open AppStore / Updater button depending on support tier | VERIFIED (readme, strings, capture) |
| Footer | Inventory sentence ("found N apps… X up-to-date and hidden, Y have updates"), Last/Next scan, refresh button with right-click options | VERIFIED (readme, capture) |
| App menu | Context menu / lower-right app menu: Show in Finder, Open Homepage, Re-scan, Report Feedback, Ignore, Reinstall, Move to Trash (⌥), etc. | VERIFIED (readme, strings) |
| Keyboard navigation | Tab/arrows, ⌘1/⌘2, ⌘⌥1–4 filters, ⌘I info, Space app menu, Return double-click, ⌘Return update; shortcuts for app actions | VERIFIED (readme) |
| Drag & drop | Drop app onto list to scan/add immediately | VERIFIED (readme) |
| Menu bar | Status icon; shift-click opens main window; right-click/⌥-click opens classic 1.x menu; popover with updates, ignore/snooze, scan, settings, quit | VERIFIED (readme, strings) |
| Notifications | Scan finished, updates available, manual scan started, actionable update notifications | VERIFIED (strings, log) |

### 4.2 Update intelligence and policy

| Feature | Behavior | Confidence |
|---|---|---|
| Source tiers | MAS (iTunes lookup), Sparkle feeds, MacUpdater DB (server), curated Homebrew cask mirrors, webview scrape tier, vendor feeds (App Center, DevMate, GitHub, Firefox AUS, etc.) | VERIFIED via prior repo research (E-037) + log domains (E-025); current backend degraded |
| Latest version definition | Newest officially released stable version that runs on current macOS; handles renames/successors; manually verified lower-version restarts | VERIFIED (FAQ) |
| Beta filtering | Betas/RCs hidden except documented exceptions; never offers downgrade | VERIFIED (FAQ) |
| Paid/major upgrades | Flags "Upgrade" when major version changed and app not known free; confirmation dialog; excluded from QuickUpdate | VERIFIED (FAQ, strings) |
| MAS apps | Tracked as courtesy; can open App Store; detects major paid upgrades uploaded as separate apps; "Hide Mac App Store" default filter | VERIFIED (FAQ) |
| Non-app software | Screen savers, pref panes, QuickLook plugins, drivers, input methods, services, mail bundles, keyboard layouts, dictionaries, KEXTs, scripts, JVMs; Pro: audio/media plugins (VST/AU/AAX/etc.) | VERIFIED (FAQ) |
| Alternative branches | Track older major version for supported apps | VERIFIED (FAQ, history) |
| Ignore / snooze | Ignore app or update permanently or temporarily (1 day–6 months); ignored apps viewer; periodic reminder to review | VERIFIED (readme, strings) |
| Custom homepage/updater | Finder comment starting `https://` or `file:///` overrides homepage/updater app | VERIFIED (FAQ) |
| Apple Silicon Migration Assistant | Lists Rosetta apps that could be native via update or reinstall; reinstall action | VERIFIED (FAQ, strings) |
| Reinstall app | ⌥ File menu → Reinstall Selected App | VERIFIED (FAQ) |
| Release dates | Approximate from binary mtime, code-sign date, MAS date, Sparkle feed, etc. | VERIFIED (FAQ) |
| Custom app icons | Cached; Clear Cache… in app menu | VERIFIED (FAQ) |

### 4.3 Update execution, backups, scheduling

| Feature | Behavior | Confidence |
|---|---|---|
| Update pipeline | Download from vendor URL → verify SHA-256 / Sparkle DSA → extract (zip/dmg/tbz/tgz/pkg) → backup → quit running app → atomic swap (JMSUPlainInstaller-style) → relaunch → rescan | VERIFIED via prior repo research (E-037); documented behavior in FAQ |
| Privileged helper | Root LaunchDaemon for password-less installs; PKG installs via Apple installer; requires Full Disk Access; removable in Login Items & Extensions | VERIFIED (bundle, FAQ) |
| Backups | Optional old-app backup (DMG default, ZIP hidden option), download backups, configurable count/location; Time Machine warning | VERIFIED (FAQ, readme) |
| QuickUpdate / Update All | Two-click select & confirm; cancel until download finishes/install starts; major/paid excluded by default; configurable inclusion | VERIFIED (FAQ) |
| Auto-update (Pro) | Zero-click auto-update after scheduled scans; hidden option after manual scans; running apps require hidden option + Auto Quit | VERIFIED (FAQ, readme) |
| Scheduling | Every N days / particular day / weekdays / weekends / exact time; skipped/missed scan handling, retries, catch-up; overdue threshold | VERIFIED (readme, strings) |
| Scan limits | Manual full scans limited (4/24h standard; lower free; higher Pro) | VERIFIED (FAQ) |
| CLI | `macupdater_client list|scan|update` with options (`--force-quit-running-apps`, `--force-major-version-update`, `--force-replace-mas-with-nonmas-update`, etc.); `macupdater_install` for new installs | VERIFIED (E-026, FAQ) |
| Automation | NSDistributedNotifications after updates; Alfred workflow; URL scheme license activation | VERIFIED (readme, Info.plist) |
| Hidden options | Orange newer-than-latest, absolute scan dates, helper without FDA, quit apps for auto-update, auto-update after manual scan, ZIP backups | VERIFIED (readme) |
| Localization | Website lists 9 languages; installed 3.5.0 bundle has only en/Base resources | VERIFIED (E-027) |

## 5. Strengths and weaknesses (evidence-based)

**Strengths**
- Deepest execution engine: privileged helper, PKG installs, backups, atomic swap, relaunch, auto-update, scheduling depth, CLI/automation (E-004, E-007, E-026).
- Broad non-app software coverage and 7-axis filtering, tags/comments, alternative branches, Apple Silicon migration, reinstall (E-007).
- Mature keyboard navigation and menu-bar/popover UX; rich release-notes/info surfaces (E-007, E-010).
- Long operational history and documented edge-case policy (paid upgrades, betas, MAS, renames, offline/scan limits) (E-007).

**Weaknesses / limits observed**
- **Discontinued** 2026-01-01; backend server ends 2026-12-31; no maintenance; declining coverage and false positives (E-035).
- At inspection: 0 updates flagged across 70 apps; log shows scan assertion errors and XPC connection error (E-006, E-023).
- Requires server backend for full value; privacy policy claims no personal data but app uploads app version info to DB (FAQ) (E-007).
- Localization mismatch: website claims 9 languages; bundle ships en/Base only (E-027).
- Helper not installed on this Mac; privileged path unavailable without user setup (E-031).
- No public source; proprietary; encrypted config; scraping tier maintenance-heavy (E-004, E-037).

## Live UI observation — 2026-12-22 (Accessibility granted; E-052)

After the owner granted Accessibility permission, MacUpdater 3.5.0 was inspected live via its accessibility tree (window 840x662, title "MacUpdater"):

- **Summary text:** "Info: found 70 apps in total, 0 are ignored and 0 are hidden away / displaying 70 apps, 70 are up-to-date and 0 have updates available".
- **Controls:** popup "Show all apps"; checkboxes All Apps (on) / Outdated Apps (off); search field; columns Application / Installed Version / Newest Version / ℹ️ / Update; toolbar Apps / Discover / Settings / Documentation; refresh button; "Last scan: 1 day ago", "Next scan: in 9 minutes".
- **Visible rows (installed → newest):** 1Password 8.12.52-18.NIGHTLY → 8.12.50; AdGuard 2.21 Nightly 8 → 2.20.5; Alcove 1.7.11 → 1.7.11; Antigravity 2.42.0 → 2.42.0; BlueMail 1.143.73 → 1.143.73; Brave Browser 159.1.101.67 → 159.1.101.67; ByteRover 4.2.0 → 4.2.0; CactusVPN 7.4 → 7.4; Capy 0.13.1 → 0.13.1; ChatGPT 26.1215.41732 → 26.1215.41732; ChatGPT Go 1.0.0 → 1.0.0; ChatGPT Ollama 1.0.0 → 1.0.0; Claude 19.39161.4 → 19.39161.4; Claude Code URL Handler 1.0 → 1.0; CleanMyMac_5_CLI 1.0.0 → 1.0.0; Codenotch 1.29.0 → 1.29.0; DeepSeek Harness 0.3.0-rc.4 → 0.3.0-rc.4; Developer 11.1.2 → 11.1.2; Devin 3.17.27 → 3.17.22; (tree truncated at 544).
- **Interpretation:** MacUpdater's live UI matches its stored snapshot: 70 apps, 0 updates, 0 ignored/hidden, last scan 1 day ago, next scan in 9 minutes. It shows "newest" versions even when older than installed (1Password, AdGuard, Devin) without flagging updates. Capy shows installed 0.13.1 in MacUpdater vs 0.13.2 in our scan — likely a stale MacUpdater snapshot or different bundle; noted as an observation, not a verdict.
- **Caveat:** tree truncated at 544 due to 1500 ms AX time limit; no actions were taken.

## Addendum — 2026-12-24 (Audit B verification; E-052, E-060)

- **Quit escalation ladder (3 rungs):** binary strings `_terminateOrForceTerminate:`, `forceTerminate`, `quitRunningApp:pathsThatReceivedQuitEvent:`, `AppQuitHelper`, `QuitRunningApp: modal started/ended`, `_trashAppViaAppleScript:`; bundled docs mention `--force-quit-running-apps` and the AppleScript quit → terminate → force-kill flow (MACUPDATER-BREAKDOWN §1.5). This is the benchmark our graceful-only `AppQuit.swift:50-68` lacks.
- **Auto-update options:** bundled readme documents hidden defaults `HiddenOptionQuitAppsForAutoUpdate` (quit running apps for zero-click AutoUpdates; set "Quit Running Apps - Multi Update" to "Auto Quit") and `HiddenOptionAutoUpdateAfterManualScan` (auto-update after manual scans). Zero-click AutoUpdates exist behind preferences.
- **DB server deadline:** readme: "MacUpdater 3 has been discontinued on 2026-01-01… Version 3.5 is now unsupported but free-to-use including all previous Pro features. The database server will be kept running until 2026-12-31." FAQ: "For apps that cannot be updated, MU3.5 will still let you know if there are updates, but only during 2026 as the database server will be turned off after another year. Also there will be more false-positives without our maintenance to remove beta versions."
- **Live UI (2026-12-22):** 70 apps, 0 ignored, 0 hidden, 70 up-to-date, 0 updates; All Apps/Outdated Apps; columns Application/Installed Version/Newest Version/ℹ️/Update; toolbar Apps/Discover/Settings/Documentation; Last scan 1 day ago, Next scan in 9 minutes; rows include 1Password 8.12.52-18.NIGHTLY→8.12.50, AdGuard 2.21 Nightly 8→2.20.5, Brave 159.1.101.67→159.1.101.67, ByteRover 4.2.0→4.2.0, Capy 0.13.1→0.13.1, Devin 3.17.27→3.17.22.
- **Paid upgrades / backups / helper:** bundled docs describe paid-upgrade labeling ("Upgrade" button + confirmation), backups, privileged helper/FDA; helper not installed on this Mac (E-031).
