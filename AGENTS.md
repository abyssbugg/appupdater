# Project Rules (ALWAYS LOAD)

You are working in the **AppUpdater** project. This file is the canonical continuity contract for every coding-agent session started in this directory, whatever the agent (Claude, Grok, Codex, ZCode, droid, or other). Read it fully before acting — **together with `CLAUDE.md`, which holds the binding Operating protocol (HOW to work)**. Treat locked decisions as ground truth. If a request conflicts with them, flag the conflict and wait.

**CRITICAL: You must open and read the contents of `CLAUDE.md` before writing any code.**

**Full work history (verbatim):** [`AGENTS_LOG.md`](AGENTS_LOG.md) — the single, append-only project log from 2026-12-22, linked from both this file and `CLAUDE.md`. Earlier history (2026-10-26 → 2026-11-29, newest on top) stays read-only in `docs/archive/AGENT_LOG.md`.

**FROZEN FILE.** No agent edits this file (or `CLAUDE.md`). Only the owner changes them (versioned pre-commit hook: `APPUPDATER_OWNER_APPROVED=1`). Everything that happens on the project — work done, decisions, new gotchas, open items, gate results — is appended to `AGENTS_LOG.md`; where we are now lives in `STATE.md`. To suggest a change here, add a `PROPOSAL` entry to `AGENTS_LOG.md` and tell the owner.

---

## Project identity

