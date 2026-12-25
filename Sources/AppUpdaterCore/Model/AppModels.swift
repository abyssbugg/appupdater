import Foundation

/// One installed app on this Mac (one instalation location, since duplicate installs are
/// tracked separately — mirrors MacUpdater's duplicate-bundle-id policy).
public struct InstalledApp: Codable, Hashable, Sendable, Identifiable {
    public var bundleIdentifier: String
    public var name: String
    public var path: String
    public var shortVersion: String?
    public var bundleVersion: String?
    public var minimumSystemVersion: String?
    public var signatureTeamID: String?
    /// Designated requirement string captured at scan time (nil for unsigned
    /// or unreadable signatures). Used by the deploy signature verifier.
    public var signatureRequirement: String?
    /// Sparkle Ed25519 public key (SUPublicEDKey) captured at scan time;
    /// used to verify Sparkle artifact signatures at install time.
    public var sparklePublicEDKey: String?
    public var isMacAppStore: Bool
    /// Hint read from the app's own Info.plist `SUFeedURL` if present at scan time.
    public var sparkleFeedURL: String?
    /// Sparkle's own SUDefaultChannel Info.plist key, captured verbatim by the scanner;
    /// nil = the app declares no custom channel (or pre-addition JSON decode).
    /// AMENDMENT RECORD: coordinator-owned interchange type, additive field lane channels
    /// 2026-10-26; previously-written encoded UpdateCheck/rules JSON WITHOUT this key must keep
    /// decoding (proved by the old-fixture decode test in ScannerTests).
    public var suDefaultChannel: String? = nil
    public var checkedAt: Date?

    public var id: String { bundleIdentifier + "|" + path }

    /// Apple system-shipped app classification (T16): /System/* bundles and
    /// com.apple.* identifiers (e.g. Safari in /Applications). Used for UI
    /// labeling and to keep system software out of third-party update flows.
    public var isSystemApp: Bool {
        path.hasPrefix("/System/") || bundleIdentifier.hasPrefix("com.apple.")
    }

    public init(
        bundleIdentifier: String,
        name: String,
        path: String,
        shortVersion: String? = nil,
        bundleVersion: String? = nil,
        minimumSystemVersion: String? = nil,
        signatureTeamID: String? = nil,
        signatureRequirement: String? = nil,
        sparklePublicEDKey: String? = nil,
        isMacAppStore: Bool = false,
        sparkleFeedURL: String? = nil,
        suDefaultChannel: String? = nil,
        checkedAt: Date? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.path = path
        self.shortVersion = shortVersion
        self.bundleVersion = bundleVersion
        self.minimumSystemVersion = minimumSystemVersion
        self.signatureTeamID = signatureTeamID
        self.signatureRequirement = signatureRequirement
        self.sparklePublicEDKey = sparklePublicEDKey
        self.isMacAppStore = isMacAppStore
        self.sparkleFeedURL = sparkleFeedURL
        self.suDefaultChannel = suDefaultChannel
        self.checkedAt = checkedAt
    }
}

/// Where an update claim came from.
public enum SourceKind: String, Codable, Hashable, Sendable {
    case vendor   // first-party vendor release API (public GitHub Releases adapter)
    case cask
    case sparkle
    case mas      // Mac App Store (iTunes lookup / receipts)
    case github
    case community // optional serverless community version-report feed
    case unknown
}

/// How trustworthy the claim is (Updatest-style labels).
public enum UpdateConfidence: String, Codable, Hashable, Sendable {
    case high       // signed feed or first-party data
    case medium     // heuristics with strong signals
    case low        // best-effort match, needs UI disclosure
}

