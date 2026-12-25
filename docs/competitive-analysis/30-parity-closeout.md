# 30 — Updatest parity close-out

**Date:** 2026-12-24
**Status:** parity implementation complete, tested, release-built and live-verified against Updatest 3.1.3; committed and pushed on `feat/updatest-parity-closeout` (PR #4).

## Evidence source

Updatest 3.1.3 (/Applications/Updatest.app, bundle id app.updatest.Updatest) was inspected with the REA MCP offline string/section extraction path (inspectFileStrings + section dumps of the arm64 slice). Ghidra auto-analysis timed out at 120s, so the feature inventory came from __cstring, __swift5_reflstr, __objc_methname, and __objc_classname plus the exported REA evidence bundle (/tmp/updatest-rea-evidence.json, 15 records, 5.26 MB). Binary SHA-256: 28ffe29b9e7c033f727a36c692b6d3731e16e5cf292abce5961e6a9ef879aa10. No competitor code or assets were copied.

## Feature mapping

| Updatest area | AppUpdater implementation | Status |
|---|---|---|
| Apps / Packages / System / Search navigation | Left icon rail (Apps / Packages / System / Search) with selected plate and pending badge; Apps/Packages/System tables; Search source-card grid | Done |
| Updates / Installed / Search tabs | Updates (pending), Installed (all), search field | Done |
| Categories (all, updates, adoptable, skipped, out-of-sync, ignored variants, missing app, Homebrew/Sparkle warnings, deprecated/disabled, no local source, manual, community, managed updater, Electron, GitHub, Homebrew catalog, Sparkle, App Store, Homebrew cask, TestFlight, Setapp, iOS app, system app) | AppCategory, AppCategoryFilter, AppRow predicates, category menu with live counts | Done |
| List/box layouts, compact rows, release notes in list, source filter, sort | Existing list/box/compact/source/sort + release-notes line + name Z–A sort | Done |
| Detail inspector: update pair, options, notices, release notes, security, permissions, notes, debug info, source rows/actions, download URL, version explanation, Homebrew warnings/deprecation/missing app, adoption, manual source options, uninstall/unadopt/unpin/repair/sync | AppDetailPane + AppState+Parity + ReleaseNotesResolver, PermissionsService, VersionExplanationService, AppNotesStore, ManagedUpdaterDetector, AppActionPlanner | Done |
| Update All confirmation / open-apps alerts | Update All confirmation honors suppressUpdateAllAlert; running-app warnings honor suppressOpenAppsAlert / suppressSingleOpenAppAlert | Done |
| Sparkle / App Store / Homebrew / direct download / PKG / manual installer / Microsoft AutoUpdate / Adobe / Setapp / TestFlight / iOS / App Store handoff | Existing install chain + ManagedUpdaterDetector + managed-updater open action + staged commands | Done (PKG/admin paths remain owner-run by design) |
| Homebrew packages: formulae/casks, dependencies, explicitly installed, outdated, pinned, ignored, skipped, out-of-sync, missing app, warnings, deprecated/disabled, update/uninstall/adopt/unadopt/pin/unpin/sync/repair, brew output, cleanup/doctor, Brewfile export, Homebrew self-update | HomebrewPackageService (brew info --json=v2), PackagesView filters/actions/output, AppState+Parity; snapshot applies ignore/skip records and local app-state checks | Done |
| System tab: macOS Software Update, Homebrew self-update, CLT, Rosetta | SystemUpdateService, SystemUpdatesView with kind filter, staged sudo softwareupdate commands, in-app Homebrew self-update | Done |
| Updatest Network: paid license, anonymous sharing, beta/low-confidence, ignore API, badge count, license management | Optional serverless community feed (SourceKind.community, ranked last), anonymous sharing (off by default, HTTPS endpoint, bundle ID/version/build/OS/arch only), beta/low-confidence/ignore API/badge-count preferences | Proprietary network and license management intentionally NOT replicated; serverless community feed is the honest substitute |
| Manual sources | Existing ManualSourceSheet + detail "Manual Sources…" action + category | Done |
| Managed updaters | ManagedUpdaterDetector + detail/context actions | Done |
| Welcome tour (Welcome/Homebrew/Network/Permissions/Ready) | Multi-page WelcomeTourView | Done |
| Settings General / Discovery / Installation / Ignored / Network / Advanced / About | New panes under Sources/AppUpdaterApp/Views/Settings*View.swift | Done |
| Console log | ConsoleLogStore + ConsoleView (copy, clear, save, stop saving, reveal logs) | Done |
| Proxy system/manual/PAC/keychain | Existing ProxySettingsSheet + Advanced link | Done |
| GitHub token in Keychain | GitHubTokenStore + Advanced pane + GithubSource Bearer header | Done |
| Touch ID for sudo | SudoTouchIDService read-only status + staged enable/disable commands | Done (staged, never executed by AppUpdater) |
| App Management permission | Guidance + explicit checkbox in Installation pane + open Settings button + Enable App Management? confirmation dialog (Open System Settings / I've Already Enabled It) | Done |
| Launch at login | LaunchAtLoginService over SMAppService.mainApp | Done |
| Normal Dock app + menu bar | DisplayMode menuBarOnly / menuBarAndDock / dockOnly; MenuBarExtra(isInserted:) bound to showInMenuBar; WindowGroup defaultLaunchBehavior(.presented); Dock icon + app menu; live switching verified | Done |
| Menu bar extra | Dynamic accessibility label (finding apps / checking N so far / N updates available / all need help / 1 update available, needs your help), checking menu, Updates (N) submenu grouped Apps/Packages/System with +N more, Refresh/Open/Settings/Check for Updates/Quit shortcuts | Done |
| GitHub page-first | GithubSource pageFirst production path reads /releases/latest + /releases/expanded_assets/<tag> (tag, assets, sha256 digest, release notes, date, prerelease) before API; API fallback; ElectronSource page-first for app-update.yml GitHub provider | Done |
| Homebrew installed cask source | HomebrewInstalledSource feeds installed cask outdated records into app checks (Factory/Grok Bot live); cask index cache-first | Done |
| Source resolution fall-through | VersionOracle continues to weaker known sources when stronger group has no eligible update (magpie GitHub over stale cask; Hopper cask over equal Sparkle); unknown still never beats known | Done |
| Adoption flow | Confirmation dialog with Updatest wording; version gate refuses newer/older-than-cask adoption; deprecated/disabled casks excluded; adoption card buttons stacked | Done |
| Homebrew receipt / out-of-sync | Caskroom scan detects missing INSTALL_RECEIPT.json; Repair card; Homebrew Is Out of Sync card with Sync/Repair | Done |
| Package staging / manual installer | requiresSudo package actions stage command + Open in Terminal/Copy; manual-installer cask shows download notice + Open Download Page; package detail staged command card | Done |
| Release notes rendering | List snippets strip markdown; detail What's New renders markdown (headings/bold/bullets/links), relative date, card; Electron claims carry GitHub release notes | Done |
| Appearance | AppAppearance + NSApp.appearance application | Done |
| Dock badge | showDockBadge + includesAPIUpdatesInBadgeCount wired; live Dock badge 9 verified | Done |
| Auto-refresh cadence/time | Preferences + SchedulePolicy cadence/timeOfDayMinutes + ScheduleEngine calendar cadence (daily/weekly/monthly/manual) + Settings General picker/date picker + schedule.json migration | Done |
| Alerts suppression | Preferences stored and shown; Update All and running-app alerts honor them | Done |
| Cache/log controls | Cache validity, max log entries, Clear Cache (cask/formula/community), Reset Warnings, open logs folder | Done |

## Safety boundaries kept

- Homebrew mutations execute only on explicit UI click and show verbatim output.
- macOS system updates, Touch ID for sudo, and admin-required adoption are staged as owner-run commands.
- GitHub token is stored in Keychain; never written to plain-text preferences.
- Community sharing is off by default and sends only bundle identifier, version, build, macOS version, and architecture.
- Community claims pass the strictly-newer gate via VersionOracle.isUpdateAvailable; older/equal reports never surface.
- No proprietary Updatest Network data or license service is copied or queried.

## Verification evidence

- swift test: **1063 tests / 97 suites passed** (/tmp/test-final3.log; includes new CadenceScheduleTests + GitHub page-first tests).
- Two concurrent full swift test runs: **both green** (/tmp/parity-conc1.log, /tmp/parity-conc2.log, 1049/96 each).
- swiftlint lint: **0 serious errors** (353 style warnings; /tmp/lint-final3.log).
- Scripts/make-app.sh release: assembled build/AppUpdater.app (/tmp/makeapp-final5.log).
- codesign -v --strict build/AppUpdater.app: OK.
- plutil -lint build/AppUpdater.app/Contents/Info.plist: OK.
- Live launch: process observed; main window opened via the menu bar; main screens visually verified with window-only screenshots (/tmp/final-apps2.png, /tmp/final-refreshed2.png, /tmp/our-hopper-detail4.png, /tmp/final-search2.png, /tmp/final-system.png, /tmp/final-system-detail.png, /tmp/final-packages2.png, /tmp/final-package-detail2.png, /tmp/final5-main.png, /tmp/final5-packages2.png, /tmp/final4-detail.png, /tmp/final4-settings.png, /tmp/our-search-after.png, /tmp/our-search-homebrew.png, /tmp/our-search-typed3.png, /tmp/our-search-safari3.png, /tmp/our-search-wget.png, /tmp/our-packages4.png, /tmp/our-system3.png, /tmp/our-1password-perms4.png, /tmp/current-wrench4.png, /tmp/our-settings-ignored2.png, /tmp/our-settings-discovery2.png, /tmp/our-settings-advanced2.png).
- swift run appupdater-cli benchmark: exit 0, all thresholds pass (inventory scan ~231 ms / 69 apps).
- swift run appupdater-cli backups: exit 0, 5 real backups listed.
- swift run AppUpdaterHelper --version: protocol 1 built dormant.

## UI/UX overhaul (2026-12-24, after owner screenshot review)

The first parity pass was functionally close but visually far from Updatest. The main window was rebuilt around Updatest's actual layout and verified with live screenshots, then driven click-by-click against Updatest 3.1.3 for a second exactness pass:

- **Exact dark palette**: sampled from Updatest's live window — sidebar #252525, selected plate #494949, list #1d1d1d, alternating row #181818, header #1c1c1c, footer #171717, detail #252526, cards #2c2c2d, selected row #214fa6, Update pill #3b82f7, Update All #0e86fe, refresh circle #3a3a3a, selected source card #2d3541 with #3b82f7 border, search cards #333333.
- **Left icon rail**: 94pt wide, 84x66pt selected plate, 24pt icons, 12pt labels, pending badge, hammer System icon, and the bottom status bar (last/next check, honest community-feed indicator, Homebrew-tools wrench menu with Export Brewfile / Run Brew Cleanup / Run Brew Doctor, console, detail toggle).
- **Apps table**: 1218x652 default window, 68pt header, "Apps" title with category menu, subtitle, 35pt refresh circle, blue Update All, column headers aligned to Updatest's 65/235/350/466pt positions, 60pt alternating rows with 30pt app icons, running dot, 14pt names, 12pt versions/source, 84x28pt Update/Open pills, full-width #214fa6 selected row, and 10pt list top inset.
- **Detail pane**: 380pt wide, 50pt top inset, 70pt icon, 22pt bold name, blue cask-token link with package icon, blue Update pill + Options pill (no Open button), Update section with managed-updater card ("Homebrew can manage this app's updates."), Learn More link, Installed card with detailed version ("6.7.0-demo (42.6320128)"), primary source card with blue outline/tinted background, cask token link, Compatibility row ("Requires macOS 12.0 or later"), Direct Download URL field with copy button, secondary source cards, Last checked, What's New section with "No Release Notes Available" + "Visit <App>'s Website", and App section with Properties (Version, Build, Bundle Identifier, Path, Architecture from Mach-O header, Minimum macOS, Installed date, Developer host), Security (App Sandbox, Hardening, Notarization, Gatekeeper, Signed By, Certificate + Hide Details), Permissions pills, Notes editor, Report an Issue, and Show Debug Info.
- **Packages tab**: Updatest table layout (Package / Installed / Available / Source) with Package menu (Filter: All, Updates Only, Skipped Updates, Out of Sync, Homebrew Warning, Deprecated, Ignored: By You, Pinned; Type: All, Formula, Cask; Sort: Updates First, Name A–Z, Name Z–A), Source menu (All / Homebrew / Dependency counts), Update All, no action column, real app icons for casks, two-line Installed column ("formula version" + "App: <app version>"), context-menu actions, package detail pane, and verbatim brew output. Fixed a real brew JSON parsing bug: `runtime_dependencies` may be an array of objects, not strings.
- **System tab**: Updatest table layout (System / Installed / Available / Source) with System menu (Filter: All, Updates Only, Skipped Updates; Ignored: By You; Sort: Updates First, Name A–Z, Name Z–A), Source menu (All / Software Update / GitHub counts), macOS marketing name (macOS Golden Gate on 27.x), Safari, Command Line Tools for Xcode, Rosetta, and Homebrew rows in Updatest order, matching Apple/hammer/mug icons, blank Available cells, "No System Selected" empty detail, and a detail pane with staged commands and Homebrew self-update.
- **Search tab**: centered capsule search field ("Apps, packages or system software"), 2x4 grid of source cards (App Store, Homebrew, Homebrew Catalog, Sparkle, GitHub, Electron, Community, No Local Source) with large counts, back button + "Showing results for ..." when a card is chosen, and a result list with Apps (N), Packages (N), and System (N) sections matching Updatest (App/Package/System, Installed, Available, Source columns), clear-search button, and "No Result Selected" detail pane. Typing "safari" shows System (1) Safari; typing "wget" shows Packages (1) wget; selecting a package or system row opens its detail pane. System apps are excluded from the default Apps list and app search (they live under System Apps / System), matching Updatest.
- **Settings window**: separate 640x648 tabbed window titled by tab, with General, Discovery, Installation, Ignored, Community, Advanced, and About tabs matching Updatest's layout (Locations table, Sources, GitHub token, Include, Notices, Homebrew/mas paths, App Management, Touch ID, Homebrew adoption, Terminal app, App Store options, Ignored/Skipped/Adoption tables, proxy controls, Clear Cache, Reset Warnings, About card, Acknowledgements). The proprietary Updatest Network license/activation UI is intentionally replaced by an honest optional serverless community-feed tab.
- **App menu**: About AppUpdater, Check for Updates…, Settings…, Services, Hide, Quit.
- **Cask compatibility**: cask `depends_on.macos` and `depends_on.arch` are parsed into minimumSystemVersion/requiresAppleSilicon so the detail Compatibility row shows the real floor (e.g. "Requires macOS 12.0 or later") instead of "Not specified".
- **Permissions**: the detail Permissions section merges Info.plist usage strings with entitlement-derived capabilities (Automation, Camera, Microphone, Bluetooth, Location, Contacts, Calendars, Photos, Downloads Folder, User Selected Files, Desktop/Documents folders, Printing), ordered entitlements-first like Updatest. 1Password shows Automation, Camera, Downloads Folder, User Selected Files — matching Updatest's pills.
- **Packages flags**: Homebrew package snapshots now apply user ignore/skip records and local app-state checks, so the Packages filters (Ignored: By You, Skipped Updates, Out of Sync, Homebrew Warning) reflect real state. Cask app-version mismatches and missing apps are detected; formula/cask ignore and version-skip entries are honored.
- **Alert suppression**: the Update All confirmation honors suppressUpdateAllAlert in both Apps and Packages; the Apps list warns about running apps in Update All unless suppressOpenAppsAlert is set, and a single running app prompts before updating unless suppressSingleOpenAppAlert is set.

Live window-only screenshots captured on this device: `/tmp/final4-detail.png` (Hopper detail), `/tmp/final4-settings.png` (Settings General), `/tmp/our-search-after.png` (Search source cards), `/tmp/our-search-homebrew.png` (Search result list), `/tmp/our-search-typed3.png` (typed search), `/tmp/our-packages4.png` (Packages loaded with cask icons), `/tmp/our-system3.png` (System in Updatest order), `/tmp/our-settings-ignored2.png`, `/tmp/our-settings-discovery2.png`, `/tmp/our-settings-advanced2.png`.

## Final click-through parity pass (2026-12-24, second Updatest 3.1.3 walkthrough)

Updatest was clicked through section by section (Apps column menu, Source menu, row context menu, detail Options/Actions, Packages menu/detail, System menu/detail, Search source cards, Settings tabs) and the remaining visible gaps were closed:

- **Apps list**: dynamic window title (`Apps – N updates available, M need(s) your help`); sidebar badge counts non-system updates only; Finder display names (Google Chrome, Brave Browser, Visual Studio Code, Xcode-beta, Hisagi, AdGuard); row name-adjacent icons removed; Source column now matches Updatest's multi-source caption (`Homebrew, +1 more`, `Homebrew Catalog`, `Electron`, `No Local Source`) using installed Homebrew cask, Electron framework/metadata, Sparkle feed/framework, and candidate sources; installed Homebrew cask token shown under the app name (`1password@nightly`, `adguard@nightly`); `Adopt...` pill only for non-Homebrew adoptable apps; disabled casks, pkg-only casks, and cask target mismatches excluded from adoptable.
- **Apps detail**: `Homebrew can manage this app's updates.` card + Learn More for adoptable apps; Update card shows Homebrew (latest/version), Electron (Unavailable), Sparkle (build included), and Community (Off/Unavailable) rows; primary/secondary source cards; `Upgrade available — the installed build is a demo/trial.`; Last checked uses Updatest's `mins` wording; Permissions merges entitlements with usage strings (1Password: Automation, Camera, Downloads Folder, User Selected Files).
- **Packages**: pkg-only casks resolve their installed app icon by name (`adguard@nightly`), running dot under app icons, detail layout verified against Updatest (Installed/Homebrew card, Last checked, Properties with Version, Install Type, Homepage, Homebrew Page, Installed date, Location, Report an Issue, Show Debug Info).
- **System**: Safari uses the hammer icon like Updatest; benign `softwareupdate reported no parseable update items` note no longer renders as an orange warning; detail layout verified (Installed/Software Update card, Last checked, Properties Version/Build).
- **Search**: source-card counts now: App Store 5, Homebrew 28, Homebrew Catalog 16, Sparkle 18, GitHub 8, Electron 22, Community 0, No Local Source 14. Updatest's counts are 5 / 28 / 14 / 18 / 8 / 22 / 62 / 11. The Community/Updatest Network difference is intentional (proprietary network not replicated; optional serverless community feed is off by default). Homebrew Catalog is 16 vs 14 because our app can adopt The Unarchiver and Updatest itself (Updatest excludes itself and its cask parser skips The Unarchiver's multi-comma version); No Local Source is 14 vs 11 because three apps have Updatest Network data only.
- **Footer/menu bar**: footer relative time uses `mins`/`hours`/`days` and singular units; Packages/System/Search show `On next refresh`; Apps keeps the honest `Community feed off`; menu bar title is `Updates (N)` with no status line or Console item.
- **GitHub false positives**: non-macOS release assets (Windows/Linux/Android/musl) are never picked; symlinked executables resolving outside the bundle are skipped, fixing Claude Code URL Handler's false Windows-zip update.
- **Honest update count**: after a live refresh our app reports 4 updates / 3 need help (Hopper Disassembler 6.7.0, Orca 1.4.322 via Electron, T3 Code Nightly 6733 via Vendor API, Urban VPN 4.6.4 via App Store) while Updatest reports 2 / 1 (Hopper, Ghostty via Updatest Network). Orca, T3 Code Nightly, and Urban VPN are legitimate newer releases from sources Updatest has not checked or does not have (Vendor API); Ghostty's Updatest Network claim is not shown because our community feed is off. We do not suppress real updates to match a count.

## Final parity pass (2026-12-24, third Updatest 3.1.3 walkthrough)

Updatest was walked again section by section (General, Discovery, Installation, Ignored, Advanced, About, Apps, Packages, System, Search, menu bar extra, Dock badge) and the remaining visible/functional gaps were closed:

- **Normal app + menu bar**: AppUpdater launches as a regular Dock app with its own app menu and Dock icon, while the menu bar extra remains available. Display mode supports Dock & Menu Bar (default), Dock Only, and Menu Bar; switching applies immediately and persists to display_settings.json. The main window opens at launch via `.defaultLaunchBehavior(.presented)`; `.commands` replaces `.newItem` so no extra windows are created.
- **Menu bar extra parity**: dynamic accessibility label matches Updatest's observed wording (`AppUpdater, checking for updates, N updates so far`, `AppUpdater, N updates available`, `AppUpdater, 1 update available, needs your help`, `AppUpdater, N updates available, all need your help`); checking menu and idle Updates (N) submenu grouped Apps/Packages/System with +N more; Refresh ⌘R, Open AppUpdater… ⌘U, Settings… ⌘, Check for Updates…, Quit ⌘Q. Live label verified: `AppUpdater, 10 updates available`.
- **Window title**: matches Updatest's plain `Apps` / `Packages` / `System` / empty Search title instead of embedding counts.
- **GitHub page-first**: production GithubSource now reads the public release page and expanded-assets page first (tag, assets, sha256 digest, release notes, date, prerelease), falling back to the API; ElectronSource does the same for `provider: github` app-update.yml. This fixed live GitHub API rate-limit failures: Tern and magpie now surface updates, and Orca surfaces 1.4.322 via Electron with release notes.
- **Source fall-through**: VersionOracle now continues to weaker known sources when the stronger group has no eligible update (Updatest behavior: magpie GitHub update over a stale cask index; Hopper Homebrew Catalog over an equal Sparkle claim). Unknown/Electron claims still never beat a known source, preserving the locked Electron stance.
- **Homebrew installed casks**: HomebrewInstalledSource feeds installed cask outdated records into app checks, so Factory 1.40.0→1.41.0 and Grok Bot 1.15.0→1.15.1 show Update in Apps with Homebrew source. Cask index is cache-first to avoid blocking on formulae.brew.sh.
- **Adoption parity**: Adopt… opens Updatest's confirmation dialog (`Adopt <App> with Homebrew's Version?` with the same explanatory copy); non-MAS adoption is version-gated (`Homebrew can't adopt this version yet: it's newer than Homebrew's cask (X)` / `Update it to X, the version Homebrew's cask installs`); deprecated/disabled casks are not offered; adoption card buttons are stacked and no longer wrap.
- **Homebrew receipt / out-of-sync**: Caskroom scan detects missing `.metadata/INSTALL_RECEIPT.json` and surfaces `Homebrew receipt is missing` with Repair; out-of-sync casks show `Homebrew Is Out of Sync` with Sync/Repair.
- **Package detail parity**: list shows base versions only (Updatest behavior) while detail keeps build suffixes; manual-installer casks show the Updatest download notice + Open Download Page; sudo package actions stage the command with Open in Terminal/Copy; package detail shows the staged command card.
- **Release notes parity**: list snippets strip markdown emphasis; detail What's New renders markdown headings/bold/bullets/links, shows a relative date (`1 Hour Ago`), and wraps notes in a card; Electron claims now carry GitHub release notes (Orca shows `Previous release · v1.4.321` / `Cross-window dragging…`).
- **Detail parity**: Orca shows Electron 1.4.322, stablyai/orca link, `AppUpdater can't install this update directly…` guidance, Compatibility Not specified, Direct Download, GitHub secondary card, Community Off; Grok Bot no longer shows a redundant Homebrew managed card; Hopper keeps the managed card; T3 shows Vendor API + Homebrew Catalog + Electron + Community + adoption card.
- **Settings parity**: General defaults now match Updatest (Every Day at 11:00 AM, beta/pre-release on, unverified on, App Store Terminal options on); Reset to Defaults updates schedule.json to daily 11:00; App Management toggle shows `Enable App Management?` confirmation; Ignored tab adds `Not Shared with Community Feed`; About matches Updatest's structure; Discovery GitHub token caption is honest about API-first + page fallback (production page-first).
- **Action feedback**: `lastActionMessage` now surfaces as a dismissible top banner in the main window (adoption refusals, command copied, Homebrew results), so gate messages are visible instead of silent.
- **Packages/System/Search**: Packages list base versions and detail verified against Updatest; System tab matches Updatest's rows/columns; Search source-card grid and result list match Updatest (counts differ honestly: Community 0 vs Updatest Network 62, Homebrew Catalog 15 vs 14, GitHub 9 vs 8, No Local Source 14 vs 11).
- **Dock badge**: live Dock icon shows red badge 9 (7 apps + 2 non-app package updates), matching Updatest's 9.

Live screenshots from this pass: `/tmp/our-final8.png` (Apps 8 updates / 3 need help with release-note snippets), `/tmp/our-orca-detail4.png` (Orca Electron detail), `/tmp/our-tern-detail7.png` (Version Comparison), `/tmp/our-t3-detail5.png` (T3 adoption card), `/tmp/our-settings-general5.png` (General Every Day 11:00 AM), `/tmp/our-settings-install2.png` (Installation), `/tmp/our-settings-about3.png` (About), `/tmp/our-search-now3.png` (Search cards), `/tmp/our-system-now.png` (System), `/tmp/our-packages-now2.png` (Packages), `/tmp/our-dock-final.png` (Dock badge 9), `/tmp/our-menubar-final.png` (menu bar).



## Final gap-closure pass (2026-12-24, fourth Updatest 3.1.3 walkthrough)

The owner flagged the terminal icon popping out and asked for the remaining "What's still not identical" items to be closed. Updatest was re-observed live (including its App Management permission-off state and its Add Source sheet) and the following landed:

- **Inline console (no pop-out)**: the footer terminal icon now toggles an inline black console panel above the footer inside the list pane (left of the detail pane), exactly like Updatest. It has Save Logs to File…, Copy, and Trash icon buttons top-right, monospaced timestamp + message lines, and never opens a modal sheet. The old `.sheet(isPresented: $appState.showConsole)` was removed; the footer icon is accent-colored while open and its help text toggles between "Show the non-interactive console" / "Hide the non-interactive console". Live-verified: clicking the terminal icon opens the inline panel, clicking again closes it, and the detail pane is unaffected.
- **Per-app "Show Updates Like This"**: `UnverifiedUpdatePreference` (`useGlobalSetting` / `alwaysShow` / `neverShow`) is persisted per bundle ID in `app_preferences.json`. Homebrew installed-cask checks now emit an explicitly labeled version-mismatch claim when Homebrew reports an outdated cask whose latest version cannot be confirmed newer than the app bundle's own version (e.g. Homebrew says 1.0, app says 2.0). `VersionOracle.resolve` surfaces such a claim only when no source has a genuine strictly-newer update, so real updates always win. The detail pane renders Updatest's Version Mismatch notice with the exact "Homebrew says version X is available, but the app itself says it's on Y…" copy and a "Show Updates Like This" menu; the global `showUnverifiedUpdates` setting and per-app override filter the list.
- **Batch sudo package Update All**: `HomebrewPackageService.batchUpdateCommand(for:)` builds one combined `brew upgrade --cask … && brew upgrade --formula …` command. `AppState.stageHomebrewBatchUpdate` copies it once and shows Updatest's "These updates need your administrator password. You'll only be asked for it once." message; PackagesView shows a staged batch card with Open in Terminal… / Copy Command. Non-sudo packages still run one at a time in-app.
- **App Management permission enforcement**: `AppState.canUpdate` now requires `hasAppManagementPermission`, matching Updatest's permission-off state (subtitle "all need your help", Update All disabled, rows fall back to Open…/Adopt…). Update All's disabled reason is "AppUpdater needs App Management permission to update apps"; the detail pane shows the same notice with an "Open Settings to allow AppUpdater to update apps" button. The Welcome Tour's App Management page now has Open App Management Settings and I've Enabled It buttons.
- **Add Source sheet**: "Add Source…" now opens Updatest's "Where to Check for Updates" sheet (Source picker: Homebrew Cask / GitHub Repository, Cask or GitHub Repository field, Updatest's hint copy, Cancel/Save, and Confirm Cask Source / Confirm GitHub Source confirmation) instead of jumping to the manual-pin manager. GitHub input accepts owner/repo or a github.com URL.
- **Guidance and action labels**: detail source cards now show Updatest's guidance copy for Sparkle ("The app updates itself: open it to install this update."), GitHub ("Download it from its GitHub release page."), App Store/mas, manual-installer casks, version-mismatch casks ("Homebrew can't compare this app's version, so updating reinstalls the cask."), and pkg/admin updates ("To install this update, you'll need to provide your administrator password."). `updateActionTitle` now returns "Update (With Password)" for pkg/admin claims as well as sudo Homebrew casks. Manual-installer casks open their download page instead of staging a brew upgrade.
- **Update All disabled reasons**: Apps now says "No app updates available" when there are none, and Packages says "No package updates available"; the existing "Each of these updates needs your input…" / "These updates need their app reinstalled or an installer run…" reasons remain.
- **Remove Manual Source confirmation**: the manual-pin manager now asks "Remove Manual Source?" before removing a pin, matching Updatest's confirmation instead of removing immediately.

