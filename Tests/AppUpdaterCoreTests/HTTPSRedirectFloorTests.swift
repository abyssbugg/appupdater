// HTTPSRedirectFloorTests — F4 (2026-11-29 audit): the HTTPS-only floor across
// REDIRECTS now covers every LOOKUP client, not only the artifact downloader.
//
// Three test layers, each proving a distinct fact (honest about what each can
// prove hermetically):
//
// 1. DELEGATE UNIT TESTS — `HTTPSOnlyRedirectDelegate` refuses a non-https
//    hop (returns nil) and approves an https hop (returns the request). This
//    pins the refusal SEMANTICS every lookup call site now passes to its
//    session, deterministically.
// 2. APPROVED-REDIRECT END-TO-END — with the delegate wired, an https→https
//    redirect IS followed through the URLProtocol stub and the claim parses
//    from the second URL (the delegate gates the SCHEME, not the host).
// 3. CLIENT STATUS HANDLING — a 3xx delivered as the FINAL response (what a
//    refused hop leaves behind) lands in each client's documented honest-nil
//    path; the downgraded URL is never fetched.
//
// STUB NOTE: the stub deliberately does NOT simulate the redirect with
// `wasRedirectedTo` for the refusal cases. On this SDK, `urlProtocolDidFinish
// Loading` after `wasRedirectedTo` TRAPS CFNetwork (signal 5) when the session
// delegate refuses the hop in the `data(for:delegate:)` path, and WITHOUT it
// the refused-hop completion is racy (one suite run hung a task to its 60 s
// request timeout; another delivered an empty body). The downloader's
// `bytes(for:delegate:)` path tolerates the combination — that is where the
// end-to-end refusal is proven (DownloadTests' redirect suite, unchanged). The
// Swift Testing layer here pins everything else: delegate semantics + client
// outcomes + approved redirects. Swift Testing only (XCTest discovery is
// broken on this toolchain).

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct HTTPSRedirectFloorTests {

    // MARK: - Stub (per-URL bodies + request recording; 3xx as plain final response)

    /// Locked mutable-state box (DocStubBox pattern, CaskIndexTests): Swift 6
    /// rejects raw static `var` as non-concurrency-safe global state.
    final class StubBox<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Value

        init(_ initial: Value) { value = initial }

        func with<Result>(_ mutate: (inout Value) -> Result) -> Result {
            lock.lock()
            defer { lock.unlock() }
            return mutate(&value)
        }
    }

    final class RedirectStubURLProtocol: URLProtocol {
        struct StubResponse: Sendable {
            let status: Int
            let body: Data?
        }

        private static let stubBox = StubBox<[String: StubResponse]>([:])
        private static let redirectBox = StubBox<[String: String]>([:])
        private static let requestBox = StubBox<[String]>([])

        static func reset() {
            stubBox.with { stubs in stubs = [:] }
            redirectBox.with { redirects in redirects = [:] }
            requestBox.with { recorded in recorded = [] }
        }

        static func stub(_ body: String, status: Int = 200, forURL url: String) {
            stubBox.with { stubs in
                stubs[url] = StubResponse(status: status, body: Data(body.utf8))
            }
        }

        /// Registers a 302 from `fromURL` to `toURL` (approved-follow tests
        /// only — see the header for why refusal tests do NOT use this).
        static func redirect(from fromURL: String, to toURL: String) {
            redirectBox.with { redirects in redirects[fromURL] = toURL }
        }

        /// Every URL this protocol actually served.
        static var fetchedURLs: [String] {
            requestBox.with { recorded in recorded }
        }

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        /// Mandatory no-op (CFNetwork invokes stopLoading during teardown; an
        /// abstract-class crash here kills the whole run — gotcha ledger).
        override func stopLoading() {}

        override func startLoading() {
            guard let url = request.url else { return }
            Self.requestBox.with { recorded in recorded.append(url.absoluteString) }
            let absolute = url.absoluteString

            // Approved-follow path: 302 via wasRedirectedTo + the REQUIRED
            // urlProtocolDidFinishLoading (DownloadTests parity — proven to
            // pass consistently when the delegate APPROVES the hop; refusals
            // trap, which is why layer 3 serves the 3xx as a plain response).
            if let target = Self.redirectBox.with({ redirects in redirects[absolute] }),
               let targetURL = URL(string: target),
               let redirectResponse = HTTPURLResponse(
                url: url, statusCode: 302, httpVersion: "HTTP/1.1",
                headerFields: ["Location": target, "Content-Length": "0"]),
               let client {
                client.urlProtocol(
                    self,
                    wasRedirectedTo: URLRequest(url: targetURL),
                    redirectResponse: redirectResponse)
                client.urlProtocolDidFinishLoading(self)
                return
            }

            let stub = Self.stubBox.with { stubs in stubs[absolute] }
            let response = HTTPURLResponse(
                url: url,
                statusCode: stub?.status ?? 404,
                httpVersion: "HTTP/1.1",
                headerFields: stub.map { _ in ["Content-Type": "application/json"] } ?? [:]
            )
            guard let response, let client else { return }
            client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if let body = stub?.body { client.urlProtocol(self, didLoad: body) }
            client.urlProtocolDidFinishLoading(self)
        }
    }

    private func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RedirectStubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func makeTempDir(_ leaf: String) throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-redirect-\(UUID().uuidString)")
            .appendingPathComponent(leaf, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private static let insecureTarget = "http://insecure.example/downgraded"

    // MARK: - Layer 1: the delegate's refusal semantics (the shared pin)

    /// A suspended (never resumed) data task is only a handle for the delegate
    /// callback's `task` parameter — nothing connects.
    private static func suspendedTask(for url: URL) -> URLSessionTask {
        URLSession.shared.dataTask(with: URLRequest(url: url))
    }

    @Test func delegateRefusesNonHTTPSTarget() async throws {
        let delegate = HTTPSOnlyRedirectDelegate()
        let startURL = try #require(URL(string: "https://start.example/a"))
        let redirectResponse = try #require(HTTPURLResponse(
            url: startURL, statusCode: 302,
            httpVersion: "HTTP/1.1", headerFields: ["Location": Self.insecureTarget]))
        let newRequest = URLRequest(url: try #require(URL(string: Self.insecureTarget)))

        let decision = await delegate.urlSession(
            URLSession.shared,
            task: Self.suspendedTask(for: startURL),
            willPerformHTTPRedirection: redirectResponse,
            newRequest: newRequest)

        #expect(decision == nil, "a non-https hop must be refused (nil = do not follow)")
    }

    @Test func delegateApprovesHTTPSTarget() async throws {
        let delegate = HTTPSOnlyRedirectDelegate()
        let startURL = try #require(URL(string: "https://start.example/a"))
        let httpsTarget = "https://mirror.example/b"
        let redirectResponse = try #require(HTTPURLResponse(
            url: startURL, statusCode: 302,
            httpVersion: "HTTP/1.1", headerFields: ["Location": httpsTarget]))
        let newRequest = URLRequest(url: try #require(URL(string: httpsTarget)))

        let decision = await delegate.urlSession(
            URLSession.shared,
            task: Self.suspendedTask(for: startURL),
            willPerformHTTPRedirection: redirectResponse,
            newRequest: newRequest)

        #expect(decision?.url?.absoluteString == httpsTarget,
                "an https hop is approved (scheme gate, not a host gate)")
    }

    // MARK: - Layer 2: approved https→https redirects end to end

    @Test func caskSourceFollowsHTTPSRedirectAndParsesClaim() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.redirect(
            from: "https://formulae.brew.sh/api/cask/firefox.json",
            to: "https://cdn.example/firefox.json")
        RedirectStubURLProtocol.stub(Self.caskDocumentBody, forURL: "https://cdn.example/firefox.json")
        let source = CaskSource(session: makeSession())
        let app = InstalledApp(bundleIdentifier: "org.mozilla.firefox", name: "Firefox",
                               path: "/Applications/Firefox.app")

        // The delegate APPROVES the https hop: the claim parses from the
        // second URL — the scheme gate never blocks a legitimate https hop.
        let info = try await source.fetchUpdateInfo(for: app)

        #expect(info?.newestShortVersion == "158.0.1")
        #expect(RedirectStubURLProtocol.fetchedURLs == [
            "https://formulae.brew.sh/api/cask/firefox.json",
            "https://cdn.example/firefox.json",
        ])
    }

    private let sparkleApp = InstalledApp(
        bundleIdentifier: "org.example.sparkle-app", name: "SparkleApp",
        path: "/Applications/SparkleApp.app", bundleVersion: "1",
        sparkleFeedURL: "https://feed.example/appcast.xml")

    @Test func sparkleSourceFollowsHTTPSRedirectAndParsesAppcast() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.redirect(
            from: "https://feed.example/appcast.xml", to: "https://mirror.example/appcast.xml")
        RedirectStubURLProtocol.stub(Self.appcastBody, forURL: "https://mirror.example/appcast.xml")
        let source = SparkleSource(urlProtocolClasses: [RedirectStubURLProtocol.self])

        let info = try await source.fetchUpdateInfo(for: sparkleApp)

        #expect(info?.newestShortVersion == "2.0",
                "sparkle claim nil or wrong; fetched: \(RedirectStubURLProtocol.fetchedURLs)")
        #expect(RedirectStubURLProtocol.fetchedURLs == [
            "https://feed.example/appcast.xml",
            "https://mirror.example/appcast.xml",
        ])
    }

    @Test func itunesLookupFollowsHTTPSRedirectAndParses() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.redirect(
            from: "https://itunes.apple.com/lookup?bundleId=org.example.app&country=us",
            to: "https://mirror.example/lookup")
        RedirectStubURLProtocol.stub(
            #"{"resultCount": 1, "results": [{"bundleId": "org.example.app", "version": "3.2.1"}]}"#,
            forURL: "https://mirror.example/lookup")
        let client = ITunesLookupClient(session: makeSession())

        let response = try await client.lookup(bundleIdentifier: "org.example.app")

        #expect(response.resultCount == 1)
        #expect(response.results.first?.version == "3.2.1")
        #expect(RedirectStubURLProtocol.fetchedURLs.count == 2)
    }

    @Test func githubSourceFollowsHTTPSRedirectAndParsesRelease() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.redirect(
            from: "https://api.github.com/repos/o/r/releases/latest",
            to: "https://mirror.example/releases/latest")
        RedirectStubURLProtocol.stub(Self.githubReleaseBody, forURL: "https://mirror.example/releases/latest")
        let root = try makeTempDir("github-https")
        defer { try? FileManager.default.removeItem(at: root) }
        let source = GithubSource(
            pinnedOwner: "o", pinnedRepo: "r", directory: root, session: makeSession())
        let app = InstalledApp(bundleIdentifier: "io.o.r", name: "R", path: "/Applications/R.app")

        // The pinned endpoint answers through the approved https mirror.
        let info = try await source.fetchUpdateInfo(for: app)

        #expect(info?.newestShortVersion == "1.4.2")
        #expect(RedirectStubURLProtocol.fetchedURLs.count == 2)
    }

    @Test func electronSourceFollowsHTTPSRedirectAndParsesYml() async throws {
        RedirectStubURLProtocol.reset()
        let bundle = try makeElectronFixture(updateURL: "https://updater.example")
        defer { try? FileManager.default.removeItem(at: bundle) }
        RedirectStubURLProtocol.redirect(
            from: "https://updater.example/latest-mac.yml", to: "https://cdn.example/latest-mac.yml")
        RedirectStubURLProtocol.stub(Self.latestMacYmlBody, forURL: "https://cdn.example/latest-mac.yml")
        let source = ElectronSource(urlProtocolClasses: [RedirectStubURLProtocol.self])
        let app = InstalledApp(bundleIdentifier: "io.electron.fixture", name: "ElectronFixture",
                               path: bundle.path, shortVersion: "1.0")

        let info = try await source.fetchUpdateInfo(for: app)

        #expect(info?.newestShortVersion == "2.0")
        #expect(RedirectStubURLProtocol.fetchedURLs.count == 2)
    }

    @Test func caskIndexStoreFollowsHTTPSRedirectAndDecodesIndex() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.redirect(
            from: "https://formulae.brew.sh/api/cask.json", to: "https://mirror.example/cask.json")
        RedirectStubURLProtocol.stub(
            #"[{"token": "a", "version": "1.0", "url": "https://dl.example/a.zip"}]"#,
            forURL: "https://mirror.example/cask.json")
        let root = try makeTempDir("index-https")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CaskIndexStore(directory: root, session: makeSession())

        let loaded = await store.ensureLoaded()

        #expect(loaded == true)
        #expect(await store.cachedRecordCount == 1)
        #expect(RedirectStubURLProtocol.fetchedURLs.count == 2)
    }

    // MARK: - Layer 3: a 3xx final response lands in each client's honest-nil path

    @Test func caskSourceDowngradedHopEndsHonestNil() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.stub("", status: 302, forURL: "https://formulae.brew.sh/api/cask/firefox.json")
        let source = CaskSource(session: makeSession())
        let app = InstalledApp(bundleIdentifier: "org.mozilla.firefox", name: "Firefox",
                               path: "/Applications/Firefox.app")

        let info = try await source.fetchUpdateInfo(for: app)

        #expect(info == nil)
        #expect(RedirectStubURLProtocol.fetchedURLs ==
            ["https://formulae.brew.sh/api/cask/firefox.json"])
    }

    @Test func githubSourceDowngradedHopEndsHonestMiss() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.stub("", status: 302, forURL: "https://api.github.com/repos/o/r/releases/latest")
        let root = try makeTempDir("github-refuse")
        defer { try? FileManager.default.removeItem(at: root) }
        let source = GithubSource(
            pinnedOwner: "o", pinnedRepo: "r", directory: root, session: makeSession())
        let app = InstalledApp(bundleIdentifier: "io.o.r", name: "R", path: "/Applications/R.app")

        let info = try await source.fetchUpdateInfo(for: app)

        #expect(info == nil)
        #expect(RedirectStubURLProtocol.fetchedURLs ==
            ["https://api.github.com/repos/o/r/releases/latest"])
    }

    @Test func electronSourceDowngradedHopEndsHonestNil() async throws {
        RedirectStubURLProtocol.reset()
        let bundle = try makeElectronFixture(updateURL: "https://updater.example")
        defer { try? FileManager.default.removeItem(at: bundle) }
        RedirectStubURLProtocol.stub("", status: 302, forURL: "https://updater.example/latest-mac.yml")
        let source = ElectronSource(urlProtocolClasses: [RedirectStubURLProtocol.self])
        let app = InstalledApp(bundleIdentifier: "io.electron.fixture", name: "ElectronFixture",
                               path: bundle.path, shortVersion: "1.0")

        let info = try await source.fetchUpdateInfo(for: app)

        #expect(info == nil)
        #expect(RedirectStubURLProtocol.fetchedURLs == [
            "https://updater.example/latest-mac.yml",
            "https://updater.example/latest-mac-arm64.yml",
            "https://updater.example/latest-mac-universal.yml",
            "https://updater.example/mac-arm64/latest-mac.yml",
            "https://updater.example/mac/latest-mac.yml",
            "https://updater.example/mac-universal/latest-mac.yml",
        ])
    }

    @Test func sparkleSourceDowngradedHopThrowsHonestError() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.stub("", status: 302, forURL: "https://feed.example/appcast.xml")
        let source = SparkleSource(urlProtocolClasses: [RedirectStubURLProtocol.self])
        let app = InstalledApp(
            bundleIdentifier: "org.example.sparkle-app", name: "SparkleApp",
            path: "/Applications/SparkleApp.app", bundleVersion: "1",
            sparkleFeedURL: "https://feed.example/appcast.xml")

        await #expect(throws: (any Error).self) {
            try await source.fetchUpdateInfo(for: app)
        }
        #expect(RedirectStubURLProtocol.fetchedURLs == ["https://feed.example/appcast.xml"])
    }

    @Test func caskIndexStoreDowngradedHopFailsCycleVerbatim() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.stub("", status: 302, forURL: "https://formulae.brew.sh/api/cask.json")
        let root = try makeTempDir("index-refuse")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = CaskIndexStore(directory: root, session: makeSession())

        let loaded = await store.ensureLoaded()

        #expect(loaded == false)
        #expect(await store.lastError == "HTTP 302")
        #expect(RedirectStubURLProtocol.fetchedURLs == ["https://formulae.brew.sh/api/cask.json"])
    }

    // MARK: - ITunesLookup layer-3 completion (review note: 5 of 6 clients had
    // a downgraded-hop test; the refused hop leaves the 3xx's empty body to
    // fail at decode — the documented single failure mode).

    @Test func itunesLookupDowngradedHopFailsAtDecodeHonestly() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.stub("", status: 302, forURL: "https://itunes.apple.com/lookup?bundleId=org.example.app&country=us")
        let client = ITunesLookupClient(session: makeSession())

        await #expect(throws: (any Error).self) {
            try await client.lookup(bundleIdentifier: "org.example.app")
        }
        #expect(RedirectStubURLProtocol.fetchedURLs.count == 1)
        #expect(RedirectStubURLProtocol.fetchedURLs[0].hasPrefix("https://itunes.apple.com/lookup"))
    }

    // MARK: - CaskDocumentClient (review MF-3: the manual-pin fetch path —
    // ManualCaskSource routes through this client — shares the lookup floor)

    /// Approved https→https redirect: the claim parses from the mirror — the
    /// scheme gate never blocks a legitimate hop (same floor as CaskSource).
    @Test func caskDocumentClientFollowsHTTPSRedirectAndParsesClaim() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.redirect(
            from: "https://formulae.brew.sh/api/cask/firefox.json",
            to: "https://cdn.example/firefox.json")
        RedirectStubURLProtocol.stub(Self.caskDocumentBody, forURL: "https://cdn.example/firefox.json")
        let client = CaskDocumentClient(session: makeSession())
        let app = InstalledApp(bundleIdentifier: "org.mozilla.firefox", name: "Firefox",
                               path: "/Applications/Firefox.app")

        let outcome = try await client.lookup(token: "firefox", for: app)

        guard case .info(let info) = outcome else {
            Issue.record("expected .info through the approved https mirror, got \(outcome)")
            return
        }
        #expect(info.newestShortVersion == "158.0.1")
        #expect(RedirectStubURLProtocol.fetchedURLs == [
            "https://formulae.brew.sh/api/cask/firefox.json",
            "https://cdn.example/firefox.json",
        ])
    }

    /// Downgraded hop: the delegate refuses; the 3xx arrives as the FINAL
    /// response and lands in the honest noResult branch — the http URL is
    /// never fetched (cask JSON self-attests its sha256 and URL, so a
    /// downgrade must not be followable; review MF-3).
    @Test func caskDocumentClientDowngradedHopEndsHonestNil() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.stub("", status: 302, forURL: "https://formulae.brew.sh/api/cask/firefox.json")
        let client = CaskDocumentClient(session: makeSession())
        let app = InstalledApp(bundleIdentifier: "org.mozilla.firefox", name: "Firefox",
                               path: "/Applications/Firefox.app")

        let outcome = try await client.lookup(token: "firefox", for: app)

        guard case .noResult = outcome else {
            Issue.record("expected .noResult for the downgraded hop, got \(outcome)")
            return
        }
        #expect(RedirectStubURLProtocol.fetchedURLs ==
            ["https://formulae.brew.sh/api/cask/firefox.json"])
    }

    // MARK: - BrewFormulaIndexStore (review MF-4: the brew formulae whole-index
    // fetch shares the CaskIndexStore pattern and now shares its redirect floor)

    @Test func brewFormulaIndexStoreFollowsHTTPSRedirectAndDecodesIndex() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.redirect(
            from: "https://formulae.brew.sh/api/formula.json", to: "https://mirror.example/formula.json")
        RedirectStubURLProtocol.stub(
            #"[{"name": "wget", "versions": {"stable": "1.21.0"}, "homepage": "https://www.gnu.org/wget"}]"#,
            forURL: "https://mirror.example/formula.json")
        let root = try makeTempDir("brew-index-https")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BrewFormulaIndexStore(directory: root, session: makeSession())

        let loaded = await store.ensureLoaded()

        #expect(loaded == true)
        #expect(await store.cachedRecordCount == 1)
        #expect(RedirectStubURLProtocol.fetchedURLs.count == 2)
    }

    @Test func brewFormulaIndexStoreDowngradedHopFailsCycleVerbatim() async throws {
        RedirectStubURLProtocol.reset()
        RedirectStubURLProtocol.stub("", status: 302, forURL: "https://formulae.brew.sh/api/formula.json")
        let root = try makeTempDir("brew-index-refuse")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = BrewFormulaIndexStore(directory: root, session: makeSession())

        let loaded = await store.ensureLoaded()

        #expect(loaded == false)
        #expect(await store.lastError == "HTTP 302")
        #expect(RedirectStubURLProtocol.fetchedURLs == ["https://formulae.brew.sh/api/formula.json"])
    }

    // MARK: - Fixtures

    private static let caskDocumentBody = """
    {
      "token": "firefox",
      "name": ["Mozilla Firefox"],
      "desc": "Web browser",
      "homepage": "https://www.mozilla.org/firefox/",
      "url": "https://download.example/Firefox%20158.0.1.dmg",
      "version": "158.0.1",
      "sha256": "1d7aa96b51fc9110185047de18228ac87238fba5e42bba53c9d696f88878cba6",
      "artifacts": [{"app": ["Firefox.app"], "target": "/Applications/Firefox.app"}]
    }
    """

    private static let appcastBody = """
    <?xml version="1.0" standalone="yes"?>
    <rss xmlns:sparkle="http://www.andymatuschak.org/xml/sparkle/2008" version="2.0">
        <channel>
            <item>
                <title>Version 2.0</title>
                <pubDate>Tue, 27 Oct 2026 07:37:23 +0000</pubDate>
                <enclosure url="https://dl.example/App-2.zip" length="1000" type="application/octet-stream"
                    sparkle:version="2" sparkle:shortVersionString="2.0"/>
            </item>
        </channel>
    </rss>
    """

    private static let githubReleaseBody = """
    {
      "tag_name": "1.4.2",
      "published_at": "2026-10-01T10:00:00Z",
      "body": "Bug fixes",
      "assets": [{"name": "App.dmg", "browser_download_url": "https://github.com/o/r/releases/download/v1.4.2/App.dmg"}]
    }
    """

    private static let latestMacYmlBody = """
    version: 2.0
    files:
      - url: App-2.0.dmg
        sha512: QMkiwb8eMHxkYlvp7placeholderplaceholderplaceholderplaceholder
        size: 1000
    path: App-2.0.dmg
    releaseDate: '2026-10-27T20:29:20.738Z'
    """

    /// A minimal Electron-shaped bundle on disk: the zero-network detection gate
    /// (Electron Framework.framework + app-update.yml) must pass so the source
    /// reaches its networked generic-provider pipeline.
    private func makeElectronFixture(updateURL: String) throws -> URL {
        let bundle = try makeTempDir("electron-fixture").appendingPathComponent("ElectronFixture.app", isDirectory: true)
        try FileManager.default.createDirectory(
            at: bundle.appendingPathComponent("Contents/Frameworks/Electron Framework.framework", isDirectory: true),
            withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: bundle.appendingPathComponent("Contents/Resources", isDirectory: true),
            withIntermediateDirectories: true)
        let yml = "provider: generic\nurl: '\(updateURL)'\n"
        try yml.write(
            to: bundle.appendingPathComponent("Contents/Resources/app-update.yml"),
            atomically: true, encoding: .utf8)
        return bundle
    }
}
