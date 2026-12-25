# 14 — Three-Way Feature Comparison Matrix (Phase 12)

**Scope:** Feature-by-feature comparison of AppUpdater (HEAD `2bb02f9`), Updatest 3.1.3, and MacUpdater 3.5.0.
**Evidence:** E-003–E-013, E-018–E-024, E-026, E-027, E-035, E-040
**Legend:** Yes = implemented/observed; Partial = implemented with gaps or core-only; No = not implemented/observed; Unknown = not observable; Inferred = inferred from inventory/storage.

Machine-readable copy: [feature-matrix.csv](feature-matrix.csv).

| Feature | Category | AppUpdater | Updatest | MacUpdater | Gap/Priority | Evidence |
|---|---|---|---|---|---|---|
| App discovery | Scan /Applications | Yes | Yes | Yes | Parity | E-012,E-022,E-023 |
| App discovery | Scan ~/Applications | No (not default) | Yes | Yes | P1 gap | E-013,E-022,E-023 |
| App discovery | Custom scan locations | Yes | Unknown | Unknown | Advantage | E-019 |
| App discovery | Recursive app discovery | No (non-recursive) | Inferred | Inferred | P2 gap | E-019,E-022 |
| App discovery | Exclude system apps (Safari) | No (includes, unknown) | Yes | Yes | P2 gap | E-013 |
| App discovery | Non-app software (Homebrew formulae, system updates) | Partial (Brew pins/index core; not in inventory) | Yes (205 formulae, system updates) | Yes (non-app list) | P2 gap | E-019,E-022,E-023 |
| App discovery | Mac App Store receipt detection | No (wrong path) | Yes | Yes | P0 bug | E-018 |
| App discovery | Duplicate bundle-ID handling | No (keyed by bundle ID) | Unknown | Unknown | P1 bug | E-019 |
| App discovery | Signature/team-ID capture | No (nil) | Unknown | Unknown | P1 gap | E-019 |
| App discovery | FSEvents inventory refresh | Yes (inventory only) | Unknown | Unknown | Advantage | E-019 |
| Update sources | Mac App Store / iTunes lookup | Implemented but never runs | Yes (appStore) | Yes | P0 bug | E-018,E-022 |
| Update sources | Homebrew Cask index | Yes (cached, aliases) | Yes (homebrew/homebrewCatalog) | Yes (DB) | Parity | E-019,E-022 |
| Update sources | Homebrew formula API | Partial (BrewFormulaIndexStore, pins) | Yes (api) | Yes (non-app) | P2 gap | E-019,E-022 |
| Update sources | Sparkle appcast | Yes (but current→nil) | Yes | Yes | P0 bug | E-013,E-019 |
| Update sources | Sparkle channel selection (SUDefaultChannel) | Yes | Unknown | Unknown | Advantage | E-019 |
| Update sources | Sparkle feed derivation (AppCenter/DevMate/Hockey) | Yes | Unknown | Unknown | Advantage | E-019 |
| Update sources | Sparkle feed discovery beyond Info.plist (Grammarly) | No | Yes (download-mac.grammarly.com) | Yes | P1 gap | E-016,E-024 |
| Update sources | GitHub Releases | Partial (only from Sparkle feed URL) | Yes (bundle links) | Yes (DB) | P1 gap | E-013,E-019 |
| Update sources | Electron app-update.yml / latest-mac.yml | Partial (latest-mac.yml only; 404→nil) | Yes (yml variants + RELEASES.json) | Yes (DB) | P1 gap | E-013,E-020,E-024 |
| Update sources | Electron asar scanning | Yes (AsarReader) | Yes | Unknown | Parity | E-019 |
| Update sources | Vendor API source | No | Yes (api) | Yes (DB) | P2 gap | E-013,E-022 |
| Update sources | Vendor website scraping | No (out of scope v1) | No | Yes (inject.js/readability.js/homepages.json) | Out of scope | E-004 |
| Update sources | Manual source pin (owner attestation) | Yes | No | No | Advantage | E-019 |
| Update sources | Signed rule packs | Yes | No | No | Advantage | E-019 |
| Update sources | Setapp / iOS-on-Mac / storefront awareness | Yes | Unknown | Unknown | Advantage | E-019 |
| Update sources | Source precedence + contradiction checks | Partial (Orca/Muse gaps) | Unknown | Unknown | P0/P1 bug | E-015,E-013 |
| Version intelligence | Semver numeric comparison | Yes | Yes | Yes | Parity | E-019 |
| Version intelligence | Prerelease/channel handling | Partial (stable label only; demo policy) | Partial (Hopper demo update) | Yes | P1 gap | E-013,E-017 |
| Version intelligence | Vendor version schemes (Brave, Parallels) | No (bugs) | Partial | Yes | P1 bug | E-014,E-017 |
| Version intelligence | Build-number comparison | Partial (Sparkle build-only dropped) | Yes | Yes | P1 bug | E-019 |
| Version intelligence | Current Sparkle app → current verdict | No (unknown) | Yes | Yes | P0 bug | E-013 |
| Version intelligence | Architecture (Mach-O) awareness | Yes (CandidateFilter arch report) | Unknown | Migration assistant | Partial parity | E-019,E-010 |
| Download | HTTPS-only incl. redirects | Yes | Unknown (ATS arbitrary loads) | Unknown | Advantage | E-019,E-003 |
| Download | SHA-256 verification | Yes (required) | Delegated (Homebrew/vendor) | Unknown | Parity/Advantage | E-019 |
| Download | EdDSA verification | No (not implemented) | Self-update only | Self-update keys bundled | P0 gap | E-019,E-004 |
| Download | Code-signature/team-ID verification | No | Unknown | Unknown | P0 gap | E-019 |
| Download | Proxy support | Partial (not all sources) | Unknown | Unknown | P1 bug | E-019 |
| Download | Timeouts/cancellation | Partial (per-source; no overall) | Cached | Unknown | P1 bug | E-020 |
| Download | Resumable downloads/artifact cache | No | Unknown | Unknown | P2 gap | E-019 |
| Installation | Dry-run install plan | Yes | No | No | Advantage | E-019 |
| Installation | Atomic swap (JMSU-style) | Yes | Homebrew/vendor | Helper-based | Parity | E-019,E-003 |
| Installation | Backups + retention | Yes (default 3) | No | Yes (docs) | Advantage | E-019,E-007 |
| Installation | Rollback/restore UI | No | No | Unknown | P2 gap | E-019 |
| Installation | Quit running app flow | Yes | Unknown | Yes (docs) | Parity | E-019,E-007 |
| Installation | Relaunch after install | No (relaunchRequested false) | Unknown | Unknown | P1 bug | E-019 |
| Installation | Privileged helper (SMAppService) | Partial (protocol/gate/service; no executable target) | No (Homebrew/sudo) | Yes (helper + LaunchDaemon) | P2 gap | E-019,E-004 |
| Installation | PKG/privileged staged commands | Yes | Homebrew/sudo | Helper | Advantage | E-019 |
| Installation | MAS force-update / MAS→vendor replacement | Partial (MASAdopt core) | Unknown | Unknown | P2 gap | E-019 |
| Installation | Auto-apply (global + per-app opt-in) | Partial (core only; UI unwired) | No | No | P1 bug | E-019 |
| Installation | Update All | Yes (no confirmation) | Yes | No (per-row Manual Update) | Partial parity | E-010 |
| Installation | Version read-back shortfall detection | Yes | Unknown | Unknown | Advantage | E-019 |
| Installation | Install receipts/ledger | Yes | Unknown | Unknown | Advantage | E-019 |
| Installation | Crash reporting | No | No | Yes (CrashHelper.app) | P2 gap | E-004 |
| Scheduling | Scheduled checks | Yes | Yes | Yes | Parity | E-019,E-005 |
| Scheduling | Catch-up / battery / offline deferral | Partial (offline/active window not surfaced) | Unknown | Unknown | P1 gap | E-019 |
| Scheduling | Active window policy | Yes (core; not surfaced) | Unknown | Unknown | P1 gap | E-019 |
| Scheduling | Local notifications + actions | Yes | Unknown | Yes (UserNotifications linked) | Parity | E-019,E-004 |
| UI/UX | Main window list + detail | Yes | Yes | Yes | Parity | E-010 |
| UI/UX | Menu-bar count badge | No | Yes | Unknown | P1 gap | E-009 |
| UI/UX | Pending-apps submenu | No | Yes | Unknown | P1 gap | E-009 |
| UI/UX | Per-row source attribution + inline Update | Partial | Yes | Yes (Manual Update) | P1 gap | E-009,E-010 |
| UI/UX | Source-freshness footer | No | Yes | Yes (Last/Next scan) | P2 gap | E-010 |
| UI/UX | Packages tab | No | Yes | No | P2 gap | E-010 |
| UI/UX | Layout modes (list/box) | No | Yes | No | P2 gap | E-010 |
| UI/UX | Advanced filters / temporary ignores / tags | Partial (rules) | Partial (Filter/Sort) | Yes (7-axis, expiry, tags) | P2 gap | E-010 |
| UI/UX | Release notes webview | Partial (whatsNew) | Unknown | Yes | P2 gap | E-010 |
| UI/UX | Migration assistant | No | No | Yes | P2 gap | E-010 |
| UI/UX | Per-app channel override | No | Unknown | Unknown | P2 gap | E-019 |
| UI/UX | Paid/major-upgrade policy | No | Unknown | Yes (paid upgrades docs) | P2 gap | E-007 |
| UI/UX | Keyboard navigation/context menus | No | Native SwiftUI | AppKit table | P2 gap | E-019 |
| UI/UX | Accessibility hygiene | Partial (a11y noise) | Native | Native | P2 gap | E-009 |
| UI/UX | Localization | No | English-only resources | Bundle en/Base (site claims 9) | P2 gap | E-027 |
| UI/UX | Security panel (signature/Gatekeeper/receipts) | Yes | No | No | Advantage | E-009,E-019 |
| UI/UX | Welcome tour | Yes | Unknown | Unknown | Advantage | E-019 |
| UI/UX | Settings: schedule/notifications/locations/proxy/rules/brew pins/helper status | Yes (multiple sheets) | Settings panes | Preferences | Advantage | E-019 |
| Platform | CLI parity | Yes (scan/check/install/security/brew/proxy) | No (client CLI in MacUpdater) | Yes (macupdater_client) | Advantage | E-019,E-026 |
| Platform | Self-update | Sparkle 2.10.1 | Sparkle 2.10.1 | Built-in Sparkle-derived | Parity | E-003,E-004 |
| Platform | Notarization/hardened runtime | Ad-hoc (notarization abandoned) | Developer ID notarized | Developer ID notarized | Distribution gap | E-003,E-004 |
| Platform | Serverless / no owner server | Yes | Partial (updatest.network appcast) | No (DB server, discontinued) | Advantage | E-003,E-004,E-035 |
| Platform | Localization of docs | English | English | English + site 9 languages | P3 gap | E-027 |
| Platform | Discontinued/maintenance risk | Active | Active | Discontinued 2026-01-01 | Opportunity | E-035 |

