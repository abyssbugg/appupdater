# 28 — Vendor API adapters + Updatest Network equivalent evaluation (T19)

**Date:** 2026-12-24
**Status:** implemented + tested (serverless adapters); crowd-network equivalent evaluated and deliberately not built.

## 1. What shipped

`Sources/AppUpdaterCore/UpdateSources/VendorAPI/VendorAPISource.swift` adds a
serverless vendor-API adapter for the vendor-API parity apps whose vendor
publishes the **app itself** as public GitHub Releases:

| App | Public repository | Channel policy | Matching |
|---|---|---|---|
| Ghostty | `ghostty-org/ghostty` | stable only | bundle id `com.mitchellh.ghostty` or name prefix `Ghostty` |
| T3 Code | `pingdotgg/t3code` | auto (nightly when installed version contains `nightly`, else stable) | bundle ids `com.t3code.*` / `com.pingdotgg.t3code` or name prefix `T3 Code` |

**ego lite is deliberately not a GitHub target.** Live verification showed
`citrolabs/ego-lite` releases (`v2.x`, `ego-browser-vX.zip`) are the
separately-versioned ego-browser Skill package, not the macOS app (the app is
`0.6.x`, bundle id `com.citrolabs.ego.lite`, and its `KSUpdateURL` points at
`https://update.citrolabs.ai/service/update2`, a custom JSON API with no
public schema). Querying that repo would have produced a false 2.3.0 update
over the installed 0.6.5.39 app, so the target was removed; the Homebrew cask
source remains ego lite's honest source.

Behavior:

- Queries the public GitHub Releases list (`/repos/{owner}/{repo}/releases?per_page=30`)
  over HTTPS with the same `HTTPSOnlyRedirectDelegate` floor as the other sources.
- Filters drafts and channel-inappropriate releases: stable targets skip
  prereleases/nightly tags; nightly targets require them; `auto` follows the
  installed version's channel.
- Selects the newest admissible release with the project's canonical
  `AppVersion` comparator (not string ordering).
- Picks a macOS asset (`dmg` preferred, then `zip`; arm64/aarch64 preferred when
  present) and exposes its HTTPS URL as `downloadURL`. No checksum is invented:
  GitHub's release-list API does not carry one, so `sha256Hex` stays nil and the
  existing installer verification floor still applies (an artifact without a
  SHA-256 or EdDSA proof is refused at download time).
- Parses an optional `Build: <number>` line from the release body into
  `newestBuild`; absent means nil, never synthesized.
- `sourceDetail` states `Vendor API (public GitHub Releases): owner/repo — channel …`
  and notes when no macOS asset exists in the release.
- Wired into both the app source roster (`AppState+GlueSupport.checkSources`)
  and the CLI roster (`appupdater-cli check`), after the existing GitHub source
  and before Electron. Unknown apps make zero requests.

Tests: `Tests/AppUpdaterCoreTests/VendorAPISourceTests.swift` — 7 tests
(Ghostty stable + build parse, T3 nightly selection, T3 stable skips nightly,
ego lite is not matched by the skill-package repo, unparseable `latest` tag is
skipped, unknown app makes no request, HTTP 500 throws honestly). All pass.
The source kind is `.vendor`, ranked above cask in `VersionOracle.sourcePrecedence`
so a first-party vendor claim is not suppressed by a stale cask entry (live
proof: T3 Code Nightly installed `0.1.18-nightly.20261223.6656` now resolves
`0.1.18-nightly.20261223.6701` from the vendor API while the cask still says
`20261221.6559`).

## 2. Updatest Network equivalent — evaluation

Updatest ships a crowd/network data layer (user-contributed version and
download intelligence). That data is proprietary and was **not** copied,
scraped, or reverse-engineered into this repository. The question evaluated
here is whether a serverless equivalent can deliver the same user outcome
without an owner-operated server or proprietary data.

### Options evaluated

1. **Build a crowd network (rejected).** Requires an owner-operated backend,
   user telemetry/consent, abuse and poisoning defenses, and a privacy policy.
   It conflicts with the locked "zero hard dependency on an owner-operated
   server; public data sources first" decision and with the project's
   privacy-first posture. Not built.
2. **Scrape vendor websites (rejected for v1).** Explicitly out of scope in
   `AGENTS.md` (no scraping tier in v1); brittle and raises ToS/robots risk.
3. **Serverless public-release adapters (shipped).** For apps whose vendor
   publishes a public release feed, a small built-in adapter gives the same
   "newest version + download URL" outcome with no server, no crowd data and
   no scraping. This is what T19 implements.
4. **Manual pins + rule packs (already shipped).** For apps without a public
   feed, the owner can pin a GitHub repo or cask token in
   `manual_sources.json`; verified EdDSA rule packs can add cask aliases and
   pins. This remains the honest fallback and is never silently overridden by
   built-ins.

### Honest limits of the serverless approach

- Coverage is limited to apps with a public release API; there is no crowd
  long tail. Apps with no public source remain `unknown` (never guessed).
- Unauthenticated GitHub API rate limits apply (60 requests/hour/IP). The
  adapter only queries matched apps and requests 30 releases per call; a
  future ETag/conditional-request cache can reduce repeat traffic.
- Release-list JSON carries no artifact checksum; install-time SHA-256/EdDSA
  verification remains the security floor, and an asset with neither proof is
  refused rather than installed.
- Channel selection is derived from the installed version string and release
  prerelease flags; a vendor that publishes unusual tag naming may need a
  target-specific rule.
- Bundle-id/name matching is intentionally narrow; a renamed app or a new
  bundle id needs a target entry.

## 3. Decision

Ship the serverless vendor API adapters for Ghostty and T3 Code. Do not build
a crowd network, scrape vendor sites, or guess ego lite's undocumented custom
JSON update API in v1; ego lite stays on the cask source. Keep manual pins and
verified rule packs as the fallback for uncovered apps. Revisit ETag caching
for the GitHub Releases calls if rate-limit pressure appears in live use.
