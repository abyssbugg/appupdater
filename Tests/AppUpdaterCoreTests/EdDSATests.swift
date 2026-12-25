// Sparkle EdDSA + SHA-256 verification tests (T10). Hermetic URLProtocol
// stub; real CryptoKit Ed25519 keys/signatures over fixture bytes.

import CryptoKit
import Foundation
import Testing
@testable import AppUpdaterCore

private final class EdDSABox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ initial: Value) { value = initial }
    func with<Result>(_ mutate: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return mutate(&value)
    }
}

/// Dedicated stub (not shared with DownloadTests): Swift Testing runs suites
/// in parallel, so a module-wide static stub would race across suites.
private final class EdDSAStubURLProtocol: URLProtocol {
    private static let stubBox = EdDSABox<[String: (status: Int, body: Data, headers: [String: String])]>([:])
    private static let requestBox = EdDSABox<[URL]>([])

    static func reset() {
        stubBox.with { $0 = [:] }
        requestBox.with { $0 = [] }
    }

    static func stub(_ body: Data, status: Int = 200, extraHeaders: [String: String] = [:], for urlString: String) {
        stubBox.with { $0[urlString] = (status, body, extraHeaders) }
    }

    static var recordedRequests: [URL] { requestBox.with { $0 } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        Self.requestBox.with { $0.append(url) }
        let entry = Self.stubBox.with { $0[url.absoluteString] }
        var headers = ["Content-Type": "application/octet-stream"]
        for (k, v) in entry?.headers ?? [:] { headers[k] = v }
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: entry?.status ?? 404,
            httpVersion: "HTTP/1.1",
            headerFields: headers) else { return }
        guard let client else { return }
        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if let body = entry?.body { client.urlProtocol(self, didLoad: body) }
        client.urlProtocolDidFinishLoading(self)
    }
}

@Suite(.serialized)
struct EdDSATests {
    private let fixture = Data([0x50, 0x4B, 0x03, 0x04]) + Data("eddsa fixture payload v1".utf8)
    private let url = URL(string: "https://updates.example.test/App-2.0.zip")!

    private func makeDownloader() -> UpdateDownloader {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [EdDSAStubURLProtocol.self]
        return UpdateDownloader(session: URLSession(configuration: configuration))
    }

    private func makeStagingDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-eddsa-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func keyPair() -> (publicKey: String, privateKey: Curve25519.Signing.PrivateKey) {
        let key = Curve25519.Signing.PrivateKey()
        return (key.publicKey.rawRepresentation.base64EncodedString(), key)
    }

    private func sign(_ data: Data, with key: Curve25519.Signing.PrivateKey) throws -> String {
        try key.signature(for: data).base64EncodedString()
    }

    @Test func validEdDSAOnlyDownloadVerifiesAndComputesSha256() async throws {
        EdDSAStubURLProtocol.reset()
        EdDSAStubURLProtocol.stub(fixture, extraHeaders: ["Content-Length": String(fixture.count)],
                               for: url.absoluteString)
        let (pub, priv) = keyPair()
        let sig = try sign(fixture, with: priv)
        let info = UpdateInfo(
            source: .sparkle,
            newestShortVersion: "2.0",
            downloadURL: url,
            sha256Hex: nil,
            edSignature: sig,
            edPublicKey: pub)
        let dir = try makeStagingDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let result = try await makeDownloader().downloadAndVerify(from: info, into: dir)

        #expect(result.edSignatureVerified == true)
        #expect(result.expectedSha256Hex == nil)
        #expect(result.computedSha256Hex == (try Checksum.sha256Hex(ofFile: result.stagedURL)))
    }

    @Test func tamperedArtifactFailsEdDSAAndLeavesNoPartialFile() async throws {
        EdDSAStubURLProtocol.reset()
        var tampered = fixture
        tampered[4] ^= 0xFF
        EdDSAStubURLProtocol.stub(tampered, extraHeaders: ["Content-Length": String(tampered.count)],
                               for: url.absoluteString)
        let (pub, priv) = keyPair()
        let sig = try sign(fixture, with: priv)
        let info = UpdateInfo(
            source: .sparkle,
            newestShortVersion: "2.0",
            downloadURL: url,
            sha256Hex: nil,
            edSignature: sig,
            edPublicKey: pub)
        let dir = try makeStagingDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        do {
            _ = try await makeDownloader().downloadAndVerify(from: info, into: dir)
            Issue.record("expected edSignatureInvalid")
        } catch let error as InstallerError {
            guard case .edSignatureInvalid(let reason) = error else {
                Issue.record("expected edSignatureInvalid, got \(error)")
                return
            }
            #expect(reason.contains("does not verify"))
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty)
    }

