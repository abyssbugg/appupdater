# 07 — Download Management Analysis (Phase 6)

**Scope:** How each product downloads update artifacts: transport security, integrity verification, caching, resumability, progress, concurrency, and failure handling.
**Evidence:** E-003, E-004, E-007, E-008, E-011, E-019, E-020, E-035, E-038
**Constraint:** No downloads were initiated during this analysis. All runtime download behavior is UNTESTED; findings are from source review and bundled documentation.

## 1. AppUpdater download pipeline (source review)

| Stage | Implementation | Notes |
|---|---|---|
| URL resolution | `InstallPlanner` derives artifact kind and URL from source claim; `InstallPlanner.kind(from:)` shared with downloader (fix for plan/execute divergence, gotcha ledger) | Query-hint URLs handled in planner |
| Transport | `URLSession` with per-task `URLSessionTaskDelegate` rejecting non-HTTPS redirects; final `HTTPURLResponse.url` scheme check | HTTPS-only floor enforced across redirects (gotcha ledger) |
| Integrity | SHA-256 required (`sha256Hex`); `Checksum.swift` uses top-level `SHA256` (CryptoKit alias gap) | **EdDSA verification NOT active** — `Download.swift` explicitly documents it; SparkleSource sets `sha256Hex = nil` → `InstallPlanner` throws `sha256Missing` |
| Sparkle artifacts | Detect-only: Sparkle updates cannot be installed in-app because no SHA-256 is available and EdDSA verify is unimplemented | `canUpdateInApp = updateAvailable && !isMacAppStore` ignores sha256/kind → UI offers Update…/Update All that fail at planning |
| Caching | No artifact cache observed; cask index cache only (`CaskIndexStore`) | Re-downloads on retry (INFERRED) |
| Resumability | Not observed in source | UNTESTED |
| Progress | Download progress surfaced to UI (INFERRED from AppState+Install) | Not measured |
| Concurrency | Single install at a time (INFERRED from coordinator) | Not measured |
| Proxy | `SparkleSource`/`ElectronSource` constructed without proxy session (E-019) | Proxy not applied to all sources |
| Timeouts | `CaskIndexStore`: 15 s connect / 300 s resource; Sparkle default ephemeral 60 s; no overall check timeout (E-020) | Check can stall ~65 s+ |

## 2. Competitor download behavior

### Updatest 3.1.3
- Entitlement `com.apple.security.automation.apple-events`; `NSAppleEventsUsageDescription`: "permission to open/close Terminal windows after running Homebrew commands" (E-003).
- This implies Updatest executes **Homebrew** for cask/formula updates (download + install delegated to `brew`), not its own downloader for those sources. Sparkle/Electron/GitHub/App Store sources likely use native download or vendor mechanisms (INFERRED).
- `Cache.db` stores network responses (GitHub API/releases, Electron `latest-mac.yml`/`RELEASES.json`, Sparkle appcasts, iTunes lookup, `downloads.updatest.network` appcast, MacUpdater feed) — metadata cache, not artifact cache (E-024).
- `brew_api_cache.json` ~20 MB + ETag; `github_etag_cache.json`; `updatest_network_cache.json` (11 bundle IDs) (E-005).
- No helper tool or daemon in bundle (E-003, E-031) → privileged installs via Homebrew/sudo prompts or vendor installers (INFERRED).
- No published download-security documentation beyond "how it works" page (E-008).

### MacUpdater 3.5.0
- Bundled privileged helper `com.corecode.MacUpdaterPrivilegedInstallHelperTool2` + LaunchDaemon plist + `SMPrivilegedExecutables` (E-004); **not installed on this Mac** (E-031) — helper installs on demand (INFERRED).
- Bundled `macupdater_install` standalone installer, `installHelperTool`, `macupdater_client` CLI (E-004, E-026).
- `dsa_pub.pem` bundled → DSA signature verification for its own feed/updates (E-004); Info.plist has `SUPublicEDKey` + `SUPublicDSAKeyFile` (E-004).
- Bundled docs describe backups and helper/FDA requirements (E-007); discontinued 2026-01-01, DB server until 2026-12-31 (E-035).
- Download transport/integrity details not published in bundled docs; UNKNOWN.

## 3. Security comparison

| Control | AppUpdater | Updatest | MacUpdater |
|---|---|---|---|
| HTTPS-only incl. redirects | Yes (per-task delegate + final URL check) | Not documented; `NSAllowsArbitraryLoads` true (ATS disabled) | Not documented |
| SHA-256 verification | Yes, required for install; missing → refuse | Delegated to Homebrew/vendor (INFERRED) | Unknown |
| EdDSA verification | **Not implemented** (Sparkle detect-only) | Sparkle self-update only (INFERRED) | DSA/EdDSA keys bundled; self-update only (INFERRED) |
| Code-signature/team-ID check of downloaded app | **None** — no `SecStaticCode`/`codesign` in Installer/Engine/Scan; scanner leaves `signatureTeamID` nil; JMSU only checks CFBundleIdentifier; Deploy's "authenticity confirmed at mount time" is only `hdiutil attach` success (E-019) | Unknown | Unknown |
| Privileged path | Phase 2 not implemented; root ops only via SMAppService-style daemon per locked decision 6 | Homebrew/sudo (INFERRED) | SMAppService helper + LaunchDaemon |
| ATS | Default (HTTPS enforced) | `NSAllowsArbitraryLoads` true | Not inspected |

**Key risk:** AppUpdater's security floor (locked decision 6) requires SHA-256 or EdDSA-signed artifact verification before replace. SHA-256 is enforced, but EdDSA is not, and there is no code-signature check binding the downloaded app to the installed app's team ID. A compromised cask/GitHub/Electron source serving a SHA-256-matching but different-signed app would pass. This is a P0/P1 security gap relative to the stated floor.

## 4. Findings

| ID | Severity | Finding |
|---|---|---|
| D-01 | P0 | EdDSA verification not implemented; Sparkle updates detect-only; UI still offers install |
| D-02 | P0 | No code-signature/team-ID verification of downloaded artifacts; `signatureTeamID` never populated |
| D-03 | P1 | `canUpdateInApp` ignores sha256/kind → UI offers updates that fail at planning |
| D-04 | P1 | Proxy session not applied to Sparkle/Electron sources |
| D-05 | P1 | No overall check timeout; cask revalidation can stall 60–300 s |
| D-06 | P2 | No resumable downloads or artifact cache observed |
| D-07 | P2 | No download progress/throughput benchmarks (UNTESTED) |

## 5. Confidence and unknowns

- VERIFIED: AppUpdater source behavior (E-019), bundle metadata for competitors (E-003, E-004), storage contents (E-005, E-024).
- INFERRED: Updatest delegates cask/formula downloads to Homebrew; MacUpdater helper installs on demand.
- UNTESTED: all actual download, resume, integrity-failure, and proxy behaviors.
- UNKNOWN: Updatest/MacUpdater artifact verification details; MacUpdater download transport.
