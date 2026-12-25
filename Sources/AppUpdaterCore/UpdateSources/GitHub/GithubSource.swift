// Source tier: GitHub Releases — the Updatest "/releases/latest" recipe
// (docs/reverse/UPDATEST-FINDINGS.md §3.6 + §4.2; GAP-ANALYSIS.md item #3).
//
// Endpoint + request shape (brief-locked for this lane):
//   GET https://api.github.com/repos/<owner>/<repo>/releases/latest
//   Accept: application/vnd.github.v3+json
//   User-Agent: AppUpdater/0.1 (macOS)
//   If-None-Match: <raw etag> — sent ONLY when the persisted ETag cache has one
//
// Honesty framing: Updatest ships the in-product label "Best-effort update
// detection. May be rate limited." and the install model is MANUAL ("Updates
// must be downloaded directly from the GitHub release page", "GitHub release
// data may be inaccurate"). This source claims ONLY what the release JSON
// states; the install side already refuses updates without verifyable bytes,
// so an info-only claim (downloadURL nil) is a valid return, never an error.
// No version is ever synthesized: a release without `tag_name` is skipped
// (honest miss), and tags travel verbatim (whatever their shape).
//
// Candidate policy (max 2 per check, deduped, order preserved):
//   - Pinned init: the pinned owner/repo is the ONLY candidate — user
//     attestation, validated by nothing else (Updatest's manual-pinning
//     model). Invalid slug → explicit empty candidate list (never the
//     default harvest) → honest nil with zero requests.
//   - nil repoProvider → default provider harvests from the app's OWN
//     `sparkleFeedURL` ONLY (zero extra network): https + host github.com
//     → first two path segments = owner/repo (trailing ".git" stripped);
//     hosts "githubusercontent.com" / "raw.githubusercontent.com" → first
//     two segments. This keeps .github claims quiet for every app EXCEPT
//     those whose own Sparkle feed lives on GitHub — honest and bounded.
//   - A custom provider returning [] says "no candidates" actively (wins
//     over the default harvest); returning nil means "decide yourself"
//     (default harvest runs); >2 refs get capped to the first 2 UNIQUE.
//
// Status map (per candidate):
//   200            → persist etag+body into the cache, then parse
//   304            → reuse the cached verbatim body (no etag → honest miss;
//                    we never send If-None-Match without a cache entry anyway)
//   404            → continue to the next candidate; none left → nil (honest miss)
//   403 with       → THROW with the verbatim honest message
//   X-RateLimit-     "GitHub API rate limit exhausted (403) — releases/latest
//   Remaining "0"    for '<owner>/<repo>'" so UpdateCheckEngine.failures
//                    surfaces it. Thrown immediately: the limit is account/IP
//                    wide, so trying the next candidate would just 403 again
//                    and demote a diagnosable failure to a silent nil.
//   other status / → honest miss (continue to next candidate / nil); network
//   network error    errors surface through next-candidate-continue or nil.
//
// Parse rules: `tag_name` REQUIRED (verbatim into newestShortVersion);
// `published_at` ISO8601 → Date (fractional-seconds variant tolerated,
// missing → nil); `body` → releaseNotes; assets[].name + assets[]
// .browser_download_url → the macOS asset pick.
//
// Asset pick for downloadURL (documented tie-break order):
//   1. extension tier: `.dmg` beats `.zip` — other extensions are never picked
//      (.pkg/.exe/.deb/.rpm/.apk/.AppImage stay ignored by construction)
//   2. within the winning tier: the first asset whose name contains "arm64"
//      or "aarch64" (case-insensitive) beats everything else in the tier —
//      including an earlier x86_64/x64-labeled asset; x64-labeled and
//      unlabeled names rank equally and fall to first-match in array order
//   3. no eligible asset → downloadURL nil (info-only claim)
//   HTTPS-ONLY FLOOR: an asset whose browser_download_url is not https is
//   skipped from the pick (derived-URL honesty; the request URL itself is
//   constructed https by definition).
//
// SHA-256 sidecar: when an asset is named EXACTLY "<chosenName>.sha256",
// it is fetched (one extra request, https only), its FIRST whitespace token
// must be exactly 64 hex chars → sha256Hex (lowercased) + confidence .high;
// anything else → sha256Hex nil + confidence .medium, with sourceDetail
// saying the claim is self-attested upstream source. The sidecar is
// deliberately NOT ETag-cached (cache keys are owner/repo granularity); it
// costs at most one extra request per check.
//
// ETag cache (Updatest-schema, <directory>/github_etag_cache.json):
//   {"etags":     {"<owner>/<repo>": "<raw etag>",       …},
//    "responses": {"<owner>/<repo>": <last release JSON verbatim>, …}}
// "Verbatim" is implemented as the release BODY stored as a JSON string
// value: GitHub release JSON is valid UTF-8, so Data→String→Data round-trips
// byte-exactly, while embedding a re-serialized object would reorder keys
// (NOT verbatim). Write is atomic (staged file + same-volume swap); a failed
// write never corrupts the previous good file, and persistence is best-effort
// (a write failure degrades to a plain re-fetch next time — it never blocks
// the claim). Cache state is loaded fresh per fetch and reloaded-merged
// before persisting, so multi-candidate and concurrent-app writes stay
// correct; the worst race loses an entry (benign), never the byte integrity.