## Summary counts

| Product | Yes | Partial | No | Unknown/Inferred |
|---|---|---|---|---|
| AppUpdater | 32 | 17 | 27 | 0 |
| Updatest | 26 | 4 | 12 | 26 |
| MacUpdater | 33 | 0 | 9 | 27 |

## Reading the matrix

- **AppUpdater strengths:** security panel, manual pins, signed rule packs, storefront/Setapp/iOS-on-Mac awareness, Sparkle channel selection and feed derivation, dry-run planner, backups/retention, receipts/ledger, CLI parity, serverless design, FSEvents inventory refresh, proxy subsystem, schedule depth (core), welcome tour, multiple settings sheets.
- **Updatest strengths:** MAS source, Sparkle current attribution, Electron feed variants, GitHub bundle-link discovery, Packages tab, menu-bar badge/submenu, per-row source links, source-freshness footer, layout modes, Homebrew formula API, vendor API source, notarized distribution.
- **MacUpdater strengths:** DB coverage (Tier-1/Tier-2), non-app software, 7-axis filters, temporary ignores with expiry, tags, release-date columns, release-notes webviews, migration assistant, paid-upgrade policy, privileged helper, CrashHelper, 9-language website.
- **Shared gaps:** no rollback UI (AppUpdater/Updatest), no per-app channel override, no localization in app bundles, no crash reporting in AppUpdater/Updatest.
- **MacUpdater risk:** discontinued 2026-01-01; DB server until 2026-12-31; no maintenance — a market opening for AppUpdater.

