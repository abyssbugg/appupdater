# 10 — UI/UX Analysis (Phase 9)

**Scope:** User-facing surfaces of AppUpdater, Updatest, and MacUpdater: navigation, information architecture, update actions, settings, menu bar, accessibility, and visual design.
**Evidence:** E-003, E-004, E-007, E-008, E-009, E-010, E-019, E-021, E-040
**Limitation:** Live Accessibility-tree observation was blocked this session (E-021). Findings rely on prior live captures (2026-10-29 and 2026-11-05, E-009/E-010), screenshots (E-040), bundled docs/strings (E-007), and source review (E-019). Current Updatest 3.1.3 UI may differ from the 2026-11-05 capture.

## 1. Surface inventory

| Surface | AppUpdater | Updatest 3.1.3 | MacUpdater 3.5.0 |
|---|---|---|---|
| Main window | SwiftUI split view: sidebar (Updates/Installed), toolbar (Filter/Sort/Source/layout), app list, detail inspector | SwiftUI: sidebar Apps/Packages, capsule tabs Updates(N)/Installed/Search, toolbar Filter/Sort/List/Source/Box/Skip, list + detail | AppKit: segmented All Apps/Outdated Apps, always-visible search field, "Show all apps" popup, table columns Application/Installed/Newest/ℹ️/Update, toolbar Apps/Discover |
| Menu bar | LSUIElement status item; menu: header, Check, Open, Quit (duplicate), Self-Update, schedule lines | Status item with live count badge ("⬆ 7"); menu: App Updates (7) submenu, Refresh, Open, Settings, Check, Quit | LSUIElement; status menu (INFERRED; not captured) |
| Settings | Schedule & Notifications sheet (interval, skip on battery, catch-up, notifications, display); no auto-apply UI; no general settings window observed | Settings panes (not captured); schedule button in footer | Preferences (not captured); bundled docs describe options |
| Update action | Per-row Update…/Update All; detail pane; no confirmation for Update All; Sparkle/unknown updates offered but fail at planning | Per-row Update… + Update All; inline source links ("View GitHub", "Open App", "Homebrew Catalog") | Per-row "Manual Update" buttons; red newest text; 7-axis filters, temporary ignores with expiry, per-app auto-update row toggles, tags, release-date columns, release-notes webviews, migration assistant (E-010) |
| Footer | Schedule chip | Three chips: schedule + Homebrew definitions refreshed + Network sync countdown | Inventory sentence ("found 89 apps… 86 up-to-date and hidden, 3 have updates") + Last/Next scan times |
| Empty state | "No Selection" detail pane | "No Selection — Select an app to view more details." | — |
| Layout modes | None | List/Box compact modes | Column table |
| Localization | English only (no .lproj) | English-only resources (no app .lproj) | Base + en only in bundle; website claims 9 languages (E-027) |

## 2. Prior live audit findings (2026-10-29, E-009)

**AppUpdater issues:**
1. **[P0] Internal doc references leak into UI** — Storefront card rendered verbatim engineering text ("storefront USA is not on the documented 28-country exclusion list (MACUPDATER-FINDINGS.md §3.2 …)"). Must be plain user language.
2. **[P0] UI contradicts itself** — window title/menu said "All 84 apps up to date" while every row pill said "Not checked". Honesty violation.
3. **[P1] Two "Quit" items** in status menu.
4. **[P1] No update-count badge** on menu-bar icon (Updatest shows "⬆ 7").
5. **[P1] No app-list submenu** in status menu (Updatest lists pending apps).
6. **[P2] Toolbar overflow = five unlabeled mystery icons**; a11y reads `_simpleOverflowMenuItemClicked:`.
7. **[P2] Inspector "not checked" state is a wall of text**.
8. **[P2] Schedule sheet truncated labels**.
9. **[P3] Bundle-ID subtitles truncate mid-token**; Updatest uses that line for source.
10. **[P3] Sort control labeled "Abc"**.
11. **[P3] List reports 85 items for 84 apps** (off-by-one).
12. **[P3] All visible list cells advertise "focused"** in a11y.

**Updatest strengths to adopt:** menu-bar count badge; "App Updates (N)" submenu; per-row source attribution + inline Update buttons + Update All + section count; blue "→ new version" transition; running-app indicator; source-freshness footer; always-visible search + Updates/Installed tabs; clean empty-state inspector.

