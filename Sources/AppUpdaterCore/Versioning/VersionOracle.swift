// The version ORACLE: Sparkle-style ordering + the owner-locked source
// precedence policy. Pure logic — zero networking, zero side effects.
//
// Resolver policy (owner-locked v1, per Model/UpdateSource.swift):
// cask > sparkle > mas > github-optional; `unknown` always last and never
// auto-selectable while any known source has candidates.
//
// AMENDMENT (2026-10-27, gap-closure sprint): `unknown` claims now pass the
// SAME strictly-greater-than gate as every other kind. Electron vendors
// republish the installed version verbatim and its probes can fall back to
// "0.0.0", so an equal or older least-trusted claim must never surface as an
// update. An unknown claim that IS strictly greater is still surfaced when the
// list is unknown-only (unknown never beats a known group — unchanged).
//
// Honesty rules implemented here (deliberate, tested):
// - Precedence decides which source wins when more than one source has a
//   genuine update: a cask "1.2" claim beats a fresher sparkle "1.9" claim.
//   When the stronger group has NO version greater than the installed one
//   (stale, equal, or unparseable), the resolver continues to the next
//   group — matching Updatest, which shows a GitHub update for magpie even
//   though the stale cask index still lists an older version, and shows a
//   Homebrew Catalog update for Hopper even though Sparkle reports the
//   installed version. A source with no update is not a veto over a weaker
//   source's genuine update.
// - Confidence only breaks ties WITHIN one source kind (high > medium > low).
// - Duplicate versions within one kind: first candidate wins (stable).
// - An unparseable installed version is REFUSED, not treated as absent: we
//   cannot rank it, so claiming an update over it would be a false-update
//   class (AdGuard "2.21 Nightly 8" vs any parseable claim).
// - An unknown-only candidate list is surfaced to the caller (the caller
//   decides what to show); unknowns are never chosen over any known source.

import Foundation

public struct VersionOracle: Sendable {
    public init() {}

    /// Owner-locked v1 source precedence (Index 0 = strongest). `unknown` is
    /// deliberately absent: it never participates in precedence — it is only
    /// ever chosen when NO other source exists (see `resolve`).
    public static let sourcePrecedence: [SourceKind] = [.vendor, .cask, .sparkle, .mas, .github, .community]

    /// Sparkle-style comparison. `greater` ⇔ the FIRST string is newer.
    ///
    /// Never crashes; malformed/garbage input yields the documented
    /// deterministic lexicographic fallback (see `AppVersion` doc header).
    public func compare(_ lhs: String, _ rhs: String) -> VersionOrder {
        AppVersion(lhs).compare(to: AppVersion(rhs))
    }

    /// Whether `available` should be surfaced as an update over `installed`.
    ///
    /// - `available == nil` or unparseable → false (never claim what we can't
    ///   rank honestly).
    /// - `installed == nil` → true iff `available` parses.
    /// - `installed` unparseable → false (cannot rank it honestly).
    /// - Otherwise → true iff `available` compares GREATER than `installed`.
    public func isUpdateAvailable(installed: String?, available: String?) -> Bool {
        guard let available else { return false }
        let availableVersion = AppVersion(available)
        guard availableVersion.isParseable else { return false }
        guard let installed else { return true }
        let installedVersion = AppVersion(installed)
        // An unparseable installed version is NOT "no installed version": we
        // cannot rank it, so we refuse to claim an update (latent false-update
        // class: AdGuard "2.21 Nightly 8" vs any parseable claim).
        guard installedVersion.isParseable else { return false }
        return availableVersion.compare(to: installedVersion) == .greater
    }

