// Decoding models for Homebrew's public cask JSON API, plus the matching policy.
// Shape evidence: docs/evidence/ff.json (live `api/cask/firefox.json`, generated 2026-10-26).
//
// The API's JSON shape has drifted across cask-schema versions — most notably
// `sha256` as a plain string vs. a {"string": "..."} object, and `name` as a
// string vs. an array of strings. Fields that vary decode through tolerant
// wrappers so one odd field can never void the whole document. Unknown keys are
// ignored (synthesized Codable behavior), so new API additions don't break us.

import Foundation

// MARK: - Tolerant JSON value

/// Any JSON value in the cask document. Used only where the real shape varies
/// (`name`, `artifacts`); everything else is typed directly.
enum CaskJSONValue: Decodable, Sendable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([CaskJSONValue])
    case object([String: CaskJSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let bool = try? container.decode(Bool.self) { self = .bool(bool); return }
        if let int = try? container.decode(Int.self) { self = .int(int); return }
        if let double = try? container.decode(Double.self) { self = .double(double); return }
        if let string = try? container.decode(String.self) { self = .string(string); return }
        if let array = try? container.decode([CaskJSONValue].self) { self = .array(array); return }
        if let object = try? container.decode([String: CaskJSONValue].self) { self = .object(object); return }
        if container.decodeNil() { self = .null; return }
        throw DecodingError.dataCorrupted(.init(
            codingPath: decoder.codingPath,
            debugDescription: "Unrecognized JSON value in cask document"
        ))
    }

    /// Recursively collect every string below `value` (handles ["A.app"],
    /// [["A.app", "B.app"]], bare strings, …) in order.
    static func collectStrings(from value: CaskJSONValue, into out: inout [String]) {
        switch value {
        case .string(let string):
            out.append(string)
        case .array(let items):
            for item in items { collectStrings(from: item, into: &out) }
        case .object(let fields):
            for key in fields.keys.sorted() {
                if let value = fields[key] { collectStrings(from: value, into: &out) }
            }
        default:
            break
        }
    }
}

// MARK: - sha256 (string vs. {"string": …} object — both shapes occur)

enum CaskSHA256Value: Decodable, Sendable {
    case string(String)
    case object(hex: String?)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let hex = try? container.decode(String.self) { self = .string(hex); return }
        if let object = try? container.decode(SHA256ObjectShape.self) { self = .object(hex: object.string); return }
        throw DecodingError.dataCorrupted(.init(
            codingPath: decoder.codingPath,
            debugDescription: "Unrecognized sha256 value shape (expected string or {\"string\": …})"
        ))
    }

    var hex: String? {
        switch self {
        case .string(let hex): return hex
        case .object(let hex): return hex
        }
    }
}

private struct SHA256ObjectShape: Decodable {
    let string: String?
}

// MARK: - Cask document

struct CaskRecord: Decodable, Sendable {
    let token: String?
    let name: CaskJSONValue?
    let desc: String?
    let homepage: String?
    let url: String?
    let version: String?
    let sha256: CaskSHA256Value?
    let artifacts: CaskJSONValue?
    let dependsOn: CaskJSONValue?
    let deprecated: Bool?
    let disabled: Bool?

    private enum CodingKeys: String, CodingKey {
        case token, name, desc, homepage, url, version, sha256, artifacts
        case dependsOn = "depends_on"
        case deprecated, disabled
    }

    /// Minimum macOS version declared by the cask's depends_on.macos ">="
    /// constraint, normalized to a dotted version ("14" -> "14.0"). nil when
    /// the cask declares no floor (or only an upper bound).
    var minimumMacOSVersion: String? {
        guard case .object(let fields) = dependsOn,
              case .object(let macos) = fields["macos"] else { return nil }
        let raw: String?
        switch macos[">="] {
        case .string(let value):
            raw = value
        case .array(let items):
            raw = items.compactMap { item -> String? in
                if case .string(let value) = item { return value }
                return nil
            }.first
        default:
            raw = nil
        }
        guard let raw, !raw.isEmpty else { return nil }
        return raw.contains(".") ? raw : raw + ".0"
    }