| Field | Value |
|---|---|
| **Name** | **`AppUpdater`** |
| **Local path** | `/Users/datamatics/dev/appupdater` |
| **Canonical remote** | `github.com/abyssbugg/appupdater` (created PRIVATE 2026-10-26; **PUBLIC — owner-accepted 2026-10-30**: self-update depends on it (SUFeedURL = raw.githubusercontent.com/…/appcast.xml + GitHub Releases assets); no secrets in-repo (EdDSA private key in login keychain; docs/reverse purged); source of truth for pull/push) |
| **Live surfaces** | none yet (planned: signed/notarized macOS app; self-updates via Sparkle appcast; no owner-operated server required for v1) |
| **Phase** | prototype (code build starting; analysis phase complete) |
| **Owner intent** | hybrid macOS app updater combining MacUpdater's execution engine (scan, one-click install, backups, privileged install path, scheduler) with Updatest's serverless source strategy (public cask index, app's own Sparkle appcast, GitHub/Electron, App Store lookup). For the owner AND public release. |

---

## Non-negotiable decisions (LOCKED)

1. **Project name is `AppUpdater`.** Bundle ID proposal `io.appupdater.AppUpdater` (adjustable only before first signed release). Owner accepted 2026-10-26.
2. **Scope BOTH:** app updates *other* installed apps AND self-updates via Sparkle. Locked 2026-10-26.
3. **Architecture HYBRID:** MacUpdater execution engine + Updatest source strategy, one app. Locked 2026-10-26.
4. **Mac App Store apps BOTH modes:** inform-only display AND a force-update path including MAS→vendor-download replacement. Locked 2026-10-26.
5. **Audience BOTH:** private use and public release → build code-signable/notarizable from day one; zero hard dependency on an owner-operated server; public data sources first. Locked 2026-10-26.
6. **Security floor:** HTTPS-only downloads; SHA-256 (or EdDSA-signed artifact) verification before replace; EdDSA (`SUPublicEDKey`) for our own updates; root operations only via SMAppService-style daemon (never `AuthorizationExecuteWithPrivileges`). Locked 2026-10-26. **Auth-touching code gets a threat-model review before implementation (CLAUDE.md §7).**
7. **Not building UI before scan/update pipeline core is real.** Engine-first phase order. Locked 2026-10-26.
8. **Stack freeze:** Swift 6.4, Xcode 27 project toolchain, SwiftPM dependency management; app dependency: **Sparkle 2** (self-update only); UI: SwiftUI window + AppKit menu-bar shell (LSUIElement); **deployment target macOS 15.0**. Locked 2026-10-26 (owner answering 4-question gate).
9. **Signing mode:** personal-use ad-hoc signing for local builds AND for public GitHub Releases distribution (v0.1.0 published 2026-10-27 with the Gatekeeper first-launch caveat documented in its notes). **Notarization explicitly ABANDONED for now — owner directive 2026-10-27** ("let's forget and abandon notarization for now"); no distribution claims beyond the documented unsigned-app caveat. Developer ID/notarization becomes relevant only if the owner later enrolls (optional, not planned). Locked 2026-10-26; amended by owner 2026-10-27.
10. **Parallel-work discipline (owner-directed):** use git worktrees + subagents to cover independent lanes and never let the privileged-helper path slow core progress — but strictly per CLAUDE.md §5: phases sequential, lanes parallel, non-overlapping file ownership, verified-before-done. No unprofessional race-to-clone. Locked 2026-10-26.
11. **Manual-over-builtin (gap sprint):** a per-app manual pin (`manual_sources.json`, github repo or cask token) is an owner attestation — the engine consults ONLY the pinned source for that app; built-ins are never queried for it and a pin's throw is recorded verbatim with NO silent builtin fallback. The pin's claim still passes the standard strictly-greater gate at resolve time, so a pin never manufactures an update the installed version refutes. Locked 2026-10-27.
12. **Electron claims stance:** Electron-derived claims (app-update.yml / asar / latest-mac.yml) are least-trusted (`.unknown`): consulted only when NO cask/sparkle/mas/github candidate exists for the app AND only when strictly newer than the installed version (equal/older — e.g. vendor republish, "0.0.0" probes — never surfaces). Installs from them stay out of scope (SHA-512-only upstreams): info + manual staging only. Locked 2026-10-27.

14. **Auto-apply consent boundary (AMENDED 2026-10-28, owner hybrid decision):** the app's DEFAULT remains click-driven — nothing auto-applies unless the owner opts in. Opt-in per-app auto-apply is now authorized with MacUpdater's safety gates, for USER-SPACE updates only (zip/dmg via the existing verified install chain): a global master switch (default OFF) AND per-app opt-in (default OFF) must both be on; PKG/privileged paths are NEVER auto-applied (staged owner commands only, unchanged); every auto-apply produces full verbatim receipts; all of MacUpdater's exclusion gates apply (battery, offline, running-app quit flow — reused unchanged). This amends the earlier "never auto-applies" boundary; the older docs phrase it as the pre-amendment rule.
13. **FS events = inventory re-scan only:** an FSEvent on a scan root may refresh the installed-apps list; it NEVER triggers source checks, notifications, schedule mutation, or installs. The scheduled engine stream remains the ONLY automatic check path. Locked 2026-10-27.

15. **Agent files:** this file and `CLAUDE.md` are frozen; all activity goes to `AGENTS_LOG.md`; `STATE.md`, `POSSIBLE.md`, `IMPOSSIBLE.md` are agent-writable under `CLAUDE.md` §8. Adopted 2026-12-22 (owner: adopt and adapt the KOKUJO agent-file recipe for AppUpdater).
16. **No destructive actions (anti-nuke):** never force-push, rewrite or delete history (`push --force`, `reset --hard` on shared branches, `rebase` of pushed commits, `filter-repo`), never delete branches/tags/repos/releases, never skip hooks (`--no-verify`, `core.hooksPath`), never disable CI checks, never `rm -rf` outside build output, never unpublish a release. Prefer the macOS Trash. Irreversible actions need the owner's explicit OK. (The 2026-10-29 `docs/reverse/` history purge was a one-time owner decision, recorded in `docs/HISTORY-PURGE-MAP.md`.) Adopted 2026-12-22 with lock 15.

Only the owner adds or removes a lock, here and with a `DECISION` entry in `AGENTS_LOG.md`.

---

## Operating protocol (HOW to work — BINDING, lives in `CLAUDE.md`)

The full operating protocol lives in **`CLAUDE.md`** and is binding for every session, every agent: sequential-thinking decomposition before code, deliberate tool selection, comprehension before change, no bug-on-bug patching, phase-sequential / subagent-parallel execution, the verification gate, and honest reporting.

**CRITICAL: You must open and read the contents of `CLAUDE.md` before writing any code.** This file (AGENTS.md) is the WHAT — locked facts and the gotcha ledger snapshot; CLAUDE.md is the HOW. Open items live in `STATE.md`; new gotchas are `GOTCHA` entries in `AGENTS_LOG.md`.

---

## Product model (what we build)

```
User → AppUpdater.app (menu-bar app + window, LSUIElement)
     → ScanEngine (enumerate /Applications + custom folders, Info.plist with fixups)
     → SourceStrategy (MAS receipt+iTunes lookup → cask JSON index → app's own Sparkle
       appcast → GitHub releases → [opt-in, later: Electron endpoints / vendor scrape])
     → VersionOracle (Sparkle-style comparator + special cases)
     → Installer (download HTTPS → verify SHA-256/EdDSA → backup DMG/ZIP → quit-running-app
       flow → atomic swap JMSUPlainInstaller-style → relaunch → post-scan)
     → Optional privileged daemon (SMAppService, phase 2) for PKGs + password-less installs
     → Self-update (Sparkle 2 appcast + EdDSA signing in release pipeline)
```

- Product class: macOS maintenance/update manager. Reference products: MacUpdater 3, Updatest 3.
- Honest boundary: shows truthful newest-version data from live public sources; no fake "success"; apps we cannot verify are labeled unknown, never guessed.
- Deep architecture + field evidence: `docs/MACUPDATER-BREAKDOWN.md`.

## Out of scope

- No vendor-specific autoupdater interference list hacks in v1 (Adobe/BattleNet-style built-in updaters are skipped, not fought).
- No scraping tier in v1 (deferred until public sources exhausted).
- No iOS/iPadOS support; macOS only.

---

## Continuity rules for every new session in this folder

When the user says "continue" / resumes work here:

1. **Assume this AGENTS.md + `docs/` are ground truth.**
2. Restate locked decisions briefly only if the user seems lost — do not re-litigate them.
3. Honor every LOCKED item. Flag any request that would break one.
4. Ship engineering; the owner owns product-source and vendor decisions called out as locked.
5. **Never edit this file or `CLAUDE.md`.** Append to `AGENTS_LOG.md` (decisions, work, new gotchas, gate runs). `STATE.md`, `POSSIBLE.md` and `IMPOSSIBLE.md` are agent-writable under `CLAUDE.md` §8. Never delete history silently.
6. Before major architecture changes, update `docs/MACUPDATER-BREAKDOWN.md` (or successor arch doc) with a superseding note, never a silent rewrite, and log a `DECISION` entry.

Resume = open an agent in the **Local path** above and say "continue". Pull first — the canonical remote is the source of truth; local clones are mirrors. Read `AGENTS.md` → `CLAUDE.md` → `STATE.md`.
---

## Docs map (in-repo)

| Area | Files |
|---|---|
| **Ops / env** | Hardware/toolchain facts: this file §Verification gate + `docs/archive/AGENT_LOG.md` device section |
| **Architecture / contracts** | `docs/MACUPDATER-BREAKDOWN.md` (§3 combined design; evidence-annotated) |
| **Data / pipelines** | Source endpoints + schemas documented inside MACUPDATER-BREAKDOWN §1–2 |
| **Policy** | Locked decisions above; security floor; CLAUDE.md protocol |
| **Session files** | `STATE.md` (where we are now), `POSSIBLE.md` (proven recipes), `IMPOSSIBLE.md` (failed tasks to rerun) — rules in `CLAUDE.md` §8 |
| **History** | **`AGENTS_LOG.md`** (append-only, from 2026-12-22) · `docs/archive/AGENT_LOG.md` (earlier log, read-only) · `docs/archive/AGENTS-pre-recipe-2026-12-22.md` (this file before the recipe) · other superseded planning docs in `docs/archive/` |
| **Planning** | `~/dev/appupdater-strategy/` (separate planning workspace; filled by the strategy agent) |
| **Human status** | `README.md` |

Point at files that exist. A missing doc is a gap to flag, not a file to invent mid-task.

---

## Verification gate

The standing gate CLAUDE.md §6 requires. Copy-paste commands only. **All lines below have live evidence from the most recent session (2026-10-27 audit: every line re-run independently on main as-is — 227 tests / 20 suites green, swiftlint 0 error-severity hits, bundle assembled + strict-signed + plutil-OK + live launch clean-quit + 0 crash reports, refusals byte-identical, and the Sparkle EdDSA chain re-proven BOTH ways: recorded zip deterministic-signature match + verify exit=0, and today's rebuilt bundle fresh-signed verify exit=0 / tamper exit=1. Full verbatim log: docs/evidence/audit-2026-10-27.txt).**

```
swift build                                    # PROVEN exit=0 (close-out union)
swift test                                     # PROVEN 847 tests / 71 suites, exit=0 (2026-10-30 trust audit; earlier ×3 stability runs at 227/20)
                                               # PLUS: 2 CONCURRENT full swift test runs both green, 0 failures (flake-proof protocol)
swiftlint lint                                 # PROVEN 0 error-severity hits (lint gate REAL: swiftlint 0.65.1, calibrated .swiftlint.yml)
Scripts/make-app.sh release                    # PROVEN "Assembled: build/AppUpdater.app"
codesign -v --strict build/AppUpdater.app      # PROVEN OK (adhoc)
plutil -lint build/AppUpdater.app/Contents/Info.plist   # PROVEN OK
launch: open build/AppUpdater.app && pgrep -fl 'AppUpdater$'   # PROVEN launch observed; FIRST-EVER schedule fire honest: schedule.json written with lastFireWasCatchUp=false, lastFireAt set, appsChecked=82; clean quit; 0 crash reports
swift run appupdater-cli scan                  # PROVEN 82 apps inventoried from real /Applications (docs/evidence/phase4-scan.json)
swift run appupdater-cli check --apps MacUpdater,AdGuard,Chrome,Ghostty   # PROVEN honest verdicts (Ghostty=update 1.3.1, MacUpdater=current, Chrome=current via the new cask alias table, AdGuard=unknown honest pkg-cask refusal) (docs/evidence/phase4-check.json)
swift run appupdater-cli install --apps Ghostty --out docs/evidence/phase4-installplan.json   # PROVEN real 9-step dmg plan, applied:false (dry-run)
swift run appupdater-cli install --apps MacUpdater --apply   # PROVEN honest refusal exit=3 (verdict 'current'); --apps DoesNotExist123 --apply → exit=2; refusal runs write no output file — exit precedes any artifact by design
Scripts/make-app.sh release (Phase 5)          # PROVEN Sparkle.framework embedded + rpath + SUFeedURL/SUPublicEDKey/SUEnableAutomaticChecks=false; app+framework strict-sign valid; live launch with Sparkle engine: no crash, clean quit
sign_update --verify (Phase 5)                 # PROVEN exit=0 on the signed artifact (docs/evidence/phase5-sparkle-verify.txt); tampered signature → exit 1; generate_appcast independently derived the SAME signature (docs/evidence/phase5-appcast.xml)
```

- swiftlint IS NOW INSTALLED and calibrated (`.swiftlint.yml`): style = warnings; the ERROR column is force_cast / force_try / force_unwrapping — **0 errors proven**. The old "not installed" debt line is retired.
- `install --apply` on a REAL app with an accepted plan is the owner-run destructive boundary: the autonomous gate proves refusal paths + dry-run only; full apply execution is proven in hermetic real-disk fixture tests (`InstallCoordinatorTests`, temp workspaces, never /Applications, user's real Trash never touched).
- A change is done when every line of this gate has evidence from this session. Anything skipped is **unverified**.

---

## Gotcha ledger (read before touching the matching area)

Snapshot frozen 2026-12-22. **Newer gotchas are `GOTCHA` entries in `AGENTS_LOG.md` — read both.**

```
- **A verified update can read back as the OLD version (2026-10-30, first real owner-directed apply)** — cmux v0.65.2.2's dmg ships an Info.plist still declaring 0.65.2 (build 113); the swap was real (main binary sha changed) but post-scan reads 0.65.2, so every later check re-offers 0.65.2.2. The post-scan receipt now says so (`InstallCoordinator.versionShortfallNote`); it never implies the claim was reached. Re-offer suppression is an OPEN owner decision (see open items).
- **Casks spell the release channel inside a version component (2026-10-30)** — Warp's cask `0.2026.10.21.08.25.stable_02` is the SAME release as Info.plist `0.2026.10.21.08.25.02`; compared raw it was a false "update". `CaskVersion.split` strips ONLY the `stable` label (`stable_NN`/`stable-NN`/`stableNN` → `NN`); prerelease labels (beta/rc/nightly) are never touched. Verify every live "update" against the installed plist + cask JSON before trusting it.
- **Semver `+metadata` made installed versions unparseable → every claim "newer" (2026-10-30)** — `AppVersion` returned nil components for `1.1.10+8` ("+" is not a component byte), and `isUpdateAvailable` treats an unparseable installed version as "none installed". `+…` is now stripped before parsing (semver §10). Any comparator change: test the INSTALLED side's odd shapes, not only the claim side.
- **Same `.app` name ≠ same app: casks' own `quit` bundle ids are evidence (2026-10-30)** — `telegram` (quits `ru.keepcoder.Telegram`) matched an installed `Telegram.app` that is Telegram Desktop (`com.tdesktop.Telegram`). `CaskMatching.bundleIdentifiersContradict` rejects a cask whose declared ids share no vendor prefix with the installed id; casks declaring none are unaffected.
- **SwiftUI `Window` scene min smaller than the view's min = clipped content (2026-10-30)** — scene `.frame(minWidth: 640)` + `.defaultSize(820)` let the window sit below the view's 940pt minimum; SwiftUI centered the wider content and cut BOTH edges. Keep ONE minimum (in the view) + `.windowResizability(.contentMinSize)`.
- **Subagents can no-op or delete tests to go green (2026-10-30)** — lane C's subagent produced nothing usable; lane D's deleted 8 behavior tests. Review every lane diff for removed `@Test`s (`git diff main -- Tests | grep '^-.*@Test'`) before merging.
- **Plan/execute divergence: one resolver per decision (2026-10-30)** — the planner and the downloader each derived the artifact kind independently; a planner-only fix (`ec1e7ef`, Warp query-hint URLs) made dry-runs green while real installs still refused. Any rule the plan depends on must be the SAME function at execution (`InstallPlanner.kind(from:)` is now shared). A dry-run proves the PLAN, never the apply path — gate both.
- **URLSession follows https→http redirects silently (2026-10-30)** — checking `url.scheme` on the initial request is NOT an HTTPS-only floor. Use a per-task `URLSessionTaskDelegate` (`bytes(for:delegate:)`) returning nil for non-https hops, plus a final `HTTPURLResponse.url` scheme check. Stub redirects in tests via `client.urlProtocol(_:wasRedirectedTo:redirectResponse:)` (see `DLStubURLProtocol.redirect`).
- **Finder-launched apps get launchd's minimal PATH (2026-10-30)** — `/usr/bin:/bin:/usr/sbin:/sbin`; `/usr/bin/env brew` exits 127 there even when brew is installed, while the same code is green from a terminal/CLI. Child processes that resolve tools via PATH must append the tool's standard prefixes (`BrewProcessRunner.environmentWithBrewPath`).
- **Subagent audit reports can be fabricated (2026-10-30)** — Explore subagents asked to audit this repo returned non-existent paths (`Seams/SeamRouter.swift`, `AppStateTests.swift`), invented grep output, and contradicted the code (claimed SecInspector unwired; it is wired). Treat subagent findings as leads only; confirm every claim with a first-hand grep/run before acting or reporting.
- **"Sourcery" is a NAME COLLISION — this project means Sourcery AI (2026-10-27)** — the brew formula `sourcery` (Krzysztof Zabłocki's Swift code-generation tool) is NOT what the owner asked for: the owner's tool is **Sourcery AI**, the code-security/review SaaS, integrated via its MCP server (`sourcery_list_findings` / `sourcery_security_snapshot` / SAST-IaC-secrets-dependency findings). The wrong tool was installed 2026-10-26 (config + empty templates dir committed), caught and removed 2026-10-27 (owner uninstalled the brew binary; `.sourcery.yml` + `Scripts/SourceryTemplates/` deleted). Never `brew install sourcery` in this repo; the MCP tools are the integration surface. Evidence: `docs/RELEASE-PLUMBING.md §4` correction block.
- **CircleCI macOS: resource-class names move fast (2026-10-27)** — `macos.m1.medium(.gen1)` classes hit END OF LIFE 2026-02-16, Intel classes were removed mid-2024, and current macOS classes are BARE names without the `macos.` prefix (`m4pro.medium`, `m4pro.large`); `macos.m4pro.medium` is itself invalid. The scheduler's 0s rejection says "…not available for your project… if the pricing plan does not support macos use" — GENERIC BOILERPLATE that misleads toward plan debugging while the real cause is a retired class name. Hosted Xcode pins also age: 16.4.0 ships Swift tools 6.1, which fails Package.swift's `swift-tools-version:6.3.0` — pin `xcode: 27.2.0` (Swift 6.4.2, macOS 26.6.2, classes m4pro.medium/large). Also: `circleci run trigger` is NOT supported for GitHub-App projects (UI/trigger-event runs only). Evidence: runs #1–#6 verbatim messages in docs/evidence/audit-2026-10-27.txt; first green = "Test run with 227 tests in 20 suites passed" on commit `1bab61b`.
- **Sparkle 2 integration facts (Phase 5)** — (1) `SPUUpdater.checkForUpdates()` is NILARY in the Swift 2.x bindings — the ObjC-style `checkForUpdates(nil)` fails to compile ("argument passed to call that takes no arguments"). (2) SwiftPM-linked `Sparkle.framework` binaries carry NO usable `@executable_path` rpath: `make-app.sh` must `install_name_tool -add_rpath @executable_path/../Frameworks` BEFORE signing (adding an rpath invalidates an existing signature). (3) The first keychain-backed `sign_update` blocks on a SecurityAgent prompt — headless runs hang until "Always Allow" is clicked (or the pipeline switches to `--ed-key-file` with a protected key file outside the repo). Evidence: Phase 5 close, `Scripts/make-app.sh`, `docs/RELEASE-PLUMBING.md §1b`.
- **Async-stream snapshot tests: "side effect happened" ≠ "snapshot arrived"** — `waitUntil(fireCount == N)` proves the fire SEAM returned, but the post-fire snapshot is emitted to the AsyncStream and consumed by a SEPARATE collector task; reading `collector.states.last` immediately wins that race under parallel-suite CPU load (observed once in the wild: `normalTickFireRecordsListAndCount` read the stale policy-load snapshot — `lastFireAt = epoch−1min`, nil count/catchUp — and failed; passed on rerun + isolated). Fix: wait for the SNAPSHOT ARRIVAL (`waitUntil(run.collector.states.count >= N)`) before any read — the pattern `snapshotsYieldInitialAndPostFire` already used. Applied to all 7 read-sites in `ScheduleEngineTests.swift`; proven ×3 back-to-back + 2 concurrent full runs green. Evidence: close-out 2026-10-26.
- **Shared fixed temp roots in test suites = cross-process fixture collision (the Phase-4 flake)** — suites whose `init()` wipes a hardcoded `temporaryDirectory/appupdater-<name>` delete ANOTHER concurrent `swift test` runner's fixtures mid-flight (`hdiutil attach failed`, `bundle.zip: No such file`); passes in isolation, fails only under parallel runners. Root-cause evidence: overlap observed during 4-lane fan-out (`ps` samples in listvm's gate). Fix: make the suite root name unique per PROCESS (`private static let …appendingPathComponent("appupdater-<name>-\(UUID().uuidString)")` — static = computed once per process, per-test wipe semantics kept), then prove with `swift test` ×3 back-to-back AND two concurrent full runs, all green. Never name a wiped test root a constant. Evidence: Phase 4 reconciliation, `DeployTests`/`IntegrationTests`/`InstallCoordinatorTests`/`RuleStoreTests`.
- **`OSLogMessage` `'+'` interpolation-concatenation forbidden** — appending two message literals with `+` fails to compile on this SDK (OSLogMessage is not `String` Combineable). Fix: single literal, or two log calls / string building outside the logger macro. Evidence: Phase 4 rules lane (`RuleStore.swift` logging).
- **`FileHandle.write` needs the `contents:` label on this SDK** — `handle.write(data)` is rejected; write as `handle.write(contentsOf: data)`. Evidence: Phase 4 rules lane (atomic save).
- **`replaceItemAt` has no `originalItemURL` parameter on this SDK** — the API surface is smaller than older docs suggest; stage-then-swap with `FileManager.replaceItemAt(_:)`/`moveItem` without the original-item argument. Evidence: Phase 4 rules lane (rules.json atomic save).
- **`FileManager.trashItem` takes an `NSURL?` inout on this SDK** — `URL?` fails with "cannot convert value of type 'URL?' to expected argument type 'NSURL?'". Fix: `var destination: NSURL?` then `(destination as URL?)?.path`. Evidence: Phase 3 close, `InstallCoordinator.trashDisposition`.
- **Binary HTTP fixtures need a Data-native URLProtocol** — String-based stubs (like IntegrationTests') round-trip arbitrary bytes through UTF-8 and silently corrupt dmg payloads; anything binary must stub `Data` bodies + Content-Length directly. Evidence-by-design: `ApplyStubURLProtocol` in `InstallCoordinatorTests.swift` (Phase 3 close).
- **Ternary loses contextual `@MainActor @Sendable` in Swift 6.4** — `let f: T = cond ? closureA : closureB` fails with "converting non-Sendable function value". Fix: declare the constant, assign by explicit branches so each literal gets the declared type. Evidence: `fakeTerminator` in `InstallCoordinatorTests.swift` (Phase 3 close).
- **SwiftPM error output on Xcode 27-beta** — the real diagnostic hides under a giant "Failed frontend command" echo; `tail`/pipe truncation loses it. Symptom: build "fails" with no visible error line, repeated confusion. Fix: `swift build > log 2>&1; grep "error:" log`. Evidence: Phase 1 debugging round-trip.
- **XCTest discovery broken on this toolchain** — Xcode 27.0 beta / Swift 6.4: `swift test` logs "Test Suite passed" with **0 tests collected**; exit code lies green. Symptom: silent gap in coverage. Fix: write tests with Swift Testing (`import Testing`, `@Test`, `#expect`) and require a nonzero test count in gate output; also note Swift Testing does not re-export Foundation (tests need their own `import Foundation`). Evidence: `/tmp`-captured logs Phase 1; `Tests/AppUpdaterCoreTests/ScaffoldSanityTests.swift`.
- **Cross-surface edits in the app shell** — `AppUpdaterApp.swift` (scenes) and view/state files drift silently: removing `AppState.requestMainWindow()` while the scene still called it produced a misleading key-path error (`has no dynamic member … using key path`), NOT a "missing function" error. Fix: after changing AppState's surface, grep the app target for stale call sites; prefer `@Environment(\.openWindow)` + `openWindow(id:)` over any notification relay for menu-bar → main-window opening (macOS 15). Evidence: `Sources/AppUpdaterApp/AppUpdaterApp.swift`.
- **URLProtocol stub API shrunk in macOS 27 SDK** — `URLProtocol:didCompleteWith:` no longer ships; stub completion must use `client?.urlProtocolDidFinishLoading(self)`. Symptom: ported stub boilerplate fails/warns oddly in tests. Fix: finish with `urlProtocolDidFinishLoading`. Evidence: `Tests/AppUpdaterCoreTests/MASSourceTests.swift` (lane mas, commit `79389fb`).
- **`ditto` has no listing verb** — `ditto -l` does not exist on any macOS (man page itself prescribes `unzip -l <archive>` for PKZip listing). Fix: create/extract with ditto, LIST with `/usr/bin/unzip -l`. Evidence: lane backup `35b3f5f` (Backup.swift, verified live).
- **CryptoKit alias gap on this SDK** — `CryptoKit.Insecure.SHA256` does not resolve under Xcode 27-beta ('SHA256' is not a member type of enum 'CryptoKit.Insecure'); use top-level `SHA256` (same hash; the alias is gone/deprecated). Evidence: lane download `8813768` (Checksum.swift, probed standalone).
- **URLProtocol stubs need a no-op `stopLoading()` override** — custom URLProtocol classes without `override func stopLoading() {}` crash test teardown (`*** -stopLoading only defined for abstract class`, signal 6, whole run dies). Symptom: tests green, then CFNetwork teardown kills the runner. Fix: implement the empty override in every stub. Evidence: lane cask commit `a350fde`, `CaskSourceTests.swift`.
- **Swift 6.4 nitpicks** — public inits can't default-reference internal static members (add a second convenience init); static members referenced from instance context need explicit `Self.`; `Unicode.Scalar` has no `isLetter` (use `CharacterSet.alphanumerics`). Evidence: lane cask `a350fde`.
- **SPM scratch path quirk on this machine** — Xcode-beta toolchain writes intermediates to `.build/out/*` but final products remain at the standard `.build/<config>/AppUpdaterApp`; `Scripts/make-app.sh` relies on the standard path. If a future Xcode drop moves products, make-app.sh is the first thing to check. Evidence: Phase 1 assembly.
```

---

## Current open items

Moved 2026-12-22: the full list (verbatim) is `AGENTS_LOG.md` #2; the items still open are tracked in `STATE.md`.
---

## First response pattern when user continues

1. Confirm the **Name**, the LOCKED decisions in one short pass, and the current phase.
2. Read `STATE.md`, point to its open items and ship work — no product lectures.
3. Proceed engineering; owner owns the decisions marked locked.