    /// Picks what the UI should show for an app among all source claims.
    ///
    /// Ranking: candidates are grouped by `SourceKind`; the strongest group
    /// present (per `sourcePrecedence`) decides exclusively. Within it, only
    /// versions GREATER than `installedShortVersion` are eligible (installed
    /// nil → everything eligible); the greatest wins, equal versions are
    /// tie-broken by confidence, then by input order (stable). If none is
    /// greater → nil: no update, no weaker-source substitution.
    ///
    /// An UNPARSEABLE claim version is refused exactly like
    /// `isUpdateAvailable` refuses one: skipped, never selected, never fatal
    /// for the rest of the group. The lexicographic fallback in `AppVersion`
    /// is an ordering tool, not an eligibility tool — a raw string sorting
    /// greater (",build"-suffixed cask versions, channel-in-version labels)
    /// must never surface as an update (tested; audit F1, 2026-11-29).
    ///
    /// Unknown claims are only returned when the list is unknown-only, and
    /// then only when strictly greater than the installed version (amendment
    /// 2026-10-27 in the file header) — an equal/older unknown claim surfaces
    /// nothing at all.
    public func resolve(
        candidates: [UpdateInfo],
        installedShortVersion: String?,
        installedBundleVersion: String? = nil,
        installedBundleIdentifier: String? = nil
    ) -> UpdateInfo? {
        guard !candidates.isEmpty else { return nil }

        var groups: [SourceKind: [UpdateInfo]] = [:]
        for candidate in candidates {
            groups[candidate.source, default: []].append(candidate)
        }

        // Unparseable installed version is refused, not treated as absent:
        // claiming an update over a version we cannot rank is a false-update
        // class (AdGuard "2.21 Nightly 8").
        let installed: AppVersion?
        if let installedShortVersion {
            let normalized = Self.normalizedInstalledShort(
                installedShortVersion, bundleIdentifier: installedBundleIdentifier)
            let parsed = AppVersion(normalized)
            guard parsed.isParseable else { return nil }
            installed = parsed
        } else {
            installed = nil
        }

        // Unknown claims are only considered when NO known source exists at
        // all; a known source with no eligible update still suppresses the
        // least-trusted unknown tier (locked Electron stance).
        let hasKnownSource = groups.keys.contains { $0 != .unknown }
        let orderedKinds = hasKnownSource ? Self.sourcePrecedence : [.unknown]
        var bestMismatch: UpdateInfo?
        for kind in orderedKinds {
            guard let group = groups[kind], !group.isEmpty else { continue }
            if let best = Self.bestCandidate(
                in: group,
                installed: installed,
                installedBundleVersion: installedBundleVersion,
                bestMismatch: &bestMismatch) {
                return best
            }
            // No eligible update in this group (stale/equal/unparseable):
            // continue to the next weaker group. Precedence still decides
            // when multiple groups have genuine updates.
        }
        // Homebrew version-mismatch claims are explicitly unverified: they
        // surface only when no source has a genuine strictly-newer update,
        // and the UI labels them with the Version Mismatch notice.
        return bestMismatch
    }

    /// Best eligible candidate within one source group (greatest version,
    /// confidence breaks ties, input order breaks remaining ties). Records the
    /// first version-mismatch claim seen for the caller's fallback.
    private static func bestCandidate(
        in group: [UpdateInfo],
        installed: AppVersion?,
        installedBundleVersion: String?,
        bestMismatch: inout UpdateInfo?
    ) -> UpdateInfo? {
        var best: UpdateInfo?
        var bestVersion: AppVersion?
        var bestConfidence = Int.min

        for candidate in group {
            if candidate.isVersionMismatch == true {
                if bestMismatch == nil { bestMismatch = candidate }
                continue
            }
            let version = AppVersion(candidate.newestShortVersion)
            // Unparseable claims are refused exactly like
            // `isUpdateAvailable`: a claim we cannot rank honestly is never
            // an update. Without this guard the lexicographic fallback
            // ranked RAW strings — a ",build"-suffixed cask claim
            // ("3.11.234,92c8") or a channel-in-version claim
            // ("0.2026.10.21.08.25.stable_02") sorted GREATER than the
            // installed short version and surfaced as a false "update"
            // (audit F1, 2026-11-29 — manual-pin path).
            guard version.isParseable,
                  isEligible(
                    candidate: candidate, version: version,
                    installed: installed, installedBundleVersion: installedBundleVersion)
            else { continue }
            let confidence = confidenceRank(candidate.confidence)
            guard ranksHigher(
                version: version, confidence: candidate.confidence,
                than: bestVersion, bestConfidence: bestConfidence)
            else { continue }
            best = candidate
            bestVersion = version
            bestConfidence = confidence
        }
        return best
    }