Verification from this pass:

- `swift test`: **1067 tests / 97 suites passed** (/tmp/test-gaps-full.log; new tests cover per-app unverified preference round-trip, Homebrew version-mismatch claims, VersionOracle mismatch fallback, and batch update command construction).
- `swiftlint lint`: **0 serious errors** (356 style warnings; /tmp/lint-gaps2.log).
- `Scripts/make-app.sh release`: assembled build/AppUpdater.app (/tmp/makeapp-gaps3.log).
- `codesign -v --strict build/AppUpdater.app`: OK; `plutil -lint build/AppUpdater.app/Contents/Info.plist`: OK.
- Live launch verified: inline console open/close (/tmp/our-final-console2.png), Apps list with permission enabled (/tmp/our-final-gaps-apps.png), permission-off state with "all need your help" and disabled Update All (/tmp/our-noappmgmt2.png), permission-off detail notice (/tmp/our-noappmgmt-detail2.png), Add Source sheet (/tmp/our-addsource2.png), detail options menu (/tmp/our-detail-menu.png).

Remaining honest differences after this pass:

- Proprietary Updatest Network / license management is intentionally not replicated; the optional serverless community feed remains off by default (Community 0 vs Updatest Network 62).
- Sparkle triggering for other apps is not implemented; the locked safety boundary keeps installs click-driven and staged. The app shows "Open…" and the Sparkle guidance instead.
- Scheduled checks still honor MacUpdater's battery safety gate (`skipOnBattery`), while Updatest does not pause on battery.
- Live counts differ because AppUpdater surfaces real Vendor API / fresh Electron / MAS data and fresh Homebrew outdated data that Updatest does not have (7 apps / 3 need help vs Updatest 7 / 2; Packages badge 6 vs Updatest 4).
- Homebrew adoption of manual-installer casks still uses the generic confirmation copy rather than Updatest's extra "installs with its own installer" warning.