    /// True when depends_on.arch declares an arm64 slice; nil when the cask
    /// declares no architecture constraint.
    var requiresAppleSilicon: Bool? {
        guard case .object(let fields) = dependsOn,
              case .array(let items) = fields["arch"] else { return nil }
        var sawArm = false
        for item in items {
            guard case .object(let arch) = item else { continue }
            if case .string(let type) = arch["type"], type.lowercased() == "arm" {
                sawArm = true
            }
        }
        return sawArm ? true : nil
    }

    /// The app bundle target the cask installs, when its artifacts declare one.
    var appTarget: String? {
        guard case .array(let artifacts) = artifacts else { return nil }
        for artifact in artifacts {
            guard case .object(let dict) = artifact, case .array(let apps)? = dict["app"] else { continue }
            if case .string(let target)? = dict["target"], !target.isEmpty { return target }
            for entry in apps {
                if case .object(let object) = entry,
                   case .string(let target)? = object["target"], !target.isEmpty {
                    return target
                }
            }
            if case .string(let name)? = apps.first, !name.isEmpty { return name }
        }
        return nil
    }

    /// First non-empty name (cask `name` is an array in the live shape, a string in older shapes).
    var displayName: String? {
        switch name {
        case .string(let string): return string.isEmpty ? nil : string
        case .array(let items):
            for item in items {
                if case .string(let string) = item, !string.isEmpty { return string }
            }
            return nil
        default: return nil
        }
    }

    /// `app` artifact values of this cask — the `.app` bundles it installs
    /// (aliasing/rename artifacts included via recursive flattening). Deliberately
    /// NOT read from `uninstall`/`zap`, whose path strings are cleanup targets.
    var artifactAppNames: [String] {
        var names: [String] = []
        guard case .array(let directives) = artifacts else { return names }
        for directive in directives {
            guard case .object(let keys) = directive, let app = keys["app"] else { continue }
            CaskJSONValue.collectStrings(from: app, into: &names)
        }
        return names
    }

    /// `.app` names mentioned by `installer` script paths (e.g. ExpressVPN's
    /// installer-only cask) and by `uninstall.delete` paths. These are strong
    /// ownership evidence even when the cask has no `app` stanza.
    var installerAppNames: [String] {
        var names: [String] = []
        guard case .array(let directives) = artifacts else { return names }
        for directive in directives {
            guard case .object(let keys) = directive, let installer = keys["installer"] else { continue }
            var strings: [String] = []
            CaskJSONValue.collectStrings(from: installer, into: &strings)
            names.append(contentsOf: Self.appNames(in: strings))
        }
        return names
    }

    var uninstallDeleteAppNames: [String] {
        var names: [String] = []
        guard case .array(let directives) = artifacts else { return names }
        for directive in directives {
            guard case .object(let keys) = directive, let uninstall = keys["uninstall"] else { continue }
            var strings: [String] = []
            CaskJSONValue.collectStrings(from: uninstall, into: &strings)
            names.append(contentsOf: Self.appNames(in: strings))
        }
        return names
    }

    /// All `.app` names this cask visibly owns: app artifacts first; when
    /// there is no app artifact, installer script paths and (for non-pkg
    /// casks) uninstall delete paths. Pkg-only casks keep their dedicated
    /// evidence class and must not be promoted to app-artifact matches.
    var matchedAppNames: [String] {
        var names = artifactAppNames
        if names.isEmpty {
            names.append(contentsOf: installerAppNames)
            if pkgArtifactNames.isEmpty {
                names.append(contentsOf: uninstallDeleteAppNames)
            }
        }
        var seen = Set<String>()
        var unique: [String] = []
        for name in names where seen.insert(name).inserted { unique.append(name) }
        return unique
    }