**Where AppUpdater was ahead:** per-app security panel (signature/Gatekeeper/receipts/artifact probes), storefront verdicts, per-app rules + decision-14 gated auto-apply with receipts, richer schedule facts, Terminal typing with per-use consent, MAS→cask adopt staging, pkg/vendor staged owner commands, CLI parity, verified-install security floor.

## 3. Prior live audit findings (2026-11-05, E-010)

**Pixel parity (Updatest vs AppUpdater main surface): NEAR-PIXEL PARITY.**
- Identical: centered capsule tabs (Updates(N) | Installed | 🔍), toolbar verbs (Filter/Sort/Source/layout), row anatomy (icon / bold name / gray installed → blue newest / source label / Update… pill / link), "No Selection" detail pane, footer schedule chip.
- Ours has, Updatest lacks: **Update All** pill next to "Available (N)".
- Updatest has, ours lacks:
  1. **Apps | Packages** sidebar toggle (Homebrew definitions category).
  2. Per-row source-link variants ("View GitHub" on GitHub-sourced row; ours prints "Open App" on every row).
  3. Footer three chips: schedule + Homebrew definitions refreshed + Network sync countdown (network chip excluded by our no-server lock; brew chip ties to Packages).
- Row disagreement at that time: Updatest showed cmux, Hopper, T3 Code; ours showed Ghostty, T3 Code, Telegram, Wispr Flow. Telegram row later confirmed legitimate (telegram-desktop cask 7.4.0; whole-index matcher rejects `telegram` via vendor-prefix contradiction).
- MacUpdater UI generation: AppKit table with red newest text, per-row Manual Update, 7-axis filters, temporary ignores with expiry, per-app auto-update toggles, tags, release-date columns, release-notes webviews, migration assistant.

## 4. Current source-review findings (E-019)

| ID | Severity | Finding |
|---|---|---|
| U-01 | P0 | Internal doc references still present in Storefront card (E-009); verify current build |
| U-02 | P0 | "All apps up to date" vs "Not checked" contradiction (E-009); verify fixed |
| U-03 | P1 | MenuBarView "Settings…" calls `showMainWindow()` only — does not open settings sheet |
| U-04 | P1 | No auto-apply UI: `AutoApplySettingsStore`/`AutoApplyGate` exist but no view references `autoApplyEnabled`/`isOptedIn`/`lastAutoApplyReceipt`; no settings sheet |
| U-05 | P1 | Schedule depth not surfaced: `deferWhenOffline`, `activeWindowStartMinute/EndMinute` exist in `SchedulePolicy` but `ScheduleSettingsView` exposes only interval/skipOnBattery/catchUp/notifications/display |
| U-06 | P1 | Copy says "nothing is ever applied by itself (the owner-run CLI boundary)" — contradicts in-app clicked install and auto-apply |
| U-07 | P1 | No confirmation for Update All |
| U-08 | P1 | `canUpdateInApp` ignores sha256/kind → Update…/Update All offered for Sparkle/unknown updates that fail at planning |
| U-09 | P1 | No relaunch after clicked install (`relaunchRequested: false`) |
| U-10 | P1 | Duplicate bundle IDs: requestInstall/showDetails/ignore rules keyed by bundleIdentifier → duplicate installs update/select first row; rules shared |
| U-11 | P2 | No keyboard navigation/context menus on custom ScrollView rows |
| U-12 | P2 | No Packages/System tabs; no non-app software |
| U-13 | P2 | No icon cache (NSWorkspace icon per row) |
| U-14 | P2 | No per-app channel override |
| U-15 | P2 | No paid/major-upgrade policy |
| U-16 | P2 | No architecture badge/migration assistant |
| U-17 | P2 | No localization |
| U-18 | P2 | No release-notes card? AppDetailPane has whatsNew/information/SecurityPanel — verify completeness |
| U-19 | P2 | No menu-bar count badge / pending-apps submenu (E-009) |
| U-20 | P3 | Toolbar overflow unlabeled icons (E-009) |

## 5. UX comparison summary

