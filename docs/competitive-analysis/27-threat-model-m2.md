# 27 — Threat Model: M2 Security & Reliability (T9, T10, T12, T18)

**Status:** reviewed before implementation (CLAUDE.md §7 standing rule).
**Scope:** code-signature/team-ID verification (T9), Sparkle EdDSA + SHA-256
verification (T10), auto-apply gate hardening (T12), privileged helper
executable (T18). No competitor security model was copied; every control below
is derived from Apple platform primitives and this repository's locked
security floor (AGENTS.md decision 6).

## 1. Assets

| Asset | Why it matters |
|---|---|
| Installed app bundles in `/Applications` and user scan roots | Replacing one with attacker bytes is arbitrary code execution as the user. |
| Downloaded update artifacts (dmg/zip/pkg) | Untrusted network bytes until verified. |
| Sparkle Ed25519 public key (`SUPublicEDKey`) and signature (`sparkle:edSignature`) | The only authenticity proof for Sparkle-only feeds (no SHA-256). |
| Code-signing identity (team ID, designated requirement) | Binds an update to the same vendor as the installed app. |
| Auto-apply consent state (`auto_apply_settings.json`) | Turns background replacement on; must fail closed. |
| Privileged helper (future) | Root operations; must never be reachable without explicit user approval. |

## 2. Actors and trust boundaries

- **Remote source / MITM:** controls HTTP responses, appcast XML, cask JSON,
  GitHub release JSON, Electron yml. Untrusted.
- **Malicious or compromised vendor:** can publish a signed update for its own
  app; cannot be distinguished from a legitimate vendor update except by
  signature identity matching the installed app.
- **Local unprivileged process:** can race staging directories, replace files
  in user-writable temp paths, or invoke the CLI. Untrusted for integrity.
- **User:** the only principal allowed to grant auto-apply consent or run
  privileged installs.
- **Trust boundary crossings:** network → downloader; downloader → deploy;
  deploy → swap; settings file → gate; helper client → helper daemon.

## 3. Threats and controls

### T9 — Code-signature / team-ID verification

| Threat | Control | Residual risk |
|---|---|---|
| Attacker serves a validly signed app from a different vendor (same bundle ID) | Before any rename, probe installed and staged bundles with `SecStaticCode`; require staged team ID == installed team ID and a valid signature. Mismatch aborts before touching disk. | Apps signed with a different team ID legitimately (vendor transfer) are refused; owner must reinstall manually. Documented. |
| Tampered staged bundle (modified Info.plist/binary after signing) | `SecStaticCodeCheckValidity` on the staged bundle; failure refuses swap. | Ad-hoc signatures cover only the cdhash; any modification invalidates them and is refused. |
| Unsigned installed app replaced by attacker-signed app | If installed has no team ID, staged must also have no team ID; a signed staged app is refused as an identity change. | Unsigned→unsigned replacement cannot be cryptographically authenticated; receipt records `unsigned` honestly. |
| TOCTOU between verification and rename | Verify immediately before the move-aside step, on the same staged path; staging directory is per-apply and cleaned. | A local attacker with write access to the staging directory could race; staging is under the user's Application Support with user-only permissions. |
| Requirement drift | Compare team ID and (when both are non-ad-hoc) designated requirement strings; mismatch refuses. | Some vendors change requirements across major versions; refusal is safe and explicit. |

### T10 — Sparkle EdDSA + SHA-256

| Threat | Control | Residual risk |
|---|---|---|
| Forged Sparkle appcast item pointing at attacker artifact | Verify Ed25519 signature over the full downloaded artifact using the app's `SUPublicEDKey` (captured from Info.plist at scan time). Invalid/missing key or signature refuses install. | If the app ships no `SUPublicEDKey`, Sparkle updates are not installable (honest refusal). |
| Tampered artifact after download | Signature verified over the staged file bytes after download; mismatch deletes the staged file and aborts. | None beyond Ed25519 security. |
| SHA-256 absent on Sparkle feeds | EdDSA is the authenticity proof; planner allows EdDSA-only plans with an explicit warning. If both SHA-256 and EdDSA are absent, refuse (`sha256Missing`). | EdDSA-only plans do not have a second digest; receipt records EdDSA verified. |
| Signature/key parsing confusion | Strict base64 decode; 32-byte public key; 64-byte signature; reject whitespace/garbage. | None. |
| Downgrade/replay of an old signed artifact | Version oracle still requires strictly greater version; signature only proves authenticity, not freshness. | A signed older artifact cannot pass the oracle gate. |

### T12 — Auto-apply gate hardening

| Threat | Control | Residual risk |
|---|---|---|
| Auto-apply enabled by default or by malformed settings | Both global and per-app switches default OFF; decode failure falls back to OFF; gate fails closed on missing seams. | None. |
| Auto-apply installs a non-user-space or unverifiable artifact | Gate requires resolved claim, verdict `update`, HTTPS URL, `InstallPlanner.kind(from:)` in {dmg, zip}, non-empty SHA-256 or EdDSA proof, no installer-bundle name, not MAS, not ignored, not running, battery/offline policy respected. | Query-hint URLs are classified by the same resolver as the planner. |
| Gate/executor divergence | Gate calls `InstallPlanner.kind(from:)` (one resolver); coordinator re-verifies download hash/signature. | None known. |
| Consent change race | Settings store re-read per decision; UI writes atomically. | A user toggling consent during a run may affect the next app; acceptable. |

### T18 — Privileged helper (future executable)

| Threat | Control | Residual risk |
|---|---|---|
| Unprivileged caller invokes root install | Helper requires SMAppService registration, validates client code signature/team ID, and only accepts a fixed allowlisted operation (staged pkg install) with explicit user approval. | Not implemented in this milestone; helper remains dormant and PKG stays staged-owner-command. |
| Helper binary tampering | Helper is signed with the app; activation gate checks signature/certificate before registration. | Ad-hoc distribution cannot use SMAppService privileged helper; documented. |

## 4. Review conclusion

Controls are fail-closed, use Apple platform primitives (`SecStaticCode`,
`CryptoKit.Curve25519`), and preserve the locked security floor. No control
requires copying competitor code or weakening existing refusals. T9/T10/T12
may proceed; T18 remains staged-only until a Developer ID decision exists.
