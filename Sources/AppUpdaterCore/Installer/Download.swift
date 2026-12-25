// Download tier of the installer: user-space streaming download with the
// LOCKED security floor baked in (AGENTS.md decision 6 — HTTPS-only; sha256
// verified before any replace; no http fallback, ever).
//
// Policy summary (mirrors MacUpdater's HTTPDownloader +
// SecurityDisallowHTTPConnections / SecurityDisallowUnexpectedChecksum in
// user space, per docs/MACUPDATER-BREAKDOWN.md §1.5 step 2–3):
//
//   - Fail-fast preflight BEFORE any network attempt: nil downloadURL →
//     .unsupportedArtifact; non-https scheme → .httpsRequired; unmapped file
//     extension → .unsupportedArtifact; missing sha256 → .sha256Missing.
//     Refusals therefore never touch the network.
//   - Streaming to disk: the response is consumed as an async byte sequence
//     and flushed to a FileHandle in fixed chunks — the whole artifact is
//     never buffered in memory. The sha256 digest is computed WHILE writing,
//     chunk by chunk (CryptoKit Insecure.SHA256).
//   - If the response carries Content-Length, the received byte count is
//     cross-checked afterwards (mismatch → transport error).
//   - Zip artifacts must start with the PK\x03\x04 signature. DMG honesty:
//     DMGs carry NO leading magic — only the extension is checked here;
//     DMG authenticity is confirmed at MOUNT time by the deploy lane.
//   - MISSING EdDSA install-path decision (documented, deliberate): an update
//     without a sha256 is refused outright with InstallerError.sha256Missing.
//     Sparkle EdDSA verification is Phase 5's job and is NOT active in the v1
//     installer, so a source-provided digest is the only acceptable proof.
//   - Error surfaces: InstallerError is the FROZEN artifact-semantics contract
//     (InstallModels.swift); transport failures (non-2xx status, mid-stream
//     drops, Content-Length mismatch, no HTTP response) therefore surface as
//     URLError(.badServerResponse) with honest descriptions. No transport case
//     is added to the frozen enum from this lane.
//   - Cleanup discipline: any failure AFTER the staging file is created
//     deletes it — no half-artifacts are left behind. Non-2xx statuses throw
//     before the file exists at all, leaving the staging directory untouched.

import CryptoKit
import Foundation

/// Progress report for one download attempt.
public struct DownloadProgress: Sendable, Equatable {
    public let bytesReceived: Int64
    public let totalBytes: Int64?
    public let attempt: Int

    public init(bytesReceived: Int64, totalBytes: Int64?, attempt: Int) {
        self.bytesReceived = bytesReceived
        self.totalBytes = totalBytes
        self.attempt = attempt
    }

    public var fractionCompleted: Double? {
        guard let totalBytes, totalBytes > 0 else { return nil }
        return min(1.0, Double(bytesReceived) / Double(totalBytes))
    }
}

private enum TransientDownloadFailure: Error {
    case http(status: Int, url: String)
    case contentLength(declared: Int64, received: Int64, status: Int, url: String)
    case resetPartial

    var asURLError: URLError {
        switch self {
        case .http(let status, let url):
            return URLError(.badServerResponse, userInfo: [
                NSLocalizedDescriptionKey: "HTTP \(status) status not accepted for \(url)",
            ])
        case .contentLength(let declared, let received, let status, let url):
            return URLError(.badServerResponse, userInfo: [
                NSLocalizedDescriptionKey: "HTTP \(status) content-length mismatch: declared \(declared) bytes, received \(received) for \(url)",
            ])
        case .resetPartial:
            return URLError(.badServerResponse, userInfo: [
                NSLocalizedDescriptionKey: "HTTP 416 range not satisfiable — restarting download",
            ])
        }
    }
}

/// Downloads an update artifact into a staging directory and verifies it
/// against the source-provided sha256 (and the zip magic for zips).
public struct UpdateDownloader: Sendable {

    private let session: URLSession
    private let maxAttempts: Int
    private let retryBaseDelay: TimeInterval

    /// Injectable for testing (hermetic URLSessionConfiguration +
    /// URLProtocol stubs); default `.shared` — mirrors CaskSource's seam.
    public init(
        session: URLSession = .shared,
        maxAttempts: Int = 3,
        retryBaseDelay: TimeInterval = 0.5
    ) {
        self.session = session
        self.maxAttempts = max(1, maxAttempts)
        self.retryBaseDelay = max(0, retryBaseDelay)
    }