import Foundation

// MARK: - Release JSON model

/// The release fields this lane consumes (tolerant decode: unknown keys are
/// ignored by synthesized Codable behavior; a malformed `assets` array voids
/// that ONE candidate honestly rather than mispicking).
private struct GithubReleaseRecord: Decodable, Sendable {
    let tagName: String?
    let publishedAt: String?
    let body: String?
    let assets: [GithubAssetRecord]?
    let prerelease: Bool?

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case publishedAt = "published_at"
        case body
        case assets
        case prerelease
    }
}

// MARK: - GithubSource

/// GitHub Releases source. See the file header for the full documented
/// design; `fetchUpdateInfo(for:)` is the contract surface.
public struct GithubSource: UpdateSource, Sendable {
    public static var kind: SourceKind { .github }

    private static let userAgent = "AppUpdater/0.1 (macOS)"
    private static let accept = "application/vnd.github.v3+json"

    /// Nil (no provider wired) → the default sparkleFeedURL harvest runs.
    /// Returning [] actively suppresses candidates; returning nil also falls
    /// back to the default harvest. Provider refs (and the harvested list)
    /// are capped to the first 2 UNIQUE refs and keep their order.
    private let repoProvider: (@Sendable (InstalledApp) async -> [RepoRef]?)?
    private let directory: URL
    private let session: URLSession
    private let tokenProvider: (@Sendable () -> String?)?
    private let pageFirst: Bool

    /// Per-fetch store view (stateless; directory is fixed at init).
    private var store: GithubEtagStore { GithubEtagStore(directory: directory) }

    /// Explicit repo pin (consumed later by the manual-sources lane via
    /// coordinator wiring): the pinned repo wins as the ONLY candidate.
    /// An invalid pin yields an explicit empty candidate list — pinned
    /// semantics must never silently fall back to the default harvest.
    public init(
        pinnedOwner: String,
        pinnedRepo: String,
        directory: URL,
        session: URLSession,
        tokenProvider: (@Sendable () -> String?)? = nil,
        pageFirst: Bool = false
    ) {
        self.directory = directory
        self.session = session
        self.tokenProvider = tokenProvider
        self.pageFirst = pageFirst
        let pin = RepoRef.validated(owner: pinnedOwner, repo: pinnedRepo)
        self.repoProvider = { _ in pin.map { [$0] } ?? [] }
    }

    /// Provider-driven source. `repoProvider` nil → default harvest from the
    /// app's own `sparkleFeedURL` (bounded to GitHub-hosted feeds; see the
    /// header). `directory` is REQUIRED in both inits: tests pass unique
    /// temp dirs; production wires the real directory at integration.
    public init(
        repoProvider: (@Sendable (InstalledApp) async -> [RepoRef]?)? = nil,
        directory: URL,
        session: URLSession,
        tokenProvider: (@Sendable () -> String?)? = nil,
        pageFirst: Bool = false
    ) {
        self.repoProvider = repoProvider
        self.directory = directory
        self.session = session
        self.tokenProvider = tokenProvider
        self.pageFirst = pageFirst
    }

