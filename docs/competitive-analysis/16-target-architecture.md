# 16 — Target Architecture (Phase 13)

**Scope:** Recommended target architecture for AppUpdater to close gaps, enforce the security floor, and reach competitor parity while preserving its differentiators.
**Evidence:** E-011, E-013–E-020, E-028, E-038; locked decisions in AGENTS.md

## 1. Design principles

1. **Explicit outcomes over silent nil.** Every source returns a typed `SourceOutcome`: `.claim(UpdateInfo)`, `.current(installedVersion, sourceVersion)`, `.unsupported(reason)`, `.failed(CheckSourceFailure)`. The engine aggregates; verdicts are derived, never guessed.
2. **Identity-first matching.** Match by bundle ID (exact), team ID, then artifact/homepage evidence; name-only matches require contradiction checks and are marked lower confidence.
3. **Vendor-aware version normalization.** A `VersionScheme` adapter per source/vendor; short version and build compared separately; build as tiebreaker.
4. **Verification pipeline before swap.** HTTPS-only → SHA-256 → EdDSA (Sparkle) → code-signature/team-ID match → atomic swap → post-scan read-back.
5. **Deadline-driven checking.** Per-source timeout + overall check deadline + cancellation; partial results surfaced with per-source status.
6. **Consent boundary enforced in UI and gate.** Global master OFF + per-app opt-in OFF; gate re-validates every precondition at execution; receipts verbatim.
7. **Row identity = path + bundle ID.** Rules, ignores, install requests, and selection keyed by stable row ID; duplicate bundle IDs handled independently.
8. **Core stays dependency-free.** New capabilities live in Core; App/CLI are thin shells; Sparkle remains self-update only.

## 2. Module changes

### 2.1 Scan
- Fix MAS receipt path (`Contents/_MASReceipt/receipt`, legacy fallback).
- Capture `signatureTeamID`, designated requirement, architecture(s), and bundle path ID.
- Default roots: `/Applications` + `~/Applications` + configured custom locations; classify system apps (exclude from updatable list or mark system).
- Add recursive discovery option; dedupe by path; keep duplicates as separate rows.
- Persist last scan snapshot for fast startup/offline display.
- Extend `FeedDerivation`: Sparkle.framework embedded feeds, known-feed table (e.g., Grammarly), binary string scan for appcast URLs (bounded, read-only), Electron `app-update.yml` variants.

### 2.2 Sources
- **MASSource:** runs once receipt detection fixed; iTunes lookup with storefront; returns current/update/unknown explicitly.
- **CaskIndexSource/CaskSource:** parse object-form targets and `installer` artifacts; exact bundle-ID match when declared; team-ID/homepage evidence for name-only; vendor adapters (Brave, Parallels); never let a lower-version cask suppress a higher-version higher-trust source without contradiction.
- **SparkleSource:** return newest admissible item regardless of comparison; channel selection preserved; EdDSA signature metadata carried into `UpdateInfo`; build-only updates handled by oracle.
- **GithubSource:** harvest repo from Sparkle feed, Info.plist, app-update.yml, and bounded binary strings; support releases/latest + tags; rate-limit aware.
- **ElectronSource:** try `latest-mac.yml`, `latest-mac-arm64.yml`, `latest-mac-universal.yml`, `RELEASES.json`; on 404/unreachable, return `.current` attribution if version metadata available, else `.failed(reason)`; never silent nil.
- **Vendor API source (new):** optional adapters for known vendors (Ghostty, T3 Code, ego lite) — serverless, HTTPS-only.
- **ManualSourceResolver:** unchanged semantics (pin exclusive, no fallback).

### 2.3 Versioning
- `VersionClaim` with `shortVersion`, `buildVersion`, `channel`, `scheme`, `raw`.
- `VersionOracle` compares short first, build tiebreak; demo/trial policy explicit; numeric prerelease semantics.
- Vendor adapters: Brave (Chromium prefix), Parallels (hyphen build), Warp stable, 1Password nightly, Signal beta, T3 nightly.
- Property-based tests over real-world version corpus.

### 2.4 Engine
- `CheckCoordinator` with per-source timeout (e.g., 15 s connect / 20 s total) and overall deadline (e.g., 60 s cold, 30 s warm); cancellation; partial results.
- Cache-first: cask index conditional GET with short revalidation; stale-while-revalidate; per-source status in `UpdateCheck`.
- Proxy session injected into every source.
- Verdict derivation: any claim > installed → update; all sources current/unsupported → current; any failure with no claim → unknown with failure detail; never "unknown" when a source reports current.

### 2.5 Installer
- `ArtifactVerifier`: SHA-256 required; EdDSA verify for Sparkle (appcast `sparkle:edSignature` + `SUPublicEDKey`); code-signature/team-ID match against installed app (SecStaticCode); refuse on mismatch with explicit reason.
- `InstallPlanner`: `canUpdateInApp` derived from plan feasibility (sha256/EdDSA/kind/privilege); UI uses same function.
- `InstallCoordinator`: relaunch option; restore/rollback from backup; receipts include verification facts; post-scan shortfall note.
- Auto-apply: gate re-validates global+per-app opt-in, sha256, URL kind via shared `InstallPlanner.kind(from:)`, user-space only, battery/offline/running-app gates; UI settings + receipt view.
- Privileged helper: add executable target + SMAppService wiring per threat-model doc; keep PKG/privileged staged-only for auto-apply.