    private static let userAgent = "AppUpdater/0.1 (macOS)"
    /// Stream-buffer size: bytes accumulate here before flushing to disk.
    private static let streamChunkSize = 1_048_576 // 1 MiB
    /// Zip signature bytes — the sanity gate for .zip artifacts.
    private static let zipMagic = Data([0x50, 0x4B, 0x03, 0x04]) // "PK\x03\x04"
    /// Flat packages (`.pkg`) are xar archives — leading magic "xar!".
    /// (Bundle-style pkg payloads are still caught here; the command-staging
    /// step additionally tells the owner exactly which file will be installed.)
    private static let pkgMagic = Data([0x78, 0x61, 0x72, 0x21]) // "xar!"

    /// Streams `update`'s artifact into `dir` and verifies it. On success
    /// returns the staged file; on any verified failure the staging file is
    /// removed. The order of checks decides which error wins when several
    /// policy violations coexist — earlier refusals never make a request:
    ///
    ///   1. nil downloadURL              → InstallerError.unsupportedArtifact
    ///   2. non-https scheme             → InstallerError.httpsRequired (no request)
    ///   3. unmapped file extension      → InstallerError.unsupportedArtifact (no request)
    ///   4. no sha256 AND no EdDSA proof → InstallerError.sha256Missing   (no request)
    ///   5. non-2xx HTTP status (404…)   → URLError(.badServerResponse)    (file never created)
    ///   6. Content-Length ≠ received    → URLError(.badServerResponse)    (file removed)
    ///   7. digest mismatch              → InstallerError.sha256Mismatch   (file removed)
    ///   8. EdDSA invalid                → InstallerError.edSignatureInvalid (file removed)
    ///   9. zip NOT starting PK\x03\x04 / pkg NOT starting "xar!"
    ///                                 → InstallerError.magicMismatch   (file removed)
    ///
    /// Reliability (T13): transient network/5xx/429/408 failures retry with
    /// exponential backoff; a partial file is resumed with an HTTP Range
    /// request when the server answers 206. Verification failures are never
    /// retried. Progress is reported per flushed chunk.
    public func downloadAndVerify(
        from update: UpdateInfo,
        into dir: URL,
        progress: (@Sendable (DownloadProgress) -> Void)? = nil
    ) async throws -> DownloadedUpdate {
        guard let url = update.downloadURL else {
            throw InstallerError.unsupportedArtifact(reason: "missing download URL")
        }
        guard url.scheme?.lowercased() == "https" else {
            throw InstallerError.httpsRequired(url: url.absoluteString)
        }
        // ONE kind resolver for plan AND execution: `InstallPlanner.kind(from:)`
        // (path extension, else a query-string hint for extensionless URLs such
        // as Warp's `…/download/brew?…&package=dmg`). Before 2026-10-30 the
        // downloader read only the path extension, so a plan the planner
        // accepted was refused here at execution time. `kindFromExtension`
        // stays the source of the honest refusal message when neither yields.
        let kind = try InstallPlanner.kind(from: url) ?? Self.kindFromExtension(url: url)

        // Digest comparisons are case-insensitive hex: normalize BOTH sides
        // before comparing whatever formatting the source used.
        let expectedHex = Checksum.normalizeHex(update.sha256Hex ?? "")
        let edSignature = update.edSignature?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let edPublicKey = update.edPublicKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasEdDSA = !edSignature.isEmpty && !edPublicKey.isEmpty
        guard !expectedHex.isEmpty || hasEdDSA else {
            if !edSignature.isEmpty || !edPublicKey.isEmpty {
                throw InstallerError.edSignatureMissing(
                    what: edSignature.isEmpty ? "sparkle:edSignature" : "SUPublicEDKey")
            }
            throw InstallerError.sha256Missing(what: update.source.rawValue)
        }

        let stagedURL = dir.appendingPathComponent(Self.stagedFilename(from: url, kind: kind))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: stagedURL)