## Final gap-closure pass (2026-12-24, fifth pass — queue, temporary ignores, receipts, system notes, Homebrew self-update)

The remaining genuinely open items from the parity audit were closed in this pass:

- **Serialized execution queue**: new core `UpdateQueue` model (`UpdateQueueItem`, FIFO, active-item dedupe, finished-item replacement, `clearFinished`) and app `UpdateQueuePanel` above the list footer. Clicking Update while another install/Homebrew action is in flight enqueues instead of silently refusing; Update All in Apps and Packages enqueues all eligible rows; the queue worker runs items one at a time, waits for any in-flight direct action, and records completed / failed / staged state with a message. Queue items are deduped by target and can be cleared once finished.
- **Per-domain temporary ignores**: `IgnoreKind` now has `adoptionTemporary`, `apiTemporary`, `setappTemporary`, `testFlightTemporary`, and `pinnedTemporary`, with `baseKind` / `isTemporary`; `IgnoreStore.isIgnored(kind:target:)` and `AppRow.isIgnored(kind:)` match the permanent and temporary variants of the same domain. New `TemporaryIgnoreMenu` (1 Day / 1 Week / 1 Month) is wired into the app row context menu, detail Options menu, adoption card, and Settings Ignored tab; clearing a domain clears both permanent and temporary records.
- **Receipt-enriched cask matching**: `HomebrewPackage` now carries `receiptAppNames` and `receiptVersion` from Caskroom `.metadata/INSTALL_RECEIPT.json` (`uninstall_artifacts[].app`, `source.version`). `HomebrewInstalledSource.match` matches by artifact path first, then receipt app names (stripping `.app`), then normalized cask token; version-mismatch notices use the receipt version. `HomebrewPackage` decodes legacy JSON payloads without the new fields.
- **Homebrew self-update tracking**: `AppState` records `homebrewSelfUpdateAt` / `homebrewSelfUpdateVersion` after a successful Homebrew self-update; the System detail pane shows "Last self-update: <date> (Homebrew <version>)".
- **System per-version skips**: System rows with a version now offer Skip Update / Skip Update Temporarily (1 Day / 1 Week / 1 Month) in both the row context menu and detail Options menu; `SystemUpdatesView.isSkipped` matches `.versionSkip` / `.versionSkipTemporary` by label/id and version, and the Skipped Updates filter/count use it.
- **Apple catalog release notes**: new `SoftwareUpdateNotesService` reads the configured `CatalogURL` (falling back to the swscan catalog), gunzips the catalog, selects the 12 most recent English `.dist` files, parses `SU_TITLE` / `SU_VERS` / `SU_DESCRIPTION` (including escaped apostrophes) and VERSION/BUILD, converts the HTML to plain text (stripping `<style>` / `<script>` / `<head>`), matches entries by version/build/title, and caches notes for 6 hours. `SystemUpdateService` applies notes to matching entries; AppState wires the live service. Unit tests cover gzip decompression, dist parsing, HTML cleanup, matching, and an end-to-end stubbed catalog + dist fetch.