    @Test func missingSignatureOrPublicKeyIsRefused() async throws {
        EdDSAStubURLProtocol.reset()
        EdDSAStubURLProtocol.stub(fixture, for: url.absoluteString)
        let (pub, priv) = keyPair()
        let sig = try sign(fixture, with: priv)
        let dir = try makeStagingDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let missingKey = UpdateInfo(
            source: .sparkle, newestShortVersion: "2.0", downloadURL: url,
            sha256Hex: nil, edSignature: sig, edPublicKey: nil)
        do {
            _ = try await makeDownloader().downloadAndVerify(from: missingKey, into: dir)
            Issue.record("expected edSignatureMissing")
        } catch let error as InstallerError {
            guard case .edSignatureMissing(let what) = error else {
                Issue.record("expected edSignatureMissing, got \(error)")
                return
            }
            #expect(what == "SUPublicEDKey")
        }

        let missingSig = UpdateInfo(
            source: .sparkle, newestShortVersion: "2.0", downloadURL: url,
            sha256Hex: nil, edSignature: nil, edPublicKey: pub)
        do {
            _ = try await makeDownloader().downloadAndVerify(from: missingSig, into: dir)
            Issue.record("expected edSignatureMissing")
        } catch let error as InstallerError {
            guard case .edSignatureMissing(let what) = error else {
                Issue.record("expected edSignatureMissing, got \(error)")
                return
            }
            #expect(what == "sparkle:edSignature")
        }
    }

    @Test func bothSha256AndEdDSAVerifyAndTamperedSignatureStillRefused() async throws {
        EdDSAStubURLProtocol.reset()
        EdDSAStubURLProtocol.stub(fixture, for: url.absoluteString)
        let (pub, priv) = keyPair()
        let goodSig = try sign(fixture, with: priv)
        let sha = SHA256.hash(data: fixture).map { String(format: "%02x", $0) }.joined()
        let dir = try makeStagingDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let good = UpdateInfo(
            source: .sparkle, newestShortVersion: "2.0", downloadURL: url,
            sha256Hex: sha, edSignature: goodSig, edPublicKey: pub)
        let result = try await makeDownloader().downloadAndVerify(from: good, into: dir)
        #expect(result.edSignatureVerified == true)
        #expect(result.expectedSha256Hex == sha)

        let (_, otherPriv) = keyPair()
        let wrongSig = try sign(fixture, with: otherPriv)
        let bad = UpdateInfo(
            source: .sparkle, newestShortVersion: "2.0", downloadURL: url,
            sha256Hex: sha, edSignature: wrongSig, edPublicKey: pub)
        do {
            _ = try await makeDownloader().downloadAndVerify(from: bad, into: dir)
            Issue.record("expected edSignatureInvalid")
        } catch let error as InstallerError {
            guard case .edSignatureInvalid = error else {
                Issue.record("expected edSignatureInvalid, got \(error)")
                return
            }
        }
    }

    @Test func plannerAllowsEdDSAOnlyAndRefusesNoProof() throws {
        let app = InstalledApp(
            bundleIdentifier: "com.example.app", name: "App",
            path: "/Applications/App.app", shortVersion: "1.0")
        let (pub, priv) = keyPair()
        let sig = try sign(fixture, with: priv)
        let edOnly = UpdateInfo(
            source: .sparkle, newestShortVersion: "2.0", downloadURL: url,
            sha256Hex: nil, edSignature: sig, edPublicKey: pub)
        let plan = try InstallPlanner().plan(app: app, update: edOnly)
        #expect(plan.kind == .zip)
        #expect(plan.warnings.contains { $0.contains("EdDSA") })

        let noProof = UpdateInfo(
            source: .sparkle, newestShortVersion: "2.0", downloadURL: url, sha256Hex: nil)
        #expect(throws: InstallerError.self) {
            _ = try InstallPlanner().plan(app: app, update: noProof)
        }
    }
}
