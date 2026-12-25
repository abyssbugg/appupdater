# 01 — Environment Inventory (Phase 0)

**Date:** 2026-12-22
**Machine:** MacBook Pro (MacBookPro17,1), Apple M1, 8 cores (4P+4E), 16 GB RAM
**OS:** macOS 27.4 (build 26D5036g), Darwin 27.4.0, arm64
**Workspace:** `/Users/datamatics/.capy/worktrees/jam_01MAFSBTZXT70NAT411DCW2KS1/appupdater` (worktree of `abyssbugg/appupdater`, HEAD `2bb02f9`)

## 1. Development tools

| Tool | Version / path | Evidence |
|---|---|---|
| Swift | 6.4.4 (swiftlang-6.4.4.3.6, clang-2100.5.3.3), target arm64-apple-macosx27.4.0 | E-001 |
| Xcode | 27.3 (27C47) | E-001 |
| SwiftPM | bundled with toolchain; `swift build` / `swift test` / `swift run` work | E-001, E-028 |
| swiftlint | installed at `/opt/homebrew/bin/swiftlint` | E-001 |
| Homebrew | 7.0.22-16-g9fa33df at `/opt/homebrew/bin/brew` | E-001 |
| git, python3, node, jq, plutil, codesign, spctl, lipo, otool, nm, strings, defaults, sqlite3 | present | E-001 |

## 2. MCP / tool capabilities available

From the session tool registry (relevant to this analysis):

- **computer-use** (`tools.capy.computer`): owner consent granted, but **macOS Accessibility permission is not granted to Capy**, so app window trees/screenshots are blocked (E-021).
- **web_search / web_fetch**: used for published competitor documentation (E-008).
- **GitHub MCP**, **CircleCI**, **Codacy**, **CodeRabbit**, **Sourcery**, **Verity**, **sequential-thinking**, **firecrawl/tavily/exa**, **desktop-commander**, etc.: available in the session registry; not all were needed for this pass.
- **No MCP capability was required for bundle inspection**; all bundle/local-storage inspection used standard macOS tools.

## 3. Target applications (competitors)

| Field | Updatest | MacUpdater |
|---|---|---|
| Path | `/Applications/Updatest.app` | `/Applications/MacUpdater.app` |
| Display name | Updatest | MacUpdater |
| Version | 3.1.3 (build 20261215.1548) | 3.5.0 (build 17599) |
| Bundle ID | `app.updatest.Updatest` | `com.corecode.MacUpdater` |
| Architectures | universal (x86_64 + arm64) | universal (x86_64 + arm64) |
| Minimum macOS | 15.0 | 12.4 (Info.plist); readme says 13 |
| Signing | Developer ID Application: Huge Ideas (J7Y6D5GNLH), notarized, hardened runtime | Developer ID Application: CoreCode Limited (9D78DG5ACV), notarized, hardened runtime |
| Category | utilities, LSUIElement (menu-bar app) | utilities, LSUIElement (menu-bar app) |
| Copyright | © Workbrew 2026 | © 2025 CoreCode Limited |
| Evidence | E-003 | E-004 |

## 4. Own application repository

| Field | Value | Evidence |
|---|---|---|
| Repo | `abyssbugg/appupdater` (public) | E-011 |
| Worktree HEAD | `2bb02f9` "feat(icons): app icon + matching menu-bar glyph from one symbol" | E-029 |
| Languages | Swift (SwiftPM; tools-version 6.3; platform macOS 15) | E-011 |
| Source size | 28,753 lines across `Sources/` (AppUpdaterCore, AppUpdaterApp, appupdater-cli) | E-011 |
| Test size | 22,772 lines across 60 test files in `Tests/AppUpdaterCoreTests` | E-011 |
| Dependencies | Sparkle 2.10.1 (exact pin) — self-update only; AppUpdaterCore is dependency-free | E-011 |
| Build system | SwiftPM; `Scripts/make-app.sh` assembles the .app; `Scripts/make-release.sh` release pipeline | E-011 |
| Test result (this session) | **920 tests in 80 suites passed** (61.3 s) | E-028 |
| Built app in worktree | `build/` absent (not built in this worktree) | E-033 |
| Docs | `AGENTS.md`, `CLAUDE.md`, `README.md`, `docs/BUILD-PLAN.md`, `docs/MACUPDATER-BREAKDOWN.md`, `docs/RELEASE-PLUMBING.md`, `docs/threat-model/PRIVILEGED-HELPER-REVIEW.md`, `docs/evidence/`, `docs/archive/AGENT_LOG.md` | E-037 |

## 5. Installed application inventory (approved inventory for Phase 3)

- `/Applications` contains 65 `.app` bundles (including Updatest and MacUpdater) plus `Utilities/` and a Safari symlink. Our CLI `scan` (default /Applications + custom locations; none configured) found **65 apps** (E-012).
- `~/Applications` contains additional apps (ChatGPT, ChatGPT Go, ChatGPT Ollama, Claude Code URL Handler, and non-app folders). Updatest's snapshot has **68 applications**; MacUpdater's saved data has **70 records** (including non-app software: a JDK and a workflow) (E-013, E-022, E-023).
- The full per-app comparison is in `04-application-discovery.md`.

## 6. Limitations before continuing

1. **Live UI observation blocked** — Accessibility permission missing for Capy; computer-use returned `permission_denied`. UI analysis uses prior captures (2026-10-29, 2026-11-05), bundled localizable strings/nibs, published docs, and source review. (E-021)
2. **Network reachability** — `formulae.brew.sh` (GitHub Pages IPs 185.199.108–111.153) and some GitHub endpoints were in TCP SYN_SENT during the session, causing CLI check stalls (~60 s) and some live lookups to fail/time out. This is an environment condition, not proof of a competitor defect; it did expose AppUpdater's lack of short per-request timeouts and cache-first behavior. (E-020)
3. **No destructive testing** — no downloads, installs, updates, uninstalls, or settings changes were performed on competitors or user apps. Download/install behavior is documented/observed from UI/docs/code and marked UNTESTED where not exercised.
4. **No competitor decompilation in this pass** — bundle metadata, bundled docs, local storage, published docs, and observable behavior only. Prior repo research (`docs/MACUPDATER-BREAKDOWN.md`, `docs/archive/AGENT_LOG.md`) is cited as prior evidence where relevant, not re-verified by decompilation.
5. **Privacy** — personal identifiers (serial number, hardware UUID, license/email data) are excluded from this report. Competitor local storage was inspected for app-related keys only.