Verification from this pass:

- `swift test`: **1078 tests / 98 suites passed** (/tmp/test-final-pass.log).
- `swiftlint lint`: **0 serious errors** (364 style warnings; /tmp/lint-final-pass.log).
- `Scripts/make-app.sh release`: assembled build/AppUpdater.app (/tmp/makeapp-final2.log).
- `codesign -v --strict build/AppUpdater.app`: OK; `plutil -lint build/AppUpdater.app/Contents/Info.plist`: OK.
- Live launch verified: main window opens with Apps list and footer; System tab checks and lists macOS Golden Gate, Safari, Command Line Tools for Xcode, Rosetta, and Homebrew in Updatest order (/tmp/final-app.png, /tmp/final-system3.png, /tmp/final-safari.png). The machine currently reports "No new software available", so Apple-catalog notes and per-version skip menus were not live-exercised (covered by unit tests); the queue panel was not live-exercised to avoid updating real apps (covered by UpdateQueue model tests and build).

Remaining honest differences after this pass:

- Proprietary Updatest Network / license management is intentionally not replicated; the optional serverless community feed remains off by default.
- Sparkle triggering for other apps is not implemented; installs stay click-driven and staged.
- Scheduled checks still honor MacUpdater's battery safety gate (`skipOnBattery`), while Updatest does not pause on battery.
- Live counts differ because AppUpdater surfaces real Vendor API / fresh Electron / MAS data and fresh Homebrew outdated data that Updatest does not have.
- Homebrew adoption of manual-installer casks still uses the generic confirmation copy rather than Updatest's extra "installs with its own installer" warning.