/// One delta-update enclosure parsed from a Sparkle appcast item's `<sparkle:deltas>`
/// element (Sparkle 2 ships delta artifacts as `<enclosure>` children of that element,
/// keyed by the `sparkle:deltaFrom` attribute — the version the delta patch applies FROM).
///
/// Information-only surface (v1): AppUpdater NEVER installs delta artifacts — it always
/// downloads the item's full enclosure — so the UI/CLI can honestly state "delta updates
/// available but not used". Fields are kept verbatim from the feed; nothing is inferred.
/// AMENDMENT RECORD: additive Codable field carrier, lane delta-backup 2026-10-28;
/// previously-written encoded UpdateInfo JSON WITHOUT `sparkleDeltas` keeps decoding
/// (optional + synthesized `decodeIfPresent`; proved by the legacy-JSON decode test).
public struct SparkleDelta: Codable, Hashable, Sendable {
    /// `sparkle:deltaFrom` — the version the delta patch upgrades FROM. Required: Sparkle
    /// itself skips delta enclosures without it (`SUAppcastItem.m` — `if (!deltaFrom) continue`).
    public var fromVersion: String
    /// Enclosure `url` attribute, resolved as a URL when absolute; nil when absent/malformed.
    public var url: URL?
    /// Enclosure `length` attribute (bytes) when present and numeric; nil otherwise.
    public var lengthBytes: Int64?
    /// `sparkle:edSignature` attribute on the delta enclosure, when present.
    public var edSignature: String?

    public init(fromVersion: String, url: URL?, lengthBytes: Int64?, edSignature: String?) {
        self.fromVersion = fromVersion
        self.url = url
        self.lengthBytes = lengthBytes
        self.edSignature = edSignature
    }
}

/// Normalized "what's the newest release" payload any source returns.
public struct UpdateInfo: Codable, Hashable, Sendable {
    public var source: SourceKind
    public var newestShortVersion: String
    public var newestBundleVersion: String?
    /// Build/commit suffix from cask version strings (e.g., "3.11.234,92c8..." → "92c8...")
    /// nil = no build suffix present, or the source doesn't track it. Informational only.
    public var newestBuild: String?
    public var downloadURL: URL?
    public var sha256Hex: String?
    /// Sparkle Ed25519 signature (sparkle:edSignature) over the artifact
    /// bytes, base64. nil = the source carries no signature.
    public var edSignature: String?
    /// Sparkle Ed25519 public key (SUPublicEDKey) the signature must verify
    /// against, base64. nil = the installed app declares no key.
    public var edPublicKey: String?
    public var minimumSystemVersion: String?
    public var releaseDate: Date?
    public var releaseNotes: String?
    /// Optional release-notes URL (Sparkle releaseNotesLink, GitHub release page, etc.).
    public var releaseNotesURL: URL?
    /// App Store track id when known (MAS lookup).
    public var appStoreID: Int?
    /// True when the source marks this release as a beta/prerelease.
    public var isPrerelease: Bool?
    /// True when the release requires Apple silicon.
    public var requiresAppleSilicon: Bool?
    /// Maximum supported macOS version when the source declares one.
    public var maximumSystemVersion: String?
    /// Cask token when the claim came from Homebrew.
    public var caskToken: String?
    /// The app bundle path/name a cask installs (its declared target), when known.
    public var caskInstallTarget: String?
    /// GitHub repository when the claim came from GitHub.
    public var gitHubOwner: String?
    public var gitHubRepo: String?
    /// Managed updater name (Microsoft AutoUpdate, Adobe Creative Cloud, etc.).
    public var managedUpdaterName: String?
    /// Community report metadata (device count / percentage).
    public var communityDeviceCount: Int?
    public var communityPercentage: Double?
    /// True when the artifact is a package/installer rather than an app bundle.
    public var isPackage: Bool?
    /// Homebrew record is out of sync with the installed app.
    public var isOutOfSync: Bool?
    /// True when Homebrew reports an update but the installed app's own
    /// version cannot be confirmed older (Updatest's Version Mismatch notice).
    public var isVersionMismatch: Bool?
    /// The version Homebrew's installed record carries when it differs from
    /// the app bundle's own version (shown in the mismatch notice).
    public var homebrewInstalledVersion: String?
    public var isDeprecated: Bool?
    public var isDisabled: Bool?
    public var missingReceipt: Bool?
    public var adoptionRequiresSudo: Bool?
    public var hasManualInstaller: Bool?
    public var installPathIsPackage: Bool?
    public var directInstallBlocker: String?
    public var alternativeCasks: [String]?
    public var incompatibleVersions: [String]?
    public var confidence: UpdateConfidence
    /// Source-specific extras kept out of the shared model (per-source types own their details).
    public var sourceDetail: String?
    /// Delta-update enclosures parsed from the chosen Sparkle item's `<sparkle:deltas>`
    /// element, verbatim. nil = the item (or the source kind) carries no deltas, OR the
    /// payload was written before this field existed (legacy JSON decodes to nil).
    /// INFORMATION-ONLY: v1 installs full artifacts, never deltas — see `SparkleDelta`.
    public var sparkleDeltas: [SparkleDelta]?
    /// Sparkle `sparkle:phasedRolloutInterval` (days) when the appcast declares one.
    public var sparklePhasedRolloutInterval: Int?
    /// Sparkle `sparkle:installationType` enclosure attribute (e.g. "application", "package").
    public var sparkleInstallationType: String?