| Dimension | AppUpdater | Updatest | MacUpdater |
|---|---|---|---|
| Action dashboard feel | Inspector-driven; improving | Strong: count badge, per-row source + Update, Update All, freshness footer | Dense table; power-user filters/tags/ignores |
| Honesty of states | Good pills but P0 contradiction observed | Clear Available/Installed separation | "up-to-date and hidden" summary |
| Security transparency | Best-in-class (security panel, receipts, rules) | Minimal | Minimal |
| Power features | Rules, schedule depth (partially surfaced), CLI | Packages, layout modes, network sync | 7-axis filters, temporary ignores, tags, release notes, migration assistant |
| Accessibility | Custom rows lack keyboard/context menu; a11y noise | Native SwiftUI controls | AppKit table |
| Localization | None | English-only resources | Bundle en/Base only (website claims 9) |
| Menu bar | Basic; duplicate Quit; no badge | Count badge + pending submenu | Status menu |

## 6. Recommendations (UI/UX)

1. Fix P0 honesty/leak issues first (U-01, U-02) and add regression tests.
2. Add menu-bar count badge + pending-apps submenu; remove duplicate Quit.
3. Wire auto-apply settings UI (global + per-app opt-in, default OFF) and surface last receipt; fix copy.
4. Surface schedule depth (offline deferral, active window) or remove dead policy fields.
5. Make Update…/Update All reflect installability (disable/annotate Sparkle/unknown with reason).
6. Add Update All confirmation; add relaunch-after-install option.
7. Add keyboard navigation/context menus to custom rows; label toolbar overflow items.
8. Add Packages tab (Homebrew formulae) and source-link variants per row.
9. Add per-app channel override, paid/major-upgrade policy, architecture badge, migration assistant (parity with MacUpdater/Updatest).
10. Add icon cache and localize strings.

## 7. Confidence and unknowns

- VERIFIED: prior audit findings (E-009, E-010), screenshots (E-040), source-review findings (E-019).
- UNKNOWN: current Updatest 3.1.3 / MacUpdater 3.5.0 live UI state; whether U-01/U-02 were fixed since 2026-10-29.
- UNTESTED: accessibility navigation, keyboard flows, localization.

## Live UI update — 2026-12-22 (E-051, E-052)

Accessibility permission was granted after the initial pass; both apps were inspected live. Updatest now shows **10 updates available, 7 need your help** (Apps/Packages/System/Search tabs; Updatest Network source; System 1 update; "Unable to check Homebrew" warning). MacUpdater shows **70 apps, 0 updates, 0 ignored/hidden**, last scan 1 day ago, next scan in 9 minutes. This supersedes the earlier "Updatest 1 update / 68 apps snapshot" figures where they differ; the stored snapshot and prior captures remain valid historical evidence. See 02 and 03 for the full live trees.

## Addendum — 2026-12-24 (live UI + source verification; E-051, E-052, E-061)

- **Updatest live:** 10 updates available, 7 need your help; Apps/Packages/System/Search; per-row source chips; **Update** for directly actionable (Hopper, magpie, Rex) vs **Open...** for "need your help" (ChatGPT, Claude, Ghostty, Orca, T3 Code); inline release notes for magpie/Orca; "Unable to check Homebrew" warning; Refresh/Update All; No App Selected.
- **MacUpdater live:** 70 apps, 0 ignored/hidden, 70 up-to-date, 0 updates; All Apps/Outdated Apps; columns Application/Installed Version/Newest Version/ℹ️/Update; toolbar Apps/Discover/Settings/Documentation; Last scan 1 day ago, Next scan in 9 minutes.
- **Our prior UI P0s fixed in source:** storefront caption is plain language (`SecurityPanelCard.swift:166-205`); summary says "Not Checked Yet"/"No Updates Available" and "X of Y apps checked — nothing newer was found" (`AppListPane.swift:225-236`, `MenuBarView.swift:22`). Live UI not re-verified because `build/` is absent.
- **Still open:** MenuBar Settings… only shows main window (`MenuBarView.swift:48,88-90`); no count badge/pending submenu; no auto-apply UI; schedule depth not surfaced; Update… offered for uninstallable updates (`MainShared.swift:115`); no Update All confirmation; no relaunch; no Packages/System tabs; no layout modes; no keyboard/context menus; no icon cache; no localization; no crash reporting.
