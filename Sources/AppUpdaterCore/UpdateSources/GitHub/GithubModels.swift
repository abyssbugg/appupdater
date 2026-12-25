// GitHub Releases source models: validated repo ref, rate-limit error,
// ETag cache store, and the tolerant asset record.

import Foundation

// MARK: - RepoRef

/// A validated GitHub repository reference (`owner`/`repo`).
///
/// Valid slug characters are alphanumerics plus `-`, `_`, `.` in BOTH parts,
/// and both parts must be non-empty. Construction is via the failable
/// `validated(owner:repo:)` helper — invalid input yields nil, never a
/// half-formed reference that would build a broken API URL later.
public struct RepoRef: Sendable, Hashable {
    public let owner: String
    public let repo: String

    /// Cache-key form used by the ETag store ("<owner>/<repo>" keys).
    public var slug: String { owner + "/" + repo }

    private init(owner: String, repo: String) {
        self.owner = owner
        self.repo = repo
    }

    /// The exact slug alphabet admitted by this lane (ASCII alphanumerics,
    /// `-`, `_`, `.` — Updatest's regex shape), as a scalar set.
    private static let slugScalars = CharacterSet(charactersIn:
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._")

    /// Failable construction: both parts must be non-empty and contain only
    /// valid GitHub slug characters. Anything else → nil (honest rejection).
    public static func validated(owner: String, repo: String) -> RepoRef? {
        guard !owner.isEmpty, !repo.isEmpty else { return nil }
        let valid = owner.unicodeScalars.allSatisfy(slugScalars.contains)
            && repo.unicodeScalars.allSatisfy(slugScalars.contains)
        guard valid else { return nil }
        return RepoRef(owner: owner, repo: repo)
    }
}

// MARK: - Rate-limit error

/// Thrown ONLY for the 403 + `X-RateLimit-Remaining == "0"` honesty rule.
/// `String(describing:)` renders the verbatim brief message, which is exactly
/// how `UpdateCheckEngine.failures` surfaces it (`String(describing: error)`).
public struct GithubRateLimitError: Error, Sendable, CustomStringConvertible {
    /// "owner/repo" of the rate-limited releases/latest request.
    public let repoSlug: String

    public init(repoSlug: String) {
        self.repoSlug = repoSlug
    }

    /// Verbatim honest message (brief-locked, em dash included).
    public var description: String {
        "GitHub API rate limit exhausted (403) — releases/latest for '\(repoSlug)'"
    }
}

// MARK: - ETag cache

/// Persisted ETag cache content, Updatest-schema (see the file header).
/// `responses` stores each cached release body VERBATIM as a JSON string
/// value (byte-exact round-trip; see the header note for why not an object).
struct GithubEtagCache: Codable, Sendable, Equatable {
    var etags: [String: String] = [:]
    var responses: [String: String] = [:]
}

/// File-backed ETag store: `<directory>/github_etag_cache.json`.
///
/// Load tolerates a corrupt/unreadable file by returning nil (the cache then
/// self-heals on the next 200 persist); persist is atomic (unique staging
/// file in the target directory + same-volume `replaceItemAt`/`moveItem`
/// swap) so a failure anywhere before the swap leaves the previous good file
/// untouched. Store instances hold no state of their own — two instances on
/// the same directory read/write the same file, which is exactly the
/// "persisted across store instances" property.
struct GithubEtagStore {
    /// The Updatest cache file name, brief-locked.
    static let fileName = "github_etag_cache.json"

    let fileURL: URL

    init(directory: URL) {
        self.fileURL = directory.appendingPathComponent(Self.fileName)
    }

    func load() -> GithubEtagCache? {
        guard let data = try? Data(contentsOf: fileURL),
              let cache = try? JSONDecoder().decode(GithubEtagCache.self, from: data) else {
            return nil // unreadable/corrupt cache → treat as none; next 200 rebuilds it
        }
        return cache
    }

    func persist(_ cache: GithubEtagCache) throws {
        let data = try JSONEncoder().encode(cache)
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let staging = dir.appendingPathComponent(Self.fileName + ".staging-" + UUID().uuidString)
        guard FileManager.default.createFile(atPath: staging.path, contents: data) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: staging.path])
        }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.replaceItemAt(fileURL, withItemAt: staging)
        } else {
            try FileManager.default.moveItem(at: staging, to: fileURL)
        }
    }
}

// MARK: - Asset record

/// One release asset; both fields may be absent (decoding stays tolerant —
/// untyped assets are simply never eligible for the pick). Internal so the
/// static pick helpers stay unit-testable in hermetic suites.
struct GithubAssetRecord: Decodable, Sendable {
    let name: String?
    let browserDownloadUrl: String?
    let digest: String?

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadUrl = "browser_download_url"
        case digest
    }
}