## Confidence

- VERIFIED: AppUpdater features from source/tests; Updatest/MacUpdater features from bundles, storage, docs, prior UI captures.
- INFERRED: Updatest precedence, MacUpdater DB flow, some competitor install mechanics.
- UNKNOWN: live UI state of competitors; exact MacUpdater restore flow; Updatest signature verification.

## Live UI update — 2026-12-22 (E-051, E-052)

Accessibility permission was granted after the initial pass; both apps were inspected live. Updatest now shows **10 updates available, 7 need your help** (Apps/Packages/System/Search tabs; Updatest Network source; System 1 update; "Unable to check Homebrew" warning). MacUpdater shows **70 apps, 0 updates, 0 ignored/hidden**, last scan 1 day ago, next scan in 9 minutes. This supersedes the earlier "Updatest 1 update / 68 apps snapshot" figures where they differ; the stored snapshot and prior captures remain valid historical evidence. See 02 and 03 for the full live trees.

## Addendum — 2026-12-24 (live-verified rows; E-051, E-052, E-058–E-060)

Added to `feature-matrix.csv`: Updatest Network paid crowd-data source ($1.99/mo or $12.99/yr; Open... semantics); System updates tab (gdmf/swscan; live 1 update); GitHub token/PAT + rate-limit handling (5,000/hr vs 60); in-app Homebrew adoption/sync; verified-installs claim (security model unobservable); download retry/resume/progress; quit escalation ladder (MacUpdater binary strings); multi-instance quit sweep; bounded check concurrency + deadline; demo/trial SKU policy; space/channel-in-version parsing; build-only update detection; numeric prerelease semver rule; cask depends_on compatibility labeling; notarized distribution; MacUpdater hidden auto-update options; MacUpdater DB deadline 2026-12-31.

**Live scoreboard:** Updatest 10 updates (7 need help); MacUpdater 0; ours 1 false positive + 19 unknown + 8 missed updates. Feature breadth is not the bottleneck — correctness is.
