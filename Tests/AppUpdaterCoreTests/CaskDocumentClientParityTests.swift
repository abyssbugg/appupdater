// CaskDocumentClientParityTests — the single-token cask pipeline's parity suite,
// extracted from CaskIndexTests.swift (review MF-2, 2026-11-29: the +36 F1
// regression lines pushed the file past SwiftLint's 1000-line file_length ERROR
// threshold; the client suite is self-contained and now lives beside the client
// it pins). Behavior, fixtures and docs are the verbatim suite, unchanged —
// `DocStubURLProtocol` and `userAgent` remain shared (same test target).
//
// The client's HTTPS-redirect-floor tests (review MF-3: the manual-pin fetch
// path through ManualCaskSource carries the same HTTPSOnlyRedirectDelegate
// floor as every other lookup client) live in HTTPSRedirectFloorTests.swift —
// ALL RedirectStubURLProtocol tests must share that ONE serialized suite,
// because the stub's static state is global and concurrent suites would race.

import Foundation
import Testing
@testable import AppUpdaterCore

// Single-document fixtures for CaskDocumentClient parity (CaskSource-shaped).

let firefoxDocumentJSON = """
{
  "token": "firefox",
  "name": ["Mozilla Firefox"],
  "desc": "Web browser",
  "homepage": "https://www.mozilla.org/firefox/",
  "url": "https://download-installer.cdn.mozilla.net/pub/firefox/releases/158.0.1/mac/en-US/Firefox 158.0.1.dmg",
  "version": "158.0.1",
  "sha256": "1d7aa96b51fc9110185047de18228ac87238fba5e42bba53c9d696f88878cba6",
  "artifacts": [
    {"app": ["Firefox.app"], "target": "/Applications/Firefox.app"}
  ]
}
"""

/// Legacy shapes in one document: `name` STRING, `sha256` OBJECT, app artifact
/// rendered as a bare string — all occur across cask-schema versions.
let torLegacyShapesJSON = """
{
  "token": "tor-browser",
  "name": "Tor Browser",
  "homepage": "https://www.torproject.org/",
  "url": "https://dist.torproject.org/torbrowser/14.0.6/Tor Browser.dmg",
  "version": "14.0.6",
  "sha256": {"string": "9396f43b01a7a5c0330ad3f3b554e83fd8e35a4d1a25d4b6b80f9b09cb19f7bb", "algorithm": "sha256"},
  "artifacts": [{"app": "Tor Browser.app"}]
}
"""

/// Document with the `version` KEY ABSENT (older-shape simulation) — never
/// synthesize a version.
let versionlessDocumentJSON = """
{
  "token": "firefox",
  "name": ["Mozilla Firefox"],
  "homepage": "https://www.mozilla.org/firefox/",
  "url": "https://example.com/firefox.dmg",
  "sha256": "1d7aa96b51fc9110185047de18228ac87238fba5e42bba53c9d696f88878cba6",
  "artifacts": [{"app": ["Firefox.app"]}]
}
"""

@Suite(.serialized)
struct CaskDocumentClientTests {