    /// Whether a parseable claim version is eligible over the installed
    /// version: strictly greater, or equal with a strictly-greater build-only
    /// update; a claim equal to the installed bundle version is never eligible.
    private static func isEligible(
        candidate: UpdateInfo,
        version: AppVersion,
        installed: AppVersion?,
        installedBundleVersion: String?
    ) -> Bool {
        guard let installed else { return true }
        let order = version.compare(to: installed)
        if order == .less { return false }
        if order == .equal {
            // Same short version: a build-only update is eligible only when
            // both builds are comparable and the claim's build is strictly
            // greater (Rex 2496 -> 2511).
            guard isBuildOnlyUpdate(candidate: candidate, installedBundleVersion: installedBundleVersion) else {
                return false
            }
        }
        // Same release encoded as a build-shaped short version (Grammarly
        // cask 1.219.1.1 vs installed short 1.219.1, build 1.219.1.1): never
        // surface as an update.
        if let installedBundleVersion,
           candidate.newestShortVersion.trimmingCharacters(in: .whitespacesAndNewlines)
            == installedBundleVersion.trimmingCharacters(in: .whitespacesAndNewlines) {
            return false
        }
        return true
    }

    /// Whether a candidate outranks the current best: greater version wins;
    /// equal version is tie-broken by confidence; lower/equal confidence keeps
    /// the current best (stable: first candidate wins duplicates).
    private static func ranksHigher(
        version: AppVersion,
        confidence: UpdateConfidence,
        than bestVersion: AppVersion?,
        bestConfidence: Int
    ) -> Bool {
        guard let bestVersion else { return true }
        let order = version.compare(to: bestVersion)
        if order == .greater { return true }
        return order == .equal && confidenceRank(confidence) > bestConfidence
    }

    /// Brave's Info.plist short version carries the Chromium major prefix
    /// (159.1.101.67) while the cask publishes the marketing version
    /// (1.101.67.0). Drop the leading Chromium major for comparison only.
    static func normalizedInstalledShort(_ raw: String, bundleIdentifier: String?) -> String {
        guard let bundleIdentifier, bundleIdentifier.lowercased().contains("brave") else { return raw }
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 4, let major = Int(parts[0]), major > 100 else { return raw }
        return parts.dropFirst().joined(separator: ".")
    }

    /// Build-only eligibility: short versions are equal; compare builds only
    /// when both look like the same build scheme (all digits, or dotted digits).
    static func isBuildOnlyUpdate(candidate: UpdateInfo, installedBundleVersion: String?) -> Bool {
        guard let installedRaw = installedBundleVersion?.trimmingCharacters(in: .whitespacesAndNewlines),
              !installedRaw.isEmpty,
              let candidateRaw = (candidate.newestBundleVersion ?? candidate.newestBuild)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
              !candidateRaw.isEmpty,
              sameBuildShape(candidateRaw, installedRaw) else { return false }
        let candidateBuild = AppVersion(candidateRaw)
        let installedBuild = AppVersion(installedRaw)
        guard candidateBuild.isParseable, installedBuild.isParseable else { return false }
        return candidateBuild.compare(to: installedBuild) == .greater
    }

    static func sameBuildShape(_ a: String, _ b: String) -> Bool {
        let aParts = a.split(separator: ".", omittingEmptySubsequences: false)
        let bParts = b.split(separator: ".", omittingEmptySubsequences: false)
        guard !aParts.isEmpty, !bParts.isEmpty else { return false }
        let aAllDigits = aParts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
        let bAllDigits = bParts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
        guard aAllDigits, bAllDigits else { return false }
        return (aParts.count == 1) == (bParts.count == 1)
    }

    static func confidenceRank(_ confidence: UpdateConfidence) -> Int {
        switch confidence {
        case .high: 3
        case .medium: 2
        case .low: 1
        }
    }
}

private extension UpdateInfo {
    /// Internal helper keeping the resolver loop tidy: the version we cached
    /// for the current best candidate (`bestVersion` is non-nil exactly when
    /// `best` is, so this never crashes and never invents data).
    func version(for cached: AppVersion?) -> AppVersion {
        cached ?? AppVersion(newestShortVersion)
    }
}
