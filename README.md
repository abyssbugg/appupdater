# AppUpdater

A **hybrid** macOS app updater: MacUpdater's execution engine (scan, one-click verified
install, backups, quit/relaunch, scheduler) combined with Updatest's serverless source
strategy (public Homebrew cask index, each app's own Sparkle appcast, Mac App Store lookup,
GitHub releases, vendor release APIs, Electron metadata). It also updates itself via
Sparkle 2 (EdDSA-signed).

**Status:** built and in owner live-testing. Latest release: **v0.1.0** (2026-10-27,
ad-hoc signed, NOT notarized — Gatekeeper warns on first launch). Swift 6.4 / SwiftPM,
macOS 15.0+. Ground truth for decisions, gate and open items: [`AGENTS.md`](AGENTS.md);
how-to-work protocol: [`CLAUDE.md`](CLAUDE.md).

## Positioning

AppUpdater is for people who want **MacUpdater-style execution** (verified download,
pre-swap backup, graceful quit, atomic swap, rollback, scheduler) with **Updatest-style
serverless sources** (no account, no owner-operated backend, no crowd telemetry). It is
not a clone of either product and does not copy their proprietary data or code.

| Capability | AppUpdater |
|---|---|
| Sources | Public Homebrew cask index, app Sparkle appcasts, Mac App Store lookup, GitHub Releases, built-in vendor release APIs (Ghostty, T3 Code), Electron metadata (least-trusted, strictly-newer only), manual pins, verified EdDSA rule packs |
| Install | HTTPS-only (including redirects), SHA-256 or EdDSA verification, artifact magic check, pre-swap zip backup, code-signature identity check, graceful quit ladder (AppleScript → terminate → opt-in force), atomic swap, optional relaunch |
| Rollback | Backups list + confirmed restore (refuses while running; overwrite requires explicit opt-in) |
| Mac App Store | Inform-only by default; optional staged Homebrew adoption (`brew install --cask --adopt`) with paid-app warning and explicit force-override confirmation — AppUpdater never runs brew |
| Packages / System | Full Homebrew package management (formulae + casks: outdated, pinned, deprecated, disabled, dependencies, adopt/unadopt, sync/repair, update, reinstall, uninstall, cleanup, doctor, Brewfile export) and System tab (macOS Software Update, Homebrew self-update, Command Line Tools, Rosetta; macOS updates staged as owner-run commands) |
| UI / UX | Updatest-style main window: left icon rail (Apps / Packages / System / Search), Apps table with App / Installed / Available / Source columns, blue Update All, selected-row highlight, Updatest-style detail pane with managed-updater and source cards, Packages and System tables with detail panes, and bottom status bar |
| Organization | Search, category menu (all/updates/adoptable/skipped/out-of-sync/ignored/warnings/sources/system), source filter, release notes in list, keyboard navigation, tags, per-app ignore/version/auto-check rules, per-app Sparkle channel override |
| Detail & settings | Update pair, notices, release notes (inline or HTTPS link), permissions, notes, version-comparison explanation, source actions, debug info, managed-updater handoff, uninstall/adopt/unadopt/sync/repair; Settings panes General, Discovery, Installation, Ignored, Network, Advanced, About; Console log; multi-page welcome tour |
| Integrations | Optional serverless community version feed + anonymous sharing (user-configured HTTPS endpoints; no proprietary Updatest Network data), optional Keychain-stored GitHub token, launch at login, appearance, Dock badge, Touch ID for sudo staged commands, App Management permission guidance |
| Schedule | Interval, battery/offline deferral, active window, wake catch-up, local notifications, opt-in per-app auto-apply (user-space only; PKG never auto-applied) |
| Privacy | No account, no telemetry, no proprietary crowd network; optional community feed/sharing is off by default and sends only bundle ID/version/build/OS/arch; diagnostics are local and contain no secrets |
| Localization | String Catalog with English + Spanish core UI strings |

**Honest limits:** unsigned/not-notarized builds carry the documented Gatekeeper caveat;
the privileged helper is built dormant (no SMAppService registration, no `installer(8)`
execution); PKG and vendor-installer flows stage owner-run commands; macOS system
updates, Touch ID for sudo, and admin-required adoption are staged as owner-run commands;
apps without a public source stay `unknown` rather than guessed; the vendor API adapters
cover two apps and use the public GitHub Releases API (rate-limited when unauthenticated);
Updatest Network is a proprietary paid service and is not replicated — AppUpdater offers
an optional serverless community feed instead.

## Layout

| Path | What |
|---|---|
| `Sources/AppUpdaterCore` | dependency-free engine: scan, sources, version oracle, installer, schedule, auto-apply gate, notifications, vendor APIs, benchmark harness, … |
| `Sources/AppUpdaterApp` | SwiftUI window + menu-bar shell (LSUIElement), Sparkle self-update, String Catalog resources |
| `Sources/appupdater-cli` | `scan` / `check` / `install` (dry-run default, `--apply`) / `security` / `brew-*` / `proxy` / `diagnostics` / `benchmark` / `backups` / `restore`; JSON on stdout |
| `Sources/AppUpdaterHelper` | built-dormant privileged helper executable (refuses honestly; never runs `installer(8)`) |
| `Tests/AppUpdaterCoreTests` | Swift Testing suite (XCTest discovery is broken on this toolchain) |
| `Scripts/make-app.sh`, `Scripts/make-release.sh` | bundle assembly + signed release pipeline |
| `docs/` | architecture (`MACUPDATER-BREAKDOWN.md`), phase history (`BUILD-PLAN.md`), release runbook, threat model, competitive analysis, evidence, full log (`archive/AGENT_LOG.md`) |

## Quick start

```
swift build && swift test
swift run appupdater-cli scan
swift run appupdater-cli check --apps Ghostty
swift run appupdater-cli benchmark
Scripts/make-app.sh release && open build/AppUpdater.app
```

## Security floor

HTTPS-only downloads (including every redirect hop), SHA-256 or EdDSA verification +
artifact magic before anything is replaced, bundle-identifier and code-signature identity
checks at swap, zip backup before swap, and a confirmed rollback path. PKG installers and
`brew --adopt` are never executed — only staged as owner-run commands. No privileged
helper is active (built dormant; activation needs Developer ID).