    private func makeClient() -> CaskDocumentClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DocStubURLProtocol.self]
        return CaskDocumentClient(session: URLSession(configuration: configuration))
    }

    private let firefoxApp = InstalledApp(
        bundleIdentifier: "org.mozilla.firefox",
        name: "Firefox",
        path: "/Applications/Firefox.app")
    private let torApp = InstalledApp(
        bundleIdentifier: "org.torproject.torbrowser",
        name: "Tor Browser",
        path: "/Applications/Tor Browser.app")

    // (22) Parity happy path: 200 + artifact-valid document → .info with the
    // exact CaskSource.fetchUpdateInfo field mapping, one request, identifying
    // User-Agent.
    @Test func clientParityHappyPath() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub(firefoxDocumentJSON, forToken: "firefox")
        let client = makeClient()

        let outcome = try await client.lookup(token: "firefox", for: firefoxApp)
        guard case .info(let info) = outcome else {
            Issue.record("expected .info, got \(outcome)")
            return
        }
        #expect(info.source == .cask)
        #expect(info.newestShortVersion == "158.0.1")
        #expect(info.newestBundleVersion == nil)
        #expect(info.downloadURL?.absoluteString == "https://download-installer.cdn.mozilla.net/pub/firefox/releases/158.0.1/mac/en-US/Firefox%20158.0.1.dmg")
        #expect(info.sha256Hex == "1d7aa96b51fc9110185047de18228ac87238fba5e42bba53c9d696f88878cba6")
        #expect(info.releaseNotes == "https://www.mozilla.org/firefox/")
        #expect(info.confidence == .medium)
        #expect(info.sourceDetail == "Homebrew cask metadata is public but self-attested (sha256 lives in the same unsigned JSON).")

        #expect(DocStubURLProtocol.requests == 1)
        #expect(DocStubURLProtocol.lastRecordedUserAgent == userAgent)
    }

    // (22b) Parity: ",build"-suffixed cask version → marketing version only,
    // build suffix carried as newestBuild — the exact CaskSource/CaskIndexSource
    // mapping (F1 fix, 2026-11-29: the raw version used to flow through).
    @Test func clientBuildSuffixNormalizesMarketingVersion() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub(firefoxDocumentJSON.replacingOccurrences(
            of: "\"version\": \"158.0.1\"", with: "\"version\": \"3.11.234,92c83011d1\""), forToken: "firefox")
        let client = makeClient()

        let outcome = try await client.lookup(token: "firefox", for: firefoxApp)
        guard case .info(let info) = outcome else {
            Issue.record("expected .info, got \(outcome)")
            return
        }
        #expect(info.newestShortVersion == "3.11.234")
        #expect(info.newestBuild == "92c83011d1")
    }

    // (22c) Parity: channel label inside a version component (Warp-class
    // "stable_NN") is stripped — the SAME release as the plain-number Info.plist
    // value; newestBuild stays nil (no comma present).
    @Test func clientStableChannelLabelStripped() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub(firefoxDocumentJSON.replacingOccurrences(
            of: "\"version\": \"158.0.1\"", with: "\"version\": \"0.2026.10.21.08.25.stable_02\""), forToken: "firefox")
        let client = makeClient()

        let outcome = try await client.lookup(token: "firefox", for: firefoxApp)
        guard case .info(let info) = outcome else {
            Issue.record("expected .info, got \(outcome)")
            return
        }
        #expect(info.newestShortVersion == "0.2026.10.21.08.25.02")
        #expect(info.newestBuild == nil)
    }

    // (23) Parity: unknown token → HTTP 404 → .notFound (the alias-retry trigger,
    // for whoever swaps this client into CaskSource internals).
    @Test func clientNotFound404() async throws {
        DocStubURLProtocol.reset() // nothing registered → 404 everywhere
        let client = makeClient()

        let outcome = try await client.lookup(token: "no-such-token", for: firefoxApp)
        guard case .notFound = outcome else {
            Issue.record("expected .notFound, got \(outcome)")
            return
        }
    }

    // (24) Parity: artifact mismatch (the document is for a different app) →
    // .noResult, never a misattributed claim.
    @Test func clientArtifactMismatchNoResult() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub(firefoxDocumentJSON, forToken: "misattributed")
        let client = makeClient()

        let sparkleApp = InstalledApp(
            bundleIdentifier: "org.sparkle-project.SparkleTest",
            name: "Sparkle",
            path: "/Applications/Sparkle.app")
        let outcome = try await client.lookup(token: "misattributed", for: sparkleApp)
        guard case .noResult = outcome else {
            Issue.record("expected .noResult for artifact mismatch, got \(outcome)")
            return
        }
    }

    // (25) Parity: document WITHOUT a `version` key → .noResult, never synthesize.
    @Test func clientNoVersionNoResult() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub(versionlessDocumentJSON, forToken: "firefox")
        let client = makeClient()

        let outcome = try await client.lookup(token: "firefox", for: firefoxApp)
        guard case .noResult = outcome else {
            Issue.record("expected .noResult for missing version, got \(outcome)")
            return
        }
    }

    // (26) Parity: empty body with 200 (proxy/gateway answer) → .noResult.
    @Test func clientEmptyBodyNoResult() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub("", forToken: "firefox")
        let client = makeClient()

        let outcome = try await client.lookup(token: "firefox", for: firefoxApp)
        guard case .noResult = outcome else {
            Issue.record("expected .noResult for empty body, got \(outcome)")
            return
        }
    }

    // (27) Parity: malformed JSON → .noResult (honest nil; the frozen `throws` is
    // never violated).
    @Test func clientMalformedJSONNoResult() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub("{\"token\": \"firefox\", \"versio", forToken: "firefox")
        let client = makeClient()

        let outcome = try await client.lookup(token: "firefox", for: firefoxApp)
        guard case .noResult = outcome else {
            Issue.record("expected .noResult for malformed JSON, got \(outcome)")
            return
        }
    }

    // (28) Parity: non-404 server error → .noResult (stays an honest nil).
    @Test func clientServerErrorNoResult() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub("{\"message\": \"down\"}", status: 500, forToken: "firefox")
        let client = makeClient()

        let outcome = try await client.lookup(token: "firefox", for: firefoxApp)
        guard case .noResult = outcome else {
            Issue.record("expected .noResult for HTTP 500, got \(outcome)")
            return
        }
    }

    // (29) Parity: the documented shape variants decode tolerantly — `name` as a
    // STRING, `sha256` as a {"string": …} OBJECT, and the app artifact as a bare
    // string — plus the literal-space URL fallback rides along.
    @Test func clientTolerantShapesInfo() async throws {
        DocStubURLProtocol.reset()
        DocStubURLProtocol.stub(torLegacyShapesJSON, forToken: "tor-browser")
        let client = makeClient()

        let outcome = try await client.lookup(token: "tor-browser", for: torApp)
        guard case .info(let info) = outcome else {
            Issue.record("expected .info for tolerant shapes, got \(outcome)")
            return
        }
        #expect(info.newestShortVersion == "14.0.6")
        #expect(info.sha256Hex == "9396f43b01a7a5c0330ad3f3b554e83fd8e35a4d1a25d4b6b80f9b09cb19f7bb") // object shape
        #expect(info.downloadURL?.absoluteString == "https://dist.torproject.org/torbrowser/14.0.6/Tor%20Browser.dmg") // space fallback
        #expect(info.releaseNotes == "https://www.torproject.org/")
    }
}