    /// The frozen UpdateSource contract. Throws ONLY on the rate-limit rule;
    /// every other failure is an honest nil (or next-candidate continuation).
    public func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        let candidates = await Self.candidates(for: app, provider: repoProvider)
        for candidate in candidates {
            switch try await claim(for: candidate) {
            case .info(let info): return info
            case .miss: continue // honest miss on this candidate → try the next
            }
        }
        return nil // every candidate missed, or there were none
    }

    private enum LookupOutcome {
        case info(UpdateInfo)
        /// 404, unparseable, missing tag, network failure, non-HTTP
        /// response, other statuses — this candidate has nothing usable.
        case miss
    }

    // MARK: Per-candidate claim

    private func claim(for ref: RepoRef) async throws -> LookupOutcome {
        if pageFirst, let info = await pageFallbackInfo(for: ref) {
            return .info(info)
        }
        guard let prepared = makeReleaseRequest(for: ref) else {
            return .miss // unreachable in practice (validated slug) — honest belt
        }
        let payload: (data: Data, response: URLResponse)
        do {
            // HTTPS floor across REDIRECTS (LOCKED decision 6, audit F4
            // 2026-11-29): the downloader's delegate refuses non-https hops —
            // a downgrading 3xx lands as the final response in the miss branch.
            payload = try await session.data(for: prepared.request, delegate: HTTPSOnlyRedirectDelegate())
        } catch {
            return .miss // network failure → honest miss (next candidate / nil)
        }
        guard let http = payload.response as? HTTPURLResponse else { return .miss }
        return try await handleReleaseResponse(
            payload.data, http: http, cache: prepared.cache, ref: ref)
    }

    private func makeReleaseRequest(
        for ref: RepoRef
    ) -> (request: URLRequest, cache: GithubEtagCache)? {
        guard let endpoint = URL(string: "https://api.github.com/repos/\(ref.owner)/\(ref.repo)/releases/latest") else {
            return nil
        }
        var request = URLRequest(url: endpoint)
        // House posture like SparkleSource: never consult a shared cache.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(Self.accept, forHTTPHeaderField: "Accept")
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        if let token = tokenProvider?(), !token.isEmpty {
            request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        let cache = store.load() ?? GithubEtagCache()
        if let etag = cache.etags[ref.slug] {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        return (request, cache)
    }

    private func handleReleaseResponse(
        _ data: Data, http: HTTPURLResponse, cache: GithubEtagCache, ref: RepoRef
    ) async throws -> LookupOutcome {
        switch http.statusCode {
        case 200:
            return await handleOK(data, http: http, ref: ref)
        case 304:
            guard let cachedBody = cache.responses[ref.slug] else { return .miss }
            return await parseRelease(Data(cachedBody.utf8), ref: ref) // cached verbatim body
        case 404:
            return .miss // honest miss → next candidate, or nil if none left
        case 403 where Self.isRateLimitExhausted(http):
            // The API is rate limited account/IP wide. Updatest reads the
            // public release pages first for exactly this reason; fall back
            // to the same page-first path before surfacing the honest error.
            if let info = await pageFallbackInfo(for: ref) {
                return .info(info)
            }
            throw GithubRateLimitError(repoSlug: ref.slug)
        case 429:
            if let info = await pageFallbackInfo(for: ref) {
                return .info(info)
            }
            return .miss
        default:
            return .miss
        }
    }

    private func handleOK(_ data: Data, http: HTTPURLResponse, ref: RepoRef) async -> LookupOutcome {
        // Persist BEFORE parsing (brief-locked order): an etag-less 200
        // is not persisted — without one no future conditional request
        // is possible, so caching the body alone is unusable ballast.
        if let etag = http.value(forHTTPHeaderField: "ETag") {
            persist(etag: etag, body: data, ref: ref)
        }
        return await parseRelease(data, ref: ref)
    }

    private func pageFallbackInfo(for ref: RepoRef) async -> UpdateInfo? {
        if case .info(let info) = await claimViaReleasePage(for: ref) {
            return info
        }
        return nil
    }

    // MARK: Page-first fallback

    /// Reads a public repository's latest release from GitHub's HTML pages:
    /// `/releases/latest` redirects to `/releases/tag/<tag>`, and
    /// `/releases/expanded_assets/<tag>` lists the assets with their
    /// `sha256:` digests. This is the same page-first path Updatest uses when
    /// the API is rate limited; it needs no token and does not consume the
    /// API quota. Any failure is an honest miss so the caller can surface the
    /// original API error.
    private func claimViaReleasePage(for ref: RepoRef) async -> LookupOutcome {
        guard let latestURL = URL(string: "https://github.com/\(ref.owner)/\(ref.repo)/releases/latest") else {
            return .miss
        }
        var latestRequest = URLRequest(url: latestURL)
        latestRequest.cachePolicy = .reloadIgnoringLocalCacheData
        latestRequest.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let latestPayload: (data: Data, response: URLResponse)
        do {
            latestPayload = try await session.data(for: latestRequest, delegate: HTTPSOnlyRedirectDelegate())
        } catch {
            return .miss
        }
        guard let latestHTTP = latestPayload.response as? HTTPURLResponse,
              latestHTTP.statusCode == 200 else { return .miss }
        let html = String(decoding: latestPayload.data, as: UTF8.self)
        guard let tag = Self.tagFromReleasePage(finalURL: latestHTTP.url, html: html) else {
            return .miss
        }

        let encodedTag = tag.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? tag
        var assets: [GithubAssetRecord] = []
        if let assetsURL = URL(string: "https://github.com/\(ref.owner)/\(ref.repo)/releases/expanded_assets/\(encodedTag)") {
            var assetsRequest = URLRequest(url: assetsURL)
            assetsRequest.cachePolicy = .reloadIgnoringLocalCacheData
            assetsRequest.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            if let payload = try? await session.data(for: assetsRequest, delegate: HTTPSOnlyRedirectDelegate()),
               let http = payload.1 as? HTTPURLResponse,
               http.statusCode == 200 {
                let assetsHTML = String(decoding: payload.0, as: UTF8.self)
                assets = Self.assetsFromExpandedHTML(
                    assetsHTML, owner: ref.owner, repo: ref.repo, tag: tag)
            }
        }

        return await buildInfo(ReleaseInfo(
            tag: tag,
            assets: assets,
            body: Self.releaseNotesFromHTML(html),
            publishedAt: Self.releaseDateStringFromHTML(html),
            isPrerelease: Self.isPrereleaseHTML(html),
            ref: ref,
            detailPrefix: "github release page: \(ref.slug)"))
    }

    // MARK: Release parsing

    private struct ReleaseInfo {
        let tag: String
        let assets: [GithubAssetRecord]
        let body: String?
        let publishedAt: String?
        let isPrerelease: Bool?
        let ref: RepoRef
        let detailPrefix: String
    }

    private func parseRelease(_ data: Data, ref: RepoRef) async -> LookupOutcome {
        guard let record = try? JSONDecoder().decode(GithubReleaseRecord.self, from: data) else {
            return .miss // malformed JSON → honest nil for this candidate
        }
        guard let tag = record.tagName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !tag.isEmpty else {
            return .miss // tag_name missing/blank → skip; NEVER synthesize a version
        }
        return await buildInfo(ReleaseInfo(
            tag: tag,
            assets: record.assets ?? [],
            body: record.body,
            publishedAt: record.publishedAt,
            isPrerelease: record.prerelease,
            ref: ref,
            detailPrefix: "github: \(ref.slug)"))
    }

    private func buildInfo(_ release: ReleaseInfo) async -> LookupOutcome {
        let chosen = Self.pickAsset(release.assets)
        let assetName = chosen?.name?.trimmingCharacters(in: .whitespacesAndNewlines)

        var detail = release.detailPrefix
        var downloadURL: URL?
        var sha256Hex: String?
        var verified = false

        if let chosen, let assetName, !assetName.isEmpty,
           let raw = chosen.browserDownloadUrl,
           let url = URL(string: raw),
           url.scheme?.lowercased() == "https" {
            // pickAsset already proved these; the re-guard only keeps the
            // builder crash-free and honest if the pick artist changed.
            downloadURL = url
            detail += "; release asset '\(assetName)'"
            if let digest = chosen.digest?.trimmingCharacters(in: .whitespacesAndNewlines),
               digest.lowercased().hasPrefix("sha256:") {
                let hex = String(digest.dropFirst(7)).lowercased()
                if hex.count == 64, hex.unicodeScalars.allSatisfy(Self.hexScalars.contains) {
                    sha256Hex = hex
                    verified = true
                    detail += "; sha256 from GitHub asset digest"
                }
            }
            if !verified,
               let sidecar = Self.sidecarAsset(named: assetName + ".sha256", in: release.assets),
               let sidecarRaw = sidecar.browserDownloadUrl,
               let sidecarURL = URL(string: sidecarRaw),
               sidecarURL.scheme?.lowercased() == "https" {
                if let hex = await fetchSidecarHex(url: sidecarURL) {
                    sha256Hex = hex
                    verified = true
                    detail += "; sha256 verified via sidecar '\(assetName).sha256'"
                }
            }
        } else {
            detail += "; no matching macOS release asset — info-only claim"
        }
        if !verified {
            detail += "; sha256 self-attested upstream source (not verified)"
        }

        return .info(UpdateInfo(
            source: .github,
            newestShortVersion: release.tag, // verbatim, never normalized or synthesized
            // Release JSON carries no separate numeric bundle version.
            newestBundleVersion: nil,
            downloadURL: downloadURL, // nil → info-only claim (install refuses unverifyable bytes)
            sha256Hex: sha256Hex,
            // /releases/latest exposes no macOS floor; claiming one would be a guess.
            minimumSystemVersion: nil,
            releaseDate: Self.releaseDate(from: release.publishedAt),
            releaseNotes: release.body,
            releaseNotesURL: URL(string: "https://github.com/" + release.ref.owner + "/" + release.ref.repo + "/releases/tag/" + release.tag),
            isPrerelease: release.isPrerelease == true ? true : nil,
            gitHubOwner: release.ref.owner,
            gitHubRepo: release.ref.repo,
            confidence: verified ? .high : .medium,
            sourceDetail: detail
        ))
    }

    // MARK: Sidecar fetch

    /// One extra https GET for the sidecar file. Any failure (network,
    /// non-200, malformed content) is an honest "unverified" — never an
    /// error, never a guess. The sidecar owns its fetch (not ETag-cached;
    /// see header).
    private func fetchSidecarHex(url: URL) async -> String? {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")

        let payload: (data: Data, response: URLResponse)
        do {
            // Same HTTPS floor across redirects as the release fetch above.
            payload = try await session.data(for: request, delegate: HTTPSOnlyRedirectDelegate())
        } catch {
            return nil
        }
        guard let http = payload.response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        return Self.sidecarHex(from: payload.data)
    }

    // MARK: Cache + rate-limit helpers

    /// The rate-limit honesty rule: HTTP 403 with `X-RateLimit-Remaining`
    /// exactly "0" (whitespace-trimmed, absent header → not the rule).
    private static func isRateLimitExhausted(_ http: HTTPURLResponse) -> Bool {
        http.value(forHTTPHeaderField: "X-RateLimit-Remaining")
            .map { $0.trimmingCharacters(in: .whitespaces) } == "0"
    }

    private func persist(etag: String, body: Data, ref: RepoRef) {
        // Best-effort by design: a persist failure degrades to a re-fetch
        // next time and must never block or corrupt the claim. Reload-merge
        // minimizes racing writes between candidates/apps (worst benign case:
        // one entry lost; file bytes stay valid — staged atomic swap).
        var latest = store.load() ?? GithubEtagCache()
        latest.etags[ref.slug] = etag
        latest.responses[ref.slug] = String(decoding: body, as: UTF8.self)
        do { try store.persist(latest) } catch { /* best-effort, documented above */ }
    }
}