        var lastError: Error = InstallerError.unsupportedArtifact(reason: "download did not run")
        let attempts = max(1, maxAttempts)
        for attempt in 1...attempts {
            do {
                let context = AttemptContext(
                    url: url,
                    kind: kind,
                    stagedURL: stagedURL,
                    expectedHex: expectedHex,
                    edSignature: edSignature,
                    edPublicKey: edPublicKey,
                    hasEdDSA: hasEdDSA,
                    progress: progress)
                return try await attemptDownload(context, attempt: attempt)
            } catch {
                lastError = error
                let transient = Self.isTransient(error)
                if transient, attempt < attempts {
                    if case TransientDownloadFailure.resetPartial = error {
                        try? FileManager.default.removeItem(at: stagedURL)
                    }
                    let delay = retryBaseDelay * pow(2.0, Double(attempt - 1))
                    if delay > 0 {
                        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    }
                    continue
                }
                try? FileManager.default.removeItem(at: stagedURL)
                throw Self.finalError(from: error)
            }
        }
        try? FileManager.default.removeItem(at: stagedURL)
        throw Self.finalError(from: lastError)
    }

    private struct AttemptContext: Sendable {
        let url: URL
        let kind: InstallKind
        let stagedURL: URL
        let expectedHex: String
        let edSignature: String
        let edPublicKey: String
        let hasEdDSA: Bool
        let progress: (@Sendable (DownloadProgress) -> Void)?
    }

    private func attemptDownload(
        _ context: AttemptContext,
        attempt: Int
    ) async throws -> DownloadedUpdate {
        let url = context.url
        let kind = context.kind
        let stagedURL = context.stagedURL
        let expectedHex = context.expectedHex
        let edSignature = context.edSignature
        let edPublicKey = context.edPublicKey
        let hasEdDSA = context.hasEdDSA
        let progress = context.progress
        let existingSize = (try? FileManager.default.attributesOfItem(
            atPath: stagedURL.path)[.size] as? NSNumber)?.int64Value ?? 0
        var request = URLRequest(url: url)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        if existingSize > 0 {
            request.setValue("bytes=\(existingSize)-", forHTTPHeaderField: "Range")
        }

        let (stream, response) = try await session.bytes(for: request, delegate: HTTPSOnlyRedirectDelegate())
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        if let finalURL = http.url, finalURL.scheme?.lowercased() != "https" {
            throw InstallerError.httpsRequired(url: finalURL.absoluteString)
        }

        let status = http.statusCode
        if status == 416 {
            throw TransientDownloadFailure.resetPartial
        }
        if status == 408 || status == 429 || (500...599).contains(status) {
            throw TransientDownloadFailure.http(status: status, url: url.absoluteString)
        }
        guard status == 200 || status == 206 else {
            throw Self.downloadFailed(status: status, url: url.absoluteString, detail: "status not accepted")
        }

        let resuming = status == 206 && existingSize > 0
        if status == 206 && existingSize == 0 {
            throw TransientDownloadFailure.resetPartial
        }
        var declaredTotal: Int64?
        if resuming {
            guard let range = http.value(forHTTPHeaderField: "Content-Range"),
                  let parsed = Self.parseContentRange(range),
                  parsed.start == existingSize else {
                throw TransientDownloadFailure.resetPartial
            }
            declaredTotal = parsed.total
        } else {
            let declared = Int64(http.value(forHTTPHeaderField: "Content-Length") ?? "") ?? -1
            declaredTotal = declared > 0 ? declared : nil
        }

        var hasher = SHA256()
        var received: Int64 = resuming ? existingSize : 0
        let handle: FileHandle
        if resuming {
            handle = try FileHandle(forWritingTo: stagedURL)
            try handle.seekToEnd()
        } else {
            try? FileManager.default.removeItem(at: stagedURL)
            FileManager.default.createFile(atPath: stagedURL.path, contents: nil)
            handle = try FileHandle(forWritingTo: stagedURL)
        }

        var chunk = Data()
        chunk.reserveCapacity(Self.streamChunkSize)
        do {
            for try await byte in stream {
                chunk.append(byte)
                if chunk.count >= Self.streamChunkSize {
                    if resuming {
                        try handle.write(contentsOf: chunk)
                    } else {
                        hasher.update(data: chunk)
                        try handle.write(contentsOf: chunk)
                    }
                    received += Int64(chunk.count)
                    progress?(DownloadProgress(
                        bytesReceived: received, totalBytes: declaredTotal, attempt: attempt))
                    chunk.removeAll(keepingCapacity: true)
                }
            }
            if !chunk.isEmpty {
                if resuming {
                    try handle.write(contentsOf: chunk)
                } else {
                    hasher.update(data: chunk)
                    try handle.write(contentsOf: chunk)
                }
                received += Int64(chunk.count)
                progress?(DownloadProgress(
                    bytesReceived: received, totalBytes: declaredTotal, attempt: attempt))
            }
            try handle.close()
        } catch {
            // Flush whatever arrived before the stream failed so the next
            // attempt can resume from the exact byte offset on disk.
            if !chunk.isEmpty {
                if resuming {
                    try? handle.write(contentsOf: chunk)
                } else {
                    hasher.update(data: chunk)
                    try? handle.write(contentsOf: chunk)
                }
                received += Int64(chunk.count)
                progress?(DownloadProgress(
                    bytesReceived: received, totalBytes: declaredTotal, attempt: attempt))
            }
            try? handle.close()
            throw error
        }

        if let declaredTotal, declaredTotal != received {
            throw TransientDownloadFailure.contentLength(
                declared: declaredTotal, received: received, status: status, url: url.absoluteString)
        }

        let actualHex: String
        if resuming {
            actualHex = try Checksum.sha256Hex(ofFile: stagedURL)
        } else {
            actualHex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        }
        if !expectedHex.isEmpty {
            guard actualHex == expectedHex else {
                throw InstallerError.sha256Mismatch(expected: expectedHex, actual: actualHex)
            }
        }
        var edVerified = false
        if hasEdDSA {
            edVerified = try Self.verifyEdDSA(
                signatureBase64: edSignature,
                publicKeyBase64: edPublicKey,
                fileURL: stagedURL)
        }

        switch kind {
        case .zip:
            try Self.verifyZipMagic(at: stagedURL)
        case .pkg:
            try Self.verifyPKGMagic(at: stagedURL)
        case .dmg:
            break
        }

        return DownloadedUpdate(
            stagedURL: stagedURL,
            kind: kind,
            expectedSha256Hex: expectedHex.isEmpty ? nil : expectedHex,
            computedSha256Hex: actualHex,
            edSignatureVerified: edVerified)
    }

    private static func parseContentRange(_ raw: String) -> (start: Int64, total: Int64?)? {
        // "bytes 100-199/200" or "bytes 100-199/*"
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard trimmed.lowercased().hasPrefix("bytes ") else { return nil }
        let body = trimmed.dropFirst("bytes ".count)
        let parts = body.split(separator: "/", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        let rangePart = parts[0].split(separator: "-", maxSplits: 1)
        guard rangePart.count == 2, let start = Int64(rangePart[0]) else { return nil }
        let total = parts[1] == "*" ? nil : Int64(parts[1])
        return (start, total)
    }

    private static func isTransient(_ error: Error) -> Bool {
        if error is TransientDownloadFailure { return true }
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .timedOut, .networkConnectionLost, .cannotConnectToHost,
             .notConnectedToInternet, .dnsLookupFailed, .dataNotAllowed,
             .internationalRoamingOff, .callIsActive, .cannotFindHost:
            return true
        default:
            return false
        }
    }

    private static func finalError(from error: Error) -> Error {
        if let transient = error as? TransientDownloadFailure {
            return transient.asURLError
        }
        return error
    }

    /// Verifies a Sparkle Ed25519 signature over the staged artifact bytes.
    /// Strict base64 shapes: 32-byte public key, 64-byte signature.
    static func verifyEdDSA(
        signatureBase64: String,
        publicKeyBase64: String,
        fileURL: URL
    ) throws -> Bool {
        guard let signatureData = Data(base64Encoded: signatureBase64), signatureData.count == 64 else {
            throw InstallerError.edSignatureInvalid(reason: "signature is not 64-byte base64")
        }
        guard let keyData = Data(base64Encoded: publicKeyBase64), keyData.count == 32 else {
            throw InstallerError.edSignatureInvalid(reason: "SUPublicEDKey is not 32-byte base64")
        }
        let publicKey: Curve25519.Signing.PublicKey
        do {
            publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: keyData)
        } catch {
            throw InstallerError.edSignatureInvalid(reason: "SUPublicEDKey is not a valid Ed25519 key")
        }
        let payload: Data
        do {
            payload = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        } catch {
            throw InstallerError.edSignatureInvalid(reason: "could not read staged artifact: \(error)")
        }
        guard publicKey.isValidSignature(signatureData, for: payload) else {
            throw InstallerError.edSignatureInvalid(reason: "Ed25519 signature does not verify against SUPublicEDKey")
        }
        return true
    }

    // MARK: - Mapping + static helpers (internal; test-visible via @testable)

    /// Artifact kind by file extension. v1 handles .dmg and .zip in user
    /// space; .pkg joined 2026-10-27 as the staged-owner-command kind
    /// (download + verify + leave staged + print the sudo command — the
    /// installer is never executed here). Anything else (tbz/tgz/bin, or no
    /// extension at all) is an honest hard error.
    static func kindFromExtension(url: URL) throws -> InstallKind {
        let filename = url.lastPathComponent.lowercased()
        let ext: String
        if let dot = filename.lastIndex(of: "."), filename.index(after: dot) < filename.endIndex {
            ext = String(filename[filename.index(after: dot)...])
        } else {
            ext = ""
        }
        switch ext {
        case "dmg":
            return .dmg
        case "zip":
            return .zip
        case "pkg":
            return .pkg
        default:
            let shown = ext.isEmpty ? "none" : ext
            throw InstallerError.unsupportedArtifact(
                reason: "file extension '\(shown)' — v1 installs .dmg and .zip in user space; "
                    + ".pkg is staged for an owner-run `sudo installer` command; "
                    + "tbz/tgz/bin are refused outright"
            )
        }
    }

    /// Staging filename: the URL's last path component (percent-decoded).
    /// A URL without a file component stages under a neutral name, which the
    /// extension gate then refuses — no extension is ever invented here.
    static func resolvedFilename(from url: URL) -> String {
        let component = url.lastPathComponent
        guard !component.isEmpty, component != "/" else { return "download.bin" }
        return component
    }

    /// The staged file name: the URL's last path component, suffixed with the
    /// resolved kind when the path itself does not already carry it (query-hint
    /// URLs: `…/download/brew?package=dmg` → `brew.dmg`), so every staged
    /// artifact's extension tells downstream tools what it is.
    static func stagedFilename(from url: URL, kind: InstallKind) -> String {
        let base = resolvedFilename(from: url)
        let suffix = "." + kind.rawValue
        return base.lowercased().hasSuffix(suffix) ? base : base + suffix
    }

    /// Zip sanity check: a staged zip MUST start with PK\x03\x04. Anything
    /// else (empty file, tampered prefix, HTML error page, …) is
    /// .magicMismatch — the staged file itself is removed by the caller.
    static func verifyZipMagic(at stageURL: URL) throws {
        let handle = try FileHandle(forReadingFrom: stageURL)
        defer { try? handle.close() }
        let head = try handle.read(upToCount: zipMagic.count) ?? Data()
        guard head.starts(with: zipMagic) else {
            throw InstallerError.magicMismatch(reason: "staged zip does not start with the PK\\x03\\x04 signature")
        }
    }

    /// DMG sanity check: a UDIF disk image ends with a 512-byte `koly` trailer
    /// (the last 512 bytes start with "koly"). Anything else (empty file, HTML
    /// error page, truncated download) is .magicMismatch — the staged file is
    /// removed by the caller. This is the trailing-bytes counterpart to the
    /// zip/pkg leading-magic checks (Updatest DirectInstallAccess parity).
    static func verifyDMGMagic(at stageURL: URL) throws {
        let handle = try FileHandle(forReadingFrom: stageURL)
        defer { try? handle.close() }
        let size = try handle.seekToEnd()
        guard size >= 512 else {
            throw InstallerError.magicMismatch(
                reason: "staged dmg is too small to carry a UDIF koly trailer (\(size) bytes)")
        }
        try handle.seek(toOffset: size - 512)
        let trailer = try handle.read(upToCount: 512) ?? Data()
        guard trailer.starts(with: Data("koly".utf8)) else {
            throw InstallerError.magicMismatch(
                reason: "staged dmg does not end with the UDIF koly trailer")
        }
    }

    /// Pkg sanity check: a flat package is a xar archive and MUST start with
    /// "xar!". Anything else is .magicMismatch — the staged file is removed by
    /// the caller. (This is a byte check only; signature validation of the
    /// pkg is `pkgutil --check-signature`, which is the OWNER's step — the
    /// printed command can be reviewed before it is ever run.)
    static func verifyPKGMagic(at stageURL: URL) throws {
        let handle = try FileHandle(forReadingFrom: stageURL)
        defer { try? handle.close() }
        let head = try handle.read(upToCount: pkgMagic.count) ?? Data()
        guard head.starts(with: pkgMagic) else {
            throw InstallerError.magicMismatch(reason: "staged pkg does not start with the xar! signature")
        }
    }

    /// Honest transport-error surface (see file header): URLError carries the
    /// status + detail in its description; InstallerError stays frozen.
    private static func downloadFailed(status: Int, url: String, detail: String) -> URLError {
        URLError(.badServerResponse, userInfo: [
            NSLocalizedDescriptionKey: "download failed: HTTP \(status) from \(url) (\(detail))"
        ])
    }
}

/// Per-task redirect guard for artifact downloads (LOCKED decision 6: HTTPS
/// only). URLSession follows redirects silently by default — including an
/// https → http downgrade — so every hop is vetted here: a non-https target
/// is refused (nil = do not follow), which surfaces the 3xx itself as the
/// final response, refused by the caller's 2xx gate. No request is ever sent
/// to the downgraded URL.
final class HTTPSOnlyRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        request.url?.scheme?.lowercased() == "https" ? request : nil
    }
}