    private static func appNames(in strings: [String]) -> [String] {
        var names: [String] = []
        for string in strings {
            for component in string.split(separator: "/") where component.lowercased().hasSuffix(".app") {
                names.append(String(component))
                break
            }
        }
        return names
    }

    /// Bundle identifiers the cask itself declares through `uninstall` / `zap`
    /// `quit` directives — the app it owns, in the cask author's own words.
    /// Empty when the cask declares none (most casks): absence is NOT evidence.
    var declaredBundleIdentifiers: [String] {
        var ids: [String] = []
        guard case .array(let directives) = artifacts else { return ids }
        for directive in directives {
            guard case .object(let keys) = directive else { continue }
            for stanza in ["uninstall", "zap"] {
                guard let value = keys[stanza] else { continue }
                let entries: [CaskJSONValue]
                if case .array(let items) = value { entries = items } else { entries = [value] }
                for entry in entries {
                    guard case .object(let fields) = entry, let quit = fields["quit"] else { continue }
                    CaskJSONValue.collectStrings(from: quit, into: &ids)
                }
            }
        }
        return ids
    }

    /// `pkg` artifact values of this cask — the `.pkg` installers it claims to
    /// hand to installer(8). Mirror of `artifactAppNames`' walk (same recursive
    /// flattening of nested arrays/bare strings). Deliberately NOT read from
    /// `uninstall`/`zap`, whose path strings are cleanup targets, not installs.
    /// These names feed ONLY the strictly-gated pkg-only evidence class
    /// (CaskMatching.pkgArtifactsMatchInstalledApp) behind the staged
    /// owner-command flow — they can never satisfy the app-artifact validator.
    var pkgArtifactNames: [String] {
        var names: [String] = []
        guard case .array(let directives) = artifacts else { return names }
        for directive in directives {
            guard case .object(let keys) = directive, let pkg = keys["pkg"] else { continue }
            CaskJSONValue.collectStrings(from: pkg, into: &names)
        }
        return names
    }
}

// MARK: - Matching policy (honest boundary)