    public init(
        source: SourceKind,
        newestShortVersion: String,
        newestBundleVersion: String? = nil,
        newestBuild: String? = nil,
        downloadURL: URL? = nil,
        sha256Hex: String? = nil,
        edSignature: String? = nil,
        edPublicKey: String? = nil,
        minimumSystemVersion: String? = nil,
        releaseDate: Date? = nil,
        releaseNotes: String? = nil,
        releaseNotesURL: URL? = nil,
        appStoreID: Int? = nil,
        isPrerelease: Bool? = nil,
        requiresAppleSilicon: Bool? = nil,
        maximumSystemVersion: String? = nil,
        caskToken: String? = nil,
        gitHubOwner: String? = nil,
        gitHubRepo: String? = nil,
        managedUpdaterName: String? = nil,
        communityDeviceCount: Int? = nil,
        communityPercentage: Double? = nil,
        isPackage: Bool? = nil,
        isOutOfSync: Bool? = nil,
        isVersionMismatch: Bool? = nil,
        homebrewInstalledVersion: String? = nil,
        isDeprecated: Bool? = nil,
        isDisabled: Bool? = nil,
        missingReceipt: Bool? = nil,
        adoptionRequiresSudo: Bool? = nil,
        hasManualInstaller: Bool? = nil,
        installPathIsPackage: Bool? = nil,
        directInstallBlocker: String? = nil,
        alternativeCasks: [String]? = nil,
        incompatibleVersions: [String]? = nil,
        confidence: UpdateConfidence = .medium,
        sourceDetail: String? = nil,
        sparkleDeltas: [SparkleDelta]? = nil,
        caskInstallTarget: String? = nil,
        sparklePhasedRolloutInterval: Int? = nil,
        sparkleInstallationType: String? = nil
    ) {
        self.source = source
        self.newestShortVersion = newestShortVersion
        self.newestBundleVersion = newestBundleVersion
        self.newestBuild = newestBuild
        self.downloadURL = downloadURL
        self.sha256Hex = sha256Hex
        self.edSignature = edSignature
        self.edPublicKey = edPublicKey
        self.minimumSystemVersion = minimumSystemVersion
        self.releaseDate = releaseDate
        self.releaseNotes = releaseNotes
        self.releaseNotesURL = releaseNotesURL
        self.appStoreID = appStoreID
        self.isPrerelease = isPrerelease
        self.requiresAppleSilicon = requiresAppleSilicon
        self.maximumSystemVersion = maximumSystemVersion
        self.caskToken = caskToken
        self.gitHubOwner = gitHubOwner
        self.gitHubRepo = gitHubRepo
        self.managedUpdaterName = managedUpdaterName
        self.communityDeviceCount = communityDeviceCount
        self.communityPercentage = communityPercentage
        self.isPackage = isPackage
        self.isOutOfSync = isOutOfSync
        self.isVersionMismatch = isVersionMismatch
        self.homebrewInstalledVersion = homebrewInstalledVersion
        self.isDeprecated = isDeprecated
        self.isDisabled = isDisabled
        self.missingReceipt = missingReceipt
        self.adoptionRequiresSudo = adoptionRequiresSudo
        self.hasManualInstaller = hasManualInstaller
        self.installPathIsPackage = installPathIsPackage
        self.directInstallBlocker = directInstallBlocker
        self.alternativeCasks = alternativeCasks
        self.incompatibleVersions = incompatibleVersions
        self.confidence = confidence
        self.sourceDetail = sourceDetail
        self.sparkleDeltas = sparkleDeltas
        self.caskInstallTarget = caskInstallTarget
        self.sparklePhasedRolloutInterval = sparklePhasedRolloutInterval
        self.sparkleInstallationType = sparkleInstallationType
    }
}