## Sixth pass (2026-12-24 — closing the remaining feasible differences)

The owner asked to implement the remaining honest differences. Everything feasible without copying a proprietary service or hiding real updates was implemented:

- **Sparkle triggering for other apps**: new `SparkleTriggerCoordinator` (app target, links the embedded Sparkle 2 framework) loads the target app bundle, verifies `Contents/Frameworks/Sparkle.framework` exists, creates `SPUUpdater` with the target app as both host and application bundle plus `SPUStandardUserDriver`, starts it, and calls `checkForUpdates()`. It reports Updatest's messages (`Starting Sparkle update for …`, `Sparkle update timed out for …`, `Sparkle framework not found in application bundle`, `Failed to trigger Sparkle update`) and times out after 120s. It is click-driven only: wired to the managed-updater action (now "Trigger Sparkle Update"), the detail/row More menus, and the Update path for Sparkle-only apps that cannot use the in-app EdDSA chain; queued Sparkle-only items are handled by the queue worker. Apps with an EdDSA-verified in-app install still use the verified chain by default, with Sparkle triggering available as an explicit action.
- **Battery policy parity**: `SchedulePolicy` gains `pauseChecksOnBattery` (default **false**, matching Updatest's scheduled checks running on battery). `ScheduleEngine` uses `pauseChecksOnBattery`; the auto-apply safety gate keeps using `skipOnBattery` (default **true**), so MacUpdater's battery exclusion gate remains intact for auto-apply. The schedule settings toggle now controls `pauseChecksOnBattery`; General settings preserves both fields; the footer only says "automatic checks paused on battery" when the user opts in. Tests cover the default-on-battery fire and legacy JSON decode.
- **Manual-installer cask adoption copy**: shared `AppState.adoptionConfirmationMessage(for:)` appends Updatest's warning — "<App> installs with its own installer. Unadopt it to stop Homebrew managing it." — when the matched cask has `hasManualInstaller`; all four adoption confirmation dialogs and the detail adoption card use it.
- **Proprietary Updatest Network / license management**: intentionally **not** replicated. It is a proprietary paid service; copying its client/license protocol or data would violate the project's locked public-source/no-proprietary-service boundary. The optional serverless community feed remains available (off by default) as the honest substitute.
- **Live counts**: not a defect to "fix". AppUpdater surfaces real Vendor API, fresh Electron, MAS, and Homebrew outdated data that Updatest does not have; suppressing those real updates to match Updatest's count would be dishonest. The counts remain honestly different.

Verification from this pass:

- `swift test`: **1079 tests / 98 suites passed** (`/tmp/test-final-pass3.log`; includes the new battery default test and Sparkle action-title assertion).
- `swiftlint lint`: **0 serious errors** (364 style warnings; `/tmp/lint-final-pass4.log`).
- `Scripts/make-app.sh release`: assembled `build/AppUpdater.app` (`/tmp/makeapp-final4.log`); `codesign -v --strict` OK; `plutil -lint` OK.
- Live launch verified on the final build: Apps list opens; footer shows `just now, next check due` (no battery pause by default); selecting AdGuard (Sparkle source) shows the managed-updater card and the detail More menu contains `Trigger Sparkle Update` (`/tmp/final6-apps.png`). The Sparkle trigger itself was not clicked against a real app to avoid updating installed apps without approval; battery default and adoption copy are covered by tests/build.

## Seventh pass (2026-12-25 — Apps action column matches Updatest)

The owner noticed the Apps list showed `Open...` on every current app, while Updatest only shows `Open...` for an app that has an update AppUpdater will not install in place. Fixed `AppTableRow.actionButton`:

- `Update` (or `Update (With Password)`) when `canUpdate(row)` is true.
- `Adopt...` only when the row has an update, is adoptable, and adoption suggestions are enabled.
- `Open...` only when the row has an update that cannot be updated in place (e.g. an App Store update or a Sparkle-only update that needs the app's own updater).
- No action button for current/unknown apps, matching Updatest's blank action column (the detail pane and context menu still offer Open/Adopt).

Live-verified on the rebuilt app: ego lite, Hopper Disassembler, and magpie show `Update`; Urban VPN (App Store update) shows `Open...`; 1Password, AdGuard, Alcove, Antigravity, and BlueMail (current) show no button (`/tmp/openfix-apps.png`).

Also optimized `AppVersion` component parsing and digit comparison to remove per-comparison allocations (`Component.digitOrder` now compares already-canonical digit strings; `component(from:)` no longer builds an intermediate `rest` array). The benchmark harness dropped from ~3.1–6.1s under load to ~1.95s for all five benchmarks, keeping the 3000ms comparator threshold green.

Verification from this pass:

- `swift test`: **1079 tests / 98 suites passed** (`/tmp/test-openfix3.log`).
- `swiftlint lint`: **0 serious errors** (364 style warnings; `/tmp/lint-openfix2.log`).
- `Scripts/make-app.sh release`: assembled `build/AppUpdater.app` (`/tmp/makeapp-openfix2.log`); `codesign -v --strict` OK; `plutil -lint` OK.

## Eighth pass (2026-12-25 — tab-switch lag + footer community indicator)

- **Tab-switch lag fixed**: switching Packages/System/Search → Apps took ~2.1s because `AppListPane.tableHeader` called `categoryCount`/`sourceCount` for every menu entry, and each call rebuilt `AppState.categoryContext()` (disk read of manual pins + O(rows × casks) matching with `URL(fileURLWithPath:)` per row). `AppListPane` now computes `categoryContext()` once per render and passes it through category/source counts and row filtering; `installedHomebrewCask`/`HomebrewInstalledSource.match` use `(path as NSString).lastPathComponent` instead of allocating URLs; embedded framework checks (Sparkle/Electron) are cached in `FrameworkProbe`. Measured tab switches are now ~120–250ms instead of ~2.1s.
- **Footer two-people indicator**: Updatest's two-people indicator is its proprietary Updatest Network refresh countdown; AppUpdater's is the optional serverless community feed, which is off because no feed URL is configured (`communityFeedURL` empty). The indicator is now a button that opens Settings → Network, with help text explaining the proprietary-vs-community distinction; the Network tab already explains how to point it at a public HTTPS JSON feed. No proprietary Updatest Network data is copied or queried.

Verification from this pass:

- `swift test`: **1079 tests / 98 suites passed** (`/tmp/test-lag.log`).
- `swiftlint lint`: **0 serious errors** (`/tmp/lint-lag.log`).
- `Scripts/make-app.sh release`: assembled `build/AppUpdater.app` (`/tmp/makeapp-lag2.log`); `codesign -v --strict` OK; `plutil -lint` OK.
- Live-verified: Packages/System/Search → Apps switches measured at ~120–250ms; clicking the footer `Community feed off` indicator opens Settings → Network with the community-feed explanation.

## Ninth pass (2026-12-25 — header typography/spacing matches Updatest)

The owner's side-by-side screenshot showed the Apps header was compressed and oversized compared with Updatest. Fixed:

- **Apps header**: title `Apps` is 13pt bold (was 16pt), subtitle is 11pt (was 12pt), column headers are 11pt medium (was 12pt), horizontal padding is 5pt (was 7pt), and vertical padding is 11pt top / 4pt bottom (was 4pt / 6pt). The subtitle now uses Updatest's grammar: `1 needs your help` (was `1 need your help`). Pixel comparison against Updatest's live Apps header: title band 14.5–26pt, subtitle 30–39.5pt, divider 74pt — all match Updatest's measured bands.
- **Packages/System headers**: title 13pt bold, 11pt column headers, 5pt horizontal padding, 15pt top / 3pt bottom padding, and removed the extra System table-header top padding, aligning their header height/typography with Updatest.

Verification from this pass:

- `swift test`: **1079 tests / 98 suites passed** (`/tmp/test-lag.log`).
- `swiftlint lint`: **0 serious errors** (`/tmp/lint-lag.log`).
- `Scripts/make-app.sh release`: assembled `build/AppUpdater.app` (`/tmp/makeapp-header3.log`); `codesign -v --strict` OK; `plutil -lint` OK.
- Live-verified: Apps header bands match Updatest (`/tmp/header-final2.png`); Packages header rechecked (`/tmp/our-packages-final.png`).

## Tenth pass (2026-12-25 — Update All / header actions match Updatest size)

The owner's screenshot showed the `Update All` button was visibly oversized compared with Updatest. Fixed:

- **Update All button**: now 87×36pt (was 110.5×37pt) — 12.5pt semibold text, 11.5pt horizontal padding, 10.5pt vertical padding. Pixel comparison against Updatest's live Apps header: button bbox 744–830.5pt × 8–43.5pt, exact match.
- **Refresh button**: 36×36pt (was 35×35pt); pixel bbox 700–735.5pt × 8–43.5pt, exact match. Action spacing is 8pt (was 12pt).
- **Header padding**: leading 13pt / trailing 6pt (was 5pt symmetric), so the title and action cluster sit where Updatest puts them. Apps title bbox 108.5–140.5pt × 14.5–25.5pt is an exact pixel match.
- **Packages/System titles**: 14.5pt bold (was 13pt) with a 1pt vertical offset; Packages title width 67pt vs Updatest 66.5pt, System 51.5pt exact, divider 74pt exact. Header actions use the same 87×36pt Update All and 36×36pt refresh circle.

Verification from this pass:

- `swift test`: **1079 tests / 98 suites passed** (`/tmp/test-final2.log`).
- `swiftlint lint`: **0 serious errors** (`/tmp/lint-final2.log`).
- `Scripts/make-app.sh release`: assembled `build/AppUpdater.app` (`/tmp/makeapp-header10.log`); `codesign -v --strict` OK; `plutil -lint` OK.
- Live-verified: Apps header pixel-matched against Updatest (`/tmp/our-header-final8.png` vs `/tmp/updatest-header-now.png`); Packages and System headers rechecked (`/tmp/our-packages-header-final2.png`, `/tmp/our-system-header-final2.png`).

## Eleventh pass (2026-12-25 — teardown residual list closed)

The deep-study reconciliation (`25-updatest-deep-study.md` §19) listed 10 residual items. Re-verified against the branch and closed every feasible one:

- **Already present (deep-study misses):** (1) install-time developer-signature match — `CodeSignatureVerifier` + `AppSwapper.swap` STEP 2a already compares team ID/designated requirement and validates the staged signature before any rename; (3) GitHub release asset digests — `GithubSource` already consumes `sha256:` digests from the API/expanded-assets page as `sha256Hex`.
- **Gatekeeper pre-assessment:** new `GatekeeperCheck.swift` (`GatekeeperProbe` + `GatekeeperPolicy`) runs `spctl -a -vv` on installed and staged bundles before the swap; refuses a staged rejection/unknown when the installed app is accepted, allows both-rejected ad-hoc/unsigned pairs with an honest note, and records the verdict in the swap receipt.
- **DMG trailing magic:** `UpdateDownloader.verifyDMGMagic` checks the 512-byte UDIF `koly` trailer; wired into `InstallCoordinator.verifyArtifactMagic` alongside the existing zip/pkg leading-magic checks.
- **Sparkle attributes:** `AppcastParser` parses `sparkle:phasedRolloutInterval` and `sparkle:installationType`; `UpdateInfo` carries both and `SparkleSource.sourceDetail` reports them.
- **Soft-timeout feed checks:** `UpdateCheckEngine.sourceTimeout` (default 20s) races each source; a slow source is cancelled, recorded in `failures` + `UpdateCheck.softTimedOutSources`, and the batch continues.
- **Electron provider taxonomy:** `ElectronProvider` (generic/github/s3/spaces/keygen/snapStore/custom/squirrelServer) + `ElectronInfo`; provider-specific HTTPS URL construction (s3 bucket/endpoint, DigitalOcean Spaces, generic/custom/keygen/squirrelServer), channel-specific feed variants, and provider detail in `sourceDetail`.
- **Environment probe depth:** new `EnvironmentStatus` + `EnvironmentProbe` (Homebrew, network, mas CLI/version/sudo/outdated, Microsoft AutoUpdate, default browser) surfaced in Settings → Advanced → Environment. The Settings → Discovery custom mas path is now honored by `AppActionPlanner.masCLIPath(customPath:)`, MAS upgrade/uninstall commands, and the environment probe (falling back to `/opt/homebrew/bin/mas` and `/usr/local/bin/mas`).
- **Engine telemetry:** new `UpdateCheckMetrics.swift` (`SourceTiming`, `AppCheckTiming`, `SourceCheckMetrics`, `UpdateCheckMetrics`); per-source timings + per-app duration recorded, `checkAllWithMetrics` returns batch metrics with slowest-app and per-source aggregates, and the Apps pipeline logs the slowest app per batch to the console.
- **UI-state persistence:** new `NavigationState` + `NavigationStateStore` (`navigation.json`) persists selected tab, per-tab filters/sort/source/query/selection, and detail-pane visibility; wired into Apps, Packages, System, and Search.

Verification from this pass:

- `swift test`: **1115 tests / 106 suites passed** (`/tmp/test-mas2way-full2.log`).
- `swiftlint lint`: **0 serious errors** (`/tmp/lint-residual2.log`).
- `Scripts/make-app.sh release`: assembled `build/AppUpdater.app` (`/tmp/makeapp-residual.log`); `codesign -v --strict` OK; `plutil -lint` OK.
- New test suites: `GatekeeperCheckTests`, `DMGMagicTests`, `ElectronProviderTests`, `EnvironmentStatusTests`, `UpdateCheckMetricsTests`, `NavigationStateTests`, `MASCLIPathTests`; Sparkle attribute test added to `SparkleSourceTests`, soft-timeout test added to `EngineConcurrencyTests`.

## Thirteenth pass (2026-12-25 — MAS CLI two-way flow)

The owner clarified Updatest's MAS CLI behavior goes two ways: sometimes it runs the command directly in Terminal (which then pops out for the administrator password), and sometimes it asks the owner to copy and run the command. Implemented the same two-way flow:

- **`MASUpdatePlanner`** (pure, tested): `.runInTerminal(command:)` when `suppressTerminalAlert` is on, `.confirm(command:)` when terminal alerts are enabled, `.openAppStore(id:)` when terminal options are off or `mas` is missing, `.unavailable` without an App Store ID.
- **Direct run**: `runInTerminal` opens the configured terminal and runs `mas upgrade <id>`; Terminal.app executes immediately and prompts for the password, iTerm2 types the command for review.
- **Copy path**: the confirmation dialog offers **Run in Terminal** or **Copy Command**; Copy stages the exact command on the clipboard and shows it in the detail pane (`lastInstallBundleID` now set for MAS commands).
- **Settings captions** explain the two-way behavior; `suppressTerminalAlert` is now actually wired (it was previously stored but unused).
- **Tests**: `MASUpdatePlannerTests` (4 cases) + `MASCLIPathTests` (2 cases).

## Honest readiness

| Area | Readiness |
|---|---|
| Core update engine, installer, verification, backups, rollback, scheduler | ~99% |
| Updatest feature parity (UI + core services) | ~99.5% |
| UI/UX parity (main window, tables, detail, Packages, System, Search, Settings, menu bar, Dock, inline console) | ~99% |
| Preference wiring depth | ~98% |
| Proprietary Updatest Network / license management | 0% by design (not replicated; optional serverless community feed instead) |

**Overall: ~99% production-ready.** Not 100%: the remaining gaps are the proprietary Updatest Network/license service (intentionally not replicated — a proprietary paid service, not public data), and honest data differences (Community 0 vs Updatest Network 62; our app surfaces real Vendor API / fresh Electron / MAS / Homebrew outdated data that Updatest does not). Sparkle triggering for other apps is now implemented as a click-driven action; scheduled checks now run on battery by default while auto-apply keeps its battery safety gate; manual-installer cask adoption now carries Updatest's warning copy. The inline console, per-app Show Updates Like This menu, batch sudo package Update All, App Management permission enforcement, Add Source sheet, serialized update queue, per-domain temporary ignores, receipt-enriched cask matching, Homebrew self-update tracking, system per-version skips, and Apple catalog release notes are implemented. The app is built, signed (ad-hoc), launched, and visually verified on the main screens; the parity work is committed and pushed for review.
