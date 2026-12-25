// GithubSource sidecar parsing, asset pick, and release-date parsing.

import Foundation

extension GithubSource {
    // MARK: Sidecar

    /// The release asset named EXACTLY `name` (case-sensitive exact match,
    /// both ends trimmed defensively).
    static func sidecarAsset(named name: String, in assets: [GithubAssetRecord]) -> GithubAssetRecord? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return assets.first { ($0.name?.trimmingCharacters(in: .whitespacesAndNewlines)) == wanted }
    }

    /// Sidecar content policy: take the FIRST whitespace token and require
    /// exactly 64 hex chars → lowercased hex. Malformed → nil (honest).
    static func sidecarHex(from data: Data) -> String? {
        let text = String(decoding: data, as: UTF8.self)
        guard let token = text.split(whereSeparator: \.isWhitespace).first else { return nil }
        let hex = String(token)
        guard hex.count == 64,
              hex.unicodeScalars.allSatisfy(Self.hexScalars.contains) else { return nil }
        return hex.lowercased()
    }

    static let hexScalars = CharacterSet(charactersIn:
        "0123456789abcdefABCDEF")

    // MARK: Asset pick

    /// Extensions this lane never selects, no matter the tier logic
    /// (.dmg/.zip eligibility already excludes the others; the list documents
    /// intent AND guards shapes like a ".dmg.deb" pasted name gap… which the
    /// suffix filter below also rejects — belt and braces).
    private static let neverPickSuffixes = [".exe", ".deb", ".rpm", ".apk", ".appimage"]

    /// Platform tokens that mark an archive as non-macOS. A Windows/Linux
    /// archive must never be chosen for a macOS app even when it is the only
    /// .zip. Tokenized on non-alphanumerics so "darwin-arm64" is never
    /// mistaken for a "win" token.
    private static let nonMacTokens: Set<String> = [
        "win", "windows", "win32", "win64", "linux", "ubuntu", "debian",
        "fedora", "appimage", "android", "musl",
    ]

    private static func isNonMacName(_ lower: String) -> Bool {
        let tokens = lower.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        return tokens.contains { nonMacTokens.contains(String($0)) }
    }

    /// Archive tiers in tie-break order: .dmg first, .zip second.
    private static let archiveTiers = [".dmg", ".zip"]

    /// Documented tie-break (see file header): extension tier first
    /// (.dmg > .zip), then within the winning tier the first arm64/aarch64
    /// name beats everything else (x64-labeled and unlabeled rank equally,
    /// array order breaks them). Eligibility: non-empty name, .dmg/.zip
    /// suffix, NOT a never-pick suffix, https browser_download_url.
    static func pickAsset(_ assets: [GithubAssetRecord]) -> GithubAssetRecord? {
        let eligible = assets.filter(isEligibleAsset)
        for tier in archiveTiers {
            let tierAssets = eligible.filter { ($0.name ?? "").lowercased().hasSuffix(tier) }
            if let arm = tierAssets.first(where: isArmAsset) { return arm }
            if let first = tierAssets.first { return first }
        }
        return nil
    }

    private static func isEligibleAsset(_ asset: GithubAssetRecord) -> Bool {
        guard let name = asset.name?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty else { return false }
        let lower = name.lowercased()
        if neverPickSuffixes.contains(where: { lower.hasSuffix($0) }) { return false }
        if isNonMacName(lower) { return false }
        guard lower.hasSuffix(".dmg") || lower.hasSuffix(".zip") else { return false }
        guard let raw = asset.browserDownloadUrl,
              let url = URL(string: raw),
              url.scheme?.lowercased() == "https" else { return false }
        return true
    }

    private static func isArmAsset(_ asset: GithubAssetRecord) -> Bool {
        let lower = (asset.name ?? "").lowercased()
        return lower.contains("arm64") || lower.contains("aarch64")
    }

    // MARK: Release date

    /// ISO8601 → Date, tolerating both the plain and fractional-seconds
    /// variants GitHub emits; missing/unparseable → nil (never guessed).
    /// Formatters are built per call: `ISO8601DateFormatter` is not Sendable,
    /// so statics / shared mutable state are exactly what we must avoid here.
    static func releaseDate(from string: String?) -> Date? {
        guard let string = string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !string.isEmpty else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: string) { return date }
        return ISO8601DateFormatter().date(from: string)
    }
}