enum CaskMatching {
    /// Candidate cask token from an installed app's display name:
    /// lowercased, every run of non-alphanumeric characters becomes "-", trimmed.
    /// "Firefox" → "firefox"; "Google Chrome" → "google-chrome"; "Fantastical 2" → "fantastical-2".
    static func candidateToken(from appName: String) -> String? {
        var token = ""
        var pendingDash = true // suppresses leading dashes
        for scalar in appName.lowercased().unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                token.unicodeScalars.append(scalar)
                pendingDash = false
            } else if !pendingDash {
                token.unicodeScalars.append("-")
                pendingDash = true
            }
        }
        while token.hasSuffix("-") { token.removeLast() }
        return token.isEmpty ? nil : token
    }

    /// Validation is evidence-based: the cask must visibly install an app whose
    /// normalized name matches the installed app's display name OR bundle path
    /// basename (case-insensitive, ".app" suffix ignored). Anything else is a
    /// different app — never a match.
    static func caskMatchesInstalledApp(_ record: CaskRecord, for app: InstalledApp) -> Bool {
        let pathBasename = (app.path as NSString).lastPathComponent
        let installed = Set([normalizeBundleName(app.name), normalizeBundleName(pathBasename)])
        guard record.matchedAppNames.contains(where: { installed.contains(normalizeBundleName($0)) }) else {
            return false
        }
        let declared = record.declaredBundleIdentifiers
        if !declared.isEmpty {
            return !bundleIdentifiersContradict(declared, app.bundleIdentifier)
        }
        // No declared bundle IDs: require homepage/url evidence to disambiguate
        // same-named apps (Orca: cask plotly/orca vs installed com.stablyai.orca).
        return homepageEvidenceMatches(record, for: app)
    }

    /// Evidence from the cask's homepage/url when it declares no bundle IDs.
    /// Generic code hosts require the repo owner to match the installed app's
    /// name or bundle vendor; other hosts require a host token match. A cask
    /// with no homepage/url cannot be disproved and stays accepted (legacy).
    static func homepageEvidenceMatches(_ record: CaskRecord, for app: InstalledApp) -> Bool {
        let candidates = [record.homepage, record.url]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !candidates.isEmpty else { return true }
        let appTokens = tokens(from: app.name)
        let vendorTokens = tokens(from: app.bundleIdentifier)
        let codeHosts: Set<String> = ["github.com", "gitlab.com", "bitbucket.org"]
        for raw in candidates {
            guard let url = URL(string: raw), let host = url.host?.lowercased() else { continue }
            if codeHosts.contains(host) {
                let owner = url.pathComponents.first { $0 != "/" } ?? ""
                let ownerTokens = tokens(from: owner)
                if tokenMatch(ownerTokens, appTokens) || tokenMatch(ownerTokens, vendorTokens) {
                    return true
                }
            } else {
                let hostTokens = tokens(from: host)
                if tokenMatch(hostTokens, appTokens) || tokenMatch(hostTokens, vendorTokens) {
                    return true
                }
            }
        }
        return false
    }

    static func tokens(from raw: String) -> [String] {
        raw.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { $0.count >= 3 }
    }

    static func tokenMatch(_ lhs: [String], _ rhs: [String]) -> Bool {
        for left in lhs {
            for right in rhs {
                if left == right || left.contains(right) || right.contains(left) { return true }
            }
        }
        return false
    }

    /// A same-named `.app` from a DIFFERENT vendor is a different app: the
    /// `telegram` cask quits `ru.keepcoder.Telegram`, while an installed
    /// `Telegram.app` with id `com.tdesktop.Telegram` is Telegram Desktop
    /// (false-positive update 7.3.4 → 13.1.0, found live 2026-10-30).
    /// Contradiction = the cask declares ids and NONE shares the installed
    /// app's reverse-DNS vendor prefix (first two components, case-insensitive).
    /// Same-vendor helper ids (`com.foo.App.Helper`) never contradict; a cask
    /// declaring nothing never contradicts.
    static func bundleIdentifiersContradict(_ declared: [String], _ installedID: String) -> Bool {
        guard !declared.isEmpty, let vendor = vendorPrefix(installedID) else { return false }
        return !declared.contains { vendorPrefix($0) == vendor }
    }

    static func vendorPrefix(_ bundleID: String) -> String? {
        let parts = bundleID.lowercased().split(separator: ".")
        guard parts.count >= 2 else { return nil }
        return parts[0] + "." + parts[1]
    }

    /// Case-insensitive comparison form; ".app" suffix dropped.
    static func normalizeBundleName(_ raw: String) -> String {
        var base = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.lowercased().hasSuffix(".app") { base.removeLast(4) }
        return base.lowercased()
    }

    // MARK: - pkg-only evidence class (staged owner-command flow)

    /// Platform/build tokens that say nothing about WHICH app a pkg belongs to;
    /// never allowed to survive into a derived match name.
    private static let platformAndBuildTokens: Set<String> = [
        "macos", "mac", "osx", "apple", "silicon", "intel", "arm64", "aarch64",
        "x86_64", "x64", "universal", "installer", "install", "setup", "release",
        "stable", "latest", "final",
    ]

    /// Candidate app name derived from a pkg FILENAME, for the strictly-gated
    /// pkg-only evidence class. Deliberately conservative — a wrong derivation
    /// would stage the WRONG pkg for a sudo install, so this refuses to answer
    /// unless the leftovers unambiguously name one app:
    ///   - strip ".pkg" (input lowercased first), split on "-", "_" and spaces;
    ///   - drop version-shaped tokens (^v?[0-9]+([._-]?[0-9]+)*$, e.g. 1.104.4, v2, 4);
    ///   - drop pure-hex tokens of length ≥ 8 (build hashes);
    ///   - drop the platform/build token set (macos, arm64, universal, installer, …);
    ///   - nil when nothing survives OR any survivor contains a digit.
    /// "Tailscale-1.104.4-macos.pkg" → "tailscale"; "Sublime-Text-4.pkg" → "sublime-text".
    static func pkgDerivedMatchName(fromPkgFilename filename: String) -> String? {
        let base = filename.lowercased()
        let stem = base.hasSuffix(".pkg") ? String(base.dropLast(4)) : base
        let survivors = stem
            .split(whereSeparator: { $0 == "-" || $0 == "_" || $0 == " " })
            .filter { token in
                let token = String(token)
                return !looksLikeVersionToken(token)
                    && !looksLikeHexToken(token)
                    && !platformAndBuildTokens.contains(token)
            }
        guard !survivors.isEmpty else { return nil }
        // Conservative floor: a surviving token with a digit voids the derivation.
        let digitSurvives = survivors.contains { token in
            token.contains { ("0"..."9").contains($0) }
        }
        guard !digitSurvives else { return nil }
        return survivors.joined(separator: "-")
    }

    /// Version-shaped token: ^v?[0-9]+([._-]?[0-9]+)*$ — hand-rolled as an exact
    /// split-based equivalent of that regex (each separator-separated group must
    /// be non-empty and all-digits; adjacent separators produce an empty group
    /// and fail, matching the regex's single-separator rule). A runtime-regex
    /// failure mode must never silently change the drop policy.
    private static func looksLikeVersionToken(_ token: String) -> Bool {
        let body = token.hasPrefix("v") ? String(token.dropFirst()) : token
        if body.isEmpty { return false }
        let groups = body.split(
            omittingEmptySubsequences: false,
            whereSeparator: { $0 == "." || $0 == "_" || $0 == "-" })
        return groups.allSatisfy { group in
            !group.isEmpty && group.allSatisfy { ("0"..."9").contains($0) }
        }
    }

    /// Pure-hex token of length ≥ 8 — reads as a build/hash artifact, not a name.
    private static func looksLikeHexToken(_ token: String) -> Bool {
        token.count >= 8 && token.allSatisfy(\.isHexDigit)
    }

    /// The strictly-gated pkg-only match, reached ONLY when zero app-artifact
    /// matches exist (CaskIndexStore.resolvedMatch contract). A pkg-only cask
    /// validates the installed app iff ALL floors hold:
    ///   1. a derived pkg name equals the installed app's name or bundle-path
    ///      basename (same normalized comparison as the app-artifact validator);
    ///   2. the record carries a sha256 hex — a pkg claim without a checksum is
    ///      worthless (the staged flow verifies it; nothing may claim without it);
    ///   3. the record's `url` path extension (lowercased) is "pkg" — a pkg
    ///      artifact listed under a dmg/zip url is misleading evidence.
    static func pkgArtifactsMatchInstalledApp(record: CaskRecord, for app: InstalledApp) -> Bool {
        guard let hex = record.sha256?.hex?
            .trimmingCharacters(in: .whitespacesAndNewlines), !hex.isEmpty else { return false }
        // NSString pathExtension (not URL(string:)) so a literal-space url still
        // reads its extension — the same space-bearing urls the downstream
        // planner accepts through the source's percent-encoding fallback.
        guard let urlString = record.url, !urlString.isEmpty,
              (urlString as NSString).pathExtension.lowercased() == "pkg" else { return false }
        let pathBasename = (app.path as NSString).lastPathComponent
        let installed = Set([
            normalizeBundleName(app.name),
            normalizeBundleName(pathBasename),
        ])
        return record.pkgArtifactNames.contains { artifact in
            guard let derived = pkgDerivedMatchName(fromPkgFilename: artifact) else { return false }
            return installed.contains(derived)
        }
    }
}