### 2.6 UI
- Honesty pass: remove internal doc references; fix "all up to date" vs "not checked"; settings copy matches behavior.
- Menu bar: count badge + pending-apps submenu; remove duplicate Quit; Settings opens settings sheet.
- Main window: per-row source attribution + installability-aware Update button (disabled with reason when not installable); Update All confirmation; source-freshness footer; Packages tab; layout modes; keyboard nav/context menus; icon cache.
- Settings: auto-apply (global + per-app + receipts), schedule depth (offline deferral, active window), locations, proxy, rules, brew pins, helper status, channels, paid-upgrade policy.
- Detail: release notes webview, architecture badge, migration assistant entry, security panel (existing), backup/restore.
- Localization via String Catalog.

### 2.7 Observability
- Opt-in crash/install-failure reporter; diagnostics export; benchmark harness (CLI `--benchmark` + CI).

## 3. Target data flow

```mermaid
flowchart LR
  S[Scan roots] --> SC[Scanner + identity capture]
  SC --> INV[Inventory rows: path id, bundle id, team id, arch]
  INV --> CC[CheckCoordinator]
  CC --> MS[MAS]
  CC --> CK[Cask]
  CC --> SP[Sparkle]
  CC --> GH[GitHub]
  CC --> EL[Electron]
  CC --> VA[Vendor API]
  CC --> MP[Manual pin]
  MS & CK & SP & GH & EL & VA & MP --> OUT[SourceOutcome]
  OUT --> OR[VersionOracle + vendor adapters]
  OR --> V[Verdict: update/current/unknown + reasons]
  V --> UI[UI: list, detail, menu bar]
  V --> PL[InstallPlanner]
  PL --> VER[ArtifactVerifier: HTTPS, SHA-256, EdDSA, signature/team ID]
  VER --> IC[InstallCoordinator: backup, quit, swap, relaunch, post-scan]
  IC --> RC[Receipts + ledger]
```

## 4. Data model changes

| Type | Change |
|---|---|
| `InstalledApp` | Add `rowID` (path-based), `signatureTeamID`, `designatedRequirement`, `architectures`, `isSystemApp`, `receiptPath` |
| `UpdateInfo` | Add `scheme`, `shortVersion`, `buildVersion`, `edSignature`, `verificationFacts`, `installability` |
| `UpdateCheck` | Add `sourceOutcomes: [SourceOutcome]`, `partial: Bool`, `deadlineExceeded: Bool` |
| `SourceOutcome` | New enum: claim/current/unsupported/failed with reason |
| `InstallPlan` | Add `verificationRequirements`, `relaunchAfterInstall`, `restorePoint` |
| `AutoApplySettings` | Add `lastAutoApplyReceipt`, per-app opt-in map (exists), UI binding |
| `SchedulePolicy` | Surface `deferWhenOffline`, `activeWindowStartMinute/EndMinute` in UI |

## 5. Security architecture target

| Layer | Control |
|---|---|
| Transport | HTTPS-only incl. redirects; proxy applied to all sources |
| Integrity | SHA-256 required; EdDSA for Sparkle; reject on mismatch |
| Authenticity | Code-signature/team-ID match against installed app; designated requirement check |
| Privilege | SMAppService helper with signature/certificate activation gate; no AuthorizationExecuteWithPrivileges |
| Consent | Global + per-app auto-apply opt-in default OFF; gate re-validation; receipts |
| Supply chain | Signed rule packs; manual pins owner-attested; no silent fallback |
| Self-update | Sparkle 2.10.1 EdDSA |

## 6. Migration plan

1. **Phase A (correctness + security):** CR-01…CR-06, CR-07…CR-14, CR-15/16, CR-17; regression tests.
2. **Phase B (UI honesty + wiring):** U-01…U-10, auto-apply UI, schedule depth, menu bar badge/submenu, installability-aware buttons, Update All confirmation, relaunch.
3. **Phase C (parity):** ~/Applications default, Packages tab, non-app software, source-freshness footer, layout modes, filters/tags/ignores, release notes, migration assistant, paid-upgrade policy, channel override, localization, crash reporting, helper executable.
4. **Phase D (differentiation):** vendor API adapters, benchmark harness, diagnostics export, MAS force-update UI, rollback UI.

## 7. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Signature verification breaks legitimate updates (ad-hoc/vendor-signed apps) | Match installed app's team ID/designated requirement; allow explicit owner override with receipt; test fixtures for signed/unsigned/ad-hoc |
| EdDSA verification rejects feeds without signatures | Only enforce when appcast provides signature; otherwise mark unverified and require owner confirmation |
| Timeout changes break tests | Stub URLProtocol with controllable delays; deterministic deadlines |
| Cask matching stricter → more unknowns | Fallback evidence chain + explicit unsupported reasons; golden inventory tests |
| UI sprint scope creep | View-layer only for Phase B; no consent/security model changes |
| Helper executable scope | Follow threat-model doc; keep staged-only for PKG/privileged |

## 8. Confidence

- VERIFIED: current architecture and gaps (E-011, E-019, E-038).
- DESIGN: target architecture is a recommendation, not implemented.
- UNKNOWN: effort estimates and vendor API availability.
