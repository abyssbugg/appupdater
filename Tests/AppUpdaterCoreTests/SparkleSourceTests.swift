import Foundation
import Testing
import os
@testable import AppUpdaterCore

// Swift Testing only (XCTest session discovery is broken on this toolchain — see AGENTS.md ledger).
@Suite(.serialized)
struct SparkleSourceTests {

    // MARK: - Fixtures

    /// Verified epoch constants (macOS date -j -f cross-check), asserted as integer instants so the
    /// tests never depend on host locale/timezone.
    private enum RFC822Epochs {
        static let fri26Sep2025T1230z: Int = 1758889800      // Fri, 26 Sep 2025 12:30:00 +0000
        static let sun5Jan2025T0900plus1h: Int = 1736064000  // Sun, 5 Jan 2025 09:00:00 +0100
    }

    private enum RoutePath {
        static let main = "/v1/main.xml"
        static let fallback = "/v1/fallback.xml"
        static let older = "/v1/older.xml"
        static let channels = "/v1/channels.xml"
    }

    private static let mainAppcastXML = #"""
    <?xml version="1.0" standalone="yes"?>
    <rss xmlns:sparkle="http://www.sparkle-project.org/xml/sparkle/2008" xmlns:dc="http://purl.org/dc/elements/1.1/" version="2.0">
      <channel>
        <title>ExampleApp Updates</title>
        <link>https://example.com/appcast/example.xml</link>
        <description>Official ExampleApp release channel</description>
        <language>en</language>
        <item>
          <title>Version 1.9</title>
          <sparkle:releaseNotesLink>https://example.com/releasenotes/1.9.html</sparkle:releaseNotesLink>
          <pubDate>Tue, 9 Sep 2025 09:15:00 -0700</pubDate>
          <enclosure url="https://example.com/files/Example-1.9.zip" sparkle:version="1.9.0" sparkle:shortVersionString="1.9" type="application/octet-stream" length="4100000"/>
        </item>
        <item>
          <title>Version 1.10</title>
          <sparkle:releaseNotesLink>https://example.com/releasenotes/1.10.html</sparkle:releaseNotesLink>
          <pubDate>Fri, 26 Sep 2025 12:30:00 +0000</pubDate>
          <enclosure url="https://example.com/files/Example-1.10.zip" sparkle:version="1.10.0" sparkle:shortVersionString="1.10" sparkle:edSignature="MEUCIQDExampleSignedArtifactValue1234==" type="application/octet-stream" length="5300000"/>
          <sparkle:criticalUpdate></sparkle:criticalUpdate>
          <sparkle:minimumSystemVersion>12.0</sparkle:minimumSystemVersion>
        </item>
        <item>
          <title>Version 1.12 (claims)</title>
          <sparkle:releaseNotesLink>https://example.com/releasenotes/1.12.html</sparkle:releaseNotesLink>
          <pubDate>Wed, 24 Sep 2025 10:00:00 +0200</pubDate>
          <enclosure url="https://example.com/files/Example-1.12.zip" sparkle:shortVersionString="1.12" type="application/octet-stream" length="4200000"/>
        </item>
        <item>
          <title>Version 2.9 beta</title>
          <sparkle:releaseNotesLink>https://example.com/releasenotes/2.9.html</sparkle:releaseNotesLink>
          <pubDate>Sat, 27 Sep 2025 08:00:00 +0000</pubDate>
          <enclosure url="https://example.com/files/Example-2.9b.zip" sparkle:version="2.9.0" sparkle:channel="beta" sparkle:edSignature="MEUCIQDBetaItemShallBeFiltered123==" type="application/octet-stream" length="5900000"/>
        </item>
      </channel>
    </rss>
    """#

    /// Single item: NO shortVersionString, NO edSignature, non-critical, single-digit-day pubDate,
    /// CDATA description, channel-level minimumSystemVersion fallback.
    private static let fallbackAppcastXML = #"""
    <?xml version="1.0" standalone="yes"?>
    <rss xmlns:sparkle="http://www.sparkle-project.org/xml/sparkle/2008" version="2.0">
      <channel>
        <title>DemoApp Updates</title>
        <sparkle:minimumSystemVersion>11.0</sparkle:minimumSystemVersion>
        <item>
          <title>Version 1.0</title>
          <pubDate>Sun, 5 Jan 2025 09:00:00 +0100</pubDate>
          <enclosure url="https://example.org/files/Demo-1.0.zip" sparkle:version="1.0.0" type="application/octet-stream" length="1200000"/>
          <description><![CDATA[<p>Initial release of <b>Demo</b>.</p>]]></description>
        </item>
      </channel>
    </rss>
    """#

    /// Only older-than-installed items: no update claim should come out.
    private static let olderAppcastXML = #"""
    <?xml version="1.0" standalone="yes"?>
    <rss xmlns:sparkle="http://www.sparkle-project.org/xml/sparkle/2008" version="2.0">
      <channel>
        <title>OldApp Updates</title>
        <item>
          <title>Version 1.9</title>
          <pubDate>Mon, 9 Sep 2024 09:15:00 -0700</pubDate>
          <enclosure url="https://old.example/files/Old-1.9.zip" sparkle:version="1.9.0" type="application/octet-stream" length="100"/>
        </item>
      </channel>
    </rss>
    """#

    /// One default (channel-less) item plus three channel-tagged items (beta/delta/nightly),
    /// each newer than the previous — so any accidental channel admission surfaces as a win.
    private static let channelsAppcastXML = #"""
    <?xml version="1.0" standalone="yes"?>
    <rss xmlns:sparkle="http://www.sparkle-project.org/xml/sparkle/2008" version="2.0">
      <channel>
        <title>ChannelApp Updates</title>
        <item>
          <title>Version 1.0</title>
          <enclosure url="https://example.com/files/Channel-1.0.zip" sparkle:version="1.0.0" type="application/octet-stream" length="1000000"/>
        </item>
        <item>
          <title>Version 2.0 beta</title>
          <enclosure url="https://example.com/files/Channel-2.0b.zip" sparkle:version="2.0.0" sparkle:channel="beta" type="application/octet-stream" length="2000000"/>
        </item>
        <item>
          <title>Version 3.0 delta</title>
          <enclosure url="https://example.com/files/Channel-3.0d.zip" sparkle:version="3.0.0" sparkle:channel="delta" type="application/octet-stream" length="3000000"/>
        </item>
        <item>
          <title>Version 4.0 nightly</title>
          <enclosure url="https://example.com/files/Channel-4.0n.zip" sparkle:version="4.0.0" sparkle:channel="nightly" type="application/octet-stream" length="4000000"/>
        </item>
      </channel>
    </rss>
    """#

    /// One item whose `<sparkle:deltas>` carries four delta enclosures: two well-formed
    /// (distinct from-versions, url, length, edSignature), one WITHOUT `sparkle:deltaFrom`
    /// (Sparkle itself skips those), and one with a non-numeric `length` (stays nil, honest).
    private static let deltasAppcastXML = #"""
    <?xml version="1.0" standalone="yes"?>
    <rss xmlns:sparkle="http://www.sparkle-project.org/xml/sparkle/2008" version="2.0">
      <channel>
        <title>DeltaApp Updates</title>
        <item>
          <title>Version 2.0</title>
          <pubDate>Mon, 27 Oct 2025 10:00:00 +0000</pubDate>
          <enclosure url="https://example.com/files/Delta-2.0.zip" sparkle:version="2.0.0" sparkle:shortVersionString="2.0" sparkle:edSignature="MEUCIQDMainArtifactSignature1234==" type="application/octet-stream" length="9000000"/>
          <sparkle:deltas>
            <enclosure url="https://example.com/files/Delta-1.5-2.0.bin" sparkle:version="2.0.0" sparkle:deltaFrom="1.5.0" length="1200000" type="application/octet-stream" sparkle:edSignature="MEUCIQDDeltaFromOnePointFiveSig4567=="/>
            <enclosure url="https://example.com/files/Delta-1.9-2.0.bin" sparkle:version="2.0.0" sparkle:deltaFrom="1.9.0" length="600000" type="application/octet-stream" sparkle:edSignature="MEUCIQDDeltaFromOnePointNineSig7890=="/>
            <enclosure url="https://example.com/files/Delta-no-from.bin" sparkle:version="2.0.0" length="500000"/>
            <enclosure url="https://example.com/files/Delta-garbage-length.bin" sparkle:deltaFrom="1.0.0" length="12O0"/>
          </sparkle:deltas>
        </item>
      </channel>
    </rss>
    """#

    private static let attributesAppcastXML = #"""
    <?xml version="1.0" standalone="yes"?>
    <rss xmlns:sparkle="http://www.sparkle-project.org/xml/sparkle/2008" version="2.0">
      <channel>
        <title>AttributesApp Updates</title>
        <item>
          <title>Version 3.0</title>
          <pubDate>Mon, 27 Oct 2025 10:00:00 +0000</pubDate>
          <enclosure url="https://example.com/files/Attributes-3.0.pkg" sparkle:version="3.0.0" sparkle:shortVersionString="3.0" sparkle:installationType="package" sparkle:edSignature="MEUCIQDAttrsSignature1234==" type="application/octet-stream" length="9000000"/>
          <sparkle:phasedRolloutInterval>7</sparkle:phasedRolloutInterval>
        </item>
      </channel>
    </rss>
    """#

    private static let routes: [String: (status: Int, body: String)] = [
        RoutePath.main: (200, mainAppcastXML),
        RoutePath.fallback: (200, fallbackAppcastXML),
        RoutePath.older: (200, olderAppcastXML),
        RoutePath.channels: (200, channelsAppcastXML),
        "/v1/deltas.xml": (200, deltasAppcastXML),
        "/v1/attributes.xml": (200, attributesAppcastXML),
    ]

    // MARK: - Hermetic transport

    private enum RequestCounter {
        static let state = OSAllocatedUnfairLock(initialState: 0)
        static func increment() { state.withLock { $0 += 1 } }
        static func read() -> Int { state.withLock { $0 } }
    }

    private final class AppcastStubURLProtocol: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool {
            RequestCounter.increment()
            return route(for: request) != nil
        }

        override class func canonicalRequest(for request: URLRequest) -> URLRequest {
            request
        }

        private static func route(for request: URLRequest) -> (status: Int, body: String)? {
            guard let path = request.url?.path else { return nil }
            return routes[path]
        }

        override func startLoading() {
            guard let route = Self.route(for: request), let url = request.url,
                  let data = route.body.data(using: .utf8)
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
                return
            }
            let response = HTTPURLResponse(
                url: url,
                statusCode: route.status,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/xml"]
            ) ?? HTTPURLResponse()
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }

        override func stopLoading() {}
    }

    private func makeSource() -> SparkleSource {
        SparkleSource(urlProtocolClasses: [AppcastStubURLProtocol.self])
    }

    private func makeApp(
        path: String,
        bundleVersion: String? = nil,
        suDefaultChannel: String? = nil
    ) -> InstalledApp {
        InstalledApp(
            bundleIdentifier: "com.example.app",
            name: "Example App",
            path: "/Applications/Example.app",
            bundleVersion: bundleVersion,
            sparkleFeedURL: "https://appcast.stub.invalid" + path,
            suDefaultChannel: suDefaultChannel
        )
    }

    // MARK: - Tests

    @Test
    func injectedSessionIsUsedForFeedFetch() async throws {
        let before = RequestCounter.read()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [AppcastStubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let source = SparkleSource(session: session)

        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.main, bundleVersion: "1.2.3"))

        #expect(info != nil)
        #expect(RequestCounter.read() > before)
    }


    @Test
    func newestItemChosenVersusInstalledOneTwoThree() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.main, bundleVersion: "1.2.3")
        )

        #expect(info != nil)
        let update = try #require(info)
        // "1.10.0" numerically beats both "1.9.0" and installed "1.2.3" ("1.10" > "1.2");
        // the beta "2.9.0" item must be filtered by channel, not win.
        #expect(update.newestBundleVersion == "1.10.0")
        #expect(update.source == .sparkle)
        #expect(update.newestShortVersion == "1.10")  // shortVersionString preferred
        #expect(update.minimumSystemVersion == "12.0")
        #expect(update.releaseDate != nil)
        #expect(try #require(update.releaseDate).timeIntervalSince1970 == Double(RFC822Epochs.fri26Sep2025T1230z))
    }

    @Test
    func shortVersionFallsBackToSparkleVersionWhenAbsent() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.fallback, bundleVersion: "0.9")
        )

        let update = try #require(info)
        #expect(update.newestBundleVersion == "1.0.0")
        #expect(update.newestShortVersion == "1.0.0")  // sparkle:version fallback, no invented value
        // Channel-level sparkle:minimumSystemVersion applies as fallback.
        #expect(update.minimumSystemVersion == "11.0")
        // Release notes: <description> HTML kept as-given (CDATA content verbatim).
        #expect(update.releaseNotes == "<p>Initial release of <b>Demo</b>.</p>")
        // Single-digit-day RFC822 pubDate parsed.
        #expect(try #require(update.releaseDate).timeIntervalSince1970 == Double(RFC822Epochs.sun5Jan2025T0900plus1h))
    }

    @Test
    func itemMissingSparkleVersionIsSkipped() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.main, bundleVersion: "1.2.3")
        )

        let update = try #require(info)
        // The feed carries a "1.12" claim whose item has NO sparkle:version — untrusted, skipped.
        #expect(update.newestShortVersion != "1.12")
        #expect(update.newestBundleVersion == "1.10.0")
        #expect(update.downloadURL?.absoluteString != "https://example.com/files/Example-1.12.zip")
    }

    @Test
    func enclosureURLMapsToDownloadURL() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.main, bundleVersion: "1.2.3")
        )

        let update = try #require(info)
        #expect(update.downloadURL?.absoluteString == "https://example.com/files/Example-1.10.zip")
    }

    @Test
    func criticalAndEdSignatureFlagsSurfaceInSourceDetail() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.main, bundleVersion: "1.2.3")
        )

        let update = try #require(info)
        #expect(update.confidence == .high)
        let detail = try #require(update.sourceDetail)
        #expect(detail.contains("critical"))
        #expect(detail.contains("MEUCIQDExampleSignedArtifactValue1234=="))
        #expect(update.sha256Hex == nil)  // Sparkle authenticates with EdDSA, not sha256
    }

    @Test
    func sparkleSourceCarriesInstalledAppPublicKeyForEdDSAInstall() async throws {
        let source = makeSource()
        let key = String(repeating: "A", count: 43) + "="
        var app = makeApp(path: RoutePath.main, bundleVersion: "1.2.3")
        app.sparklePublicEDKey = key
        let info = try await source.fetchUpdateInfo(for: app)
        let update = try #require(info)
        #expect(update.edPublicKey == key)
        #expect(update.edSignature == "MEUCIQDExampleSignedArtifactValue1234==")
        #expect(update.sha256Hex == nil)
        // The planner accepts an EdDSA-only Sparkle claim (no SHA-256) when
        // both the signature and the installed app's public key are present.
        let plan = try InstallPlanner().plan(app: app, update: update)
        #expect(plan.warnings.contains { $0.contains("EdDSA") })
    }

    @Test
    func absentSignatureMeansMediumConfidenceAndHonestDetail() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.fallback, bundleVersion: "0.9")
        )

        let update = try #require(info)
        #expect(update.confidence == .medium)
        let detail = try #require(update.sourceDetail)
        #expect(detail.contains("no EdDSA signature"))
        #expect(!detail.contains("critical"))
    }

    @Test
    func noSparkleFeedURLReturnsNilWithoutNetworkHit() async throws {
        let source = makeSource()
        let before = RequestCounter.read()

        var app = makeApp(path: RoutePath.main)
        app.sparkleFeedURL = nil
        let info = try await source.fetchUpdateInfo(for: app)

        #expect(info == nil)
        #expect(RequestCounter.read() == before)  // zero requests issued
    }

    @Test
    func feedOlderThanInstalledReturnsNewestClaimForOracle() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.older, bundleVersion: "2.0.1")
        )

        // The source reports the newest admissible item; the oracle owns the
        // strictly-greater gate, so installed 2.0.1 still yields no update.
        let claim = try #require(info)
        #expect(claim.newestShortVersion == "1.9.0")
        let resolved = VersionOracle().resolve(
            candidates: [claim], installedShortVersion: "2.0.1", installedBundleVersion: "2.0.1")
        #expect(resolved == nil)
    }

    @Test
    func selectionUsesVersionOracleComparator() {
        // Integration: the lane-local temporary comparator was replaced by VersionOracle.
        // The pinned MUST cases from the lane review now run against the real comparator.
        let oracle = VersionOracle()
        #expect(oracle.compare("1.10", "1.2") == .greater)   // numeric-aware, not lexical
        #expect(oracle.compare("1.2", "1.10") == .less)
        #expect(oracle.compare("1.2", "1.2") == .equal)      // equal strings equal
        #expect(oracle.compare("1.2", "1.2.0") == .equal)    // zero-padding tolerance
        #expect(oracle.compare("2.0.0", "1.2") == .greater)
        #expect(oracle.compare("1.2.3", "1.2.10") == .less)
        #expect(oracle.isUpdateAvailable(installed: "1.2.3", available: "1.10.0"))
        #expect(!oracle.isUpdateAvailable(installed: "9.8", available: "1.9.0"))
    }

    // MARK: - Declared channel policy (lane channels)

    @Test
    func noDeclaredChannelKeepsUnchangedDefaultChannelOnlyBehavior() async throws {
        let source = makeSource()

        // Baseline (unchanged by construction): with no declared channel the default item is the
        // ONLY admissible one and wins even though newer channel-tagged items exist in the feed.
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.channels, bundleVersion: "0.9.0"))
        let update = try #require(info)
        #expect(update.newestBundleVersion == "1.0.0")
        #expect(update.downloadURL?.absoluteString == "https://example.com/files/Channel-1.0.zip")
        #expect(update.sourceDetail?.contains("channel: default") == true)

        // Exclusion probe: installed 2.5.0 — the tagged items (2.0 beta, 3.0 delta, 4.0 nightly)
        // are all NEWER than the installed version. The source still reports the only
        // admissible default item (1.0.0); the oracle refuses it as not newer.
        let admissibleProbe = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.channels, bundleVersion: "2.5.0"))
        let probe = try #require(admissibleProbe)
        #expect(probe.newestBundleVersion == "1.0.0")
        #expect(VersionOracle().resolve(
            candidates: [probe], installedShortVersion: "2.5.0", installedBundleVersion: "2.5.0") == nil)
    }

    @Test
    func declaredChannelAdmitsMatchingChannelAlongsideDefault() async throws {
        let source = makeSource()

        // App declares "delta": the delta item (3.0.0) is admissible and wins over the older
        // default item; beta (2.0.0, same-version-range as installed) and nightly (4.0.0, which
        // would otherwise be the winner) stay excluded.
        let info = try await source.fetchUpdateInfo(
            for: makeApp(
                path: RoutePath.channels,
                bundleVersion: "2.5.0",
                suDefaultChannel: "delta"
            ))
        let update = try #require(info)
        #expect(update.newestBundleVersion == "3.0.0")
        #expect(update.downloadURL?.absoluteString == "https://example.com/files/Channel-3.0d.zip")
        // The winner reports its TRUE channel, not the selection-internal re-tagged default.
        #expect(update.sourceDetail?.contains("channel: delta") == true)
        #expect(update.sourceDetail?.contains("channel: nightly") == false)
    }

    @Test
    func declaredChannelMatchIsExactCaseSensitiveLikeSparkle() throws {
        // Sparkle's own filtering admits an item when its channel is IN the allowed set
        // (`SUAppcastDriver.filterAppcast:forMacOSAndAllowedChannels:` → `NSSet containsObject:`,
        // case-sensitive NSString equality) and always keeps channel-less items. Pin our exact
        // mirror: a case-mismatched declaration must NOT admit the item ("Delta" ≠ "delta").
        let defaultItem = SparkleAppcastItem(
            sparkleVersion: "1.0.0", shortVersionString: "1.0", enclosureURL: nil,
            edSignature: nil, criticalUpdate: false, minimumSystemVersion: nil, channel: nil,
            pubDate: nil, releaseNotes: nil)
        let betaItem = SparkleAppcastItem(
            sparkleVersion: "2.0.0", shortVersionString: "2.0", enclosureURL: nil,
            edSignature: nil, criticalUpdate: false, minimumSystemVersion: nil, channel: "beta",
            pubDate: nil, releaseNotes: nil)
        let deltaItem = SparkleAppcastItem(
            sparkleVersion: "3.0.0", shortVersionString: "3.0", enclosureURL: nil,
            edSignature: nil, criticalUpdate: false, minimumSystemVersion: nil, channel: "delta",
            pubDate: nil, releaseNotes: nil)
        let nightlyItem = SparkleAppcastItem(
            sparkleVersion: "4.0.0", shortVersionString: "4.0", enclosureURL: nil,
            edSignature: nil, criticalUpdate: false, minimumSystemVersion: nil, channel: "nightly",
            pubDate: nil, releaseNotes: nil)
        let items = [defaultItem, betaItem, deltaItem, nightlyItem]

        // EXACT match: only the exactly-declared channel joins the default channel.
        let exact = try #require(SparkleSource.selectAdmissible(
            items, declaredChannel: "delta", installedBundleVersion: nil))
        #expect(exact.sparkleVersion == "3.0.0")       // delta admitted (would-be nightly winner excluded)
        #expect(exact.channel == "delta")              // true channel restored after selection

        // Case-mismatched declaration: "Delta" ≠ "delta" ⇒ the delta item stays excluded and the
        // default-item-only policy remains (documented Sparkle-semantics EXACT-match rule).
        let mismatched = try #require(SparkleSource.selectAdmissible(
            items, declaredChannel: "Delta", installedBundleVersion: nil))
        #expect(mismatched.sparkleVersion == "1.0.0")
        #expect(mismatched.channel == nil)

        // Empty declaration is defensively equivalent to none: unchanged default-channel behavior.
        let empty = try #require(SparkleSource.selectAdmissible(
            items, declaredChannel: "", installedBundleVersion: nil))
        #expect(empty.sparkleVersion == "1.0.0")
    }

    // MARK: - Delta updates (lane delta-backup; parse + expose ONLY, never installed)

    @Test
    func deltasParseVerbatimFromSparkleDeltasElement() throws {
        let (items, parseError) = AppcastParser.parse(data: Data(Self.deltasAppcastXML.utf8))
        #expect(parseError == nil)
        let item = try #require(items.first)
        // The delta without sparkle:deltaFrom is skipped (upstream SUAppcastItem semantics);
        // the garbage-length one is kept with an honest nil byte count. 4 − 1 = 3.
        #expect(item.deltas.count == 3)

        let from15 = try #require(item.deltas.first { $0.fromVersion == "1.5.0" })
        #expect(from15.url?.absoluteString == "https://example.com/files/Delta-1.5-2.0.bin")
        #expect(from15.lengthBytes == 1_200_000)
        #expect(from15.edSignature == "MEUCIQDDeltaFromOnePointFiveSig4567==")

        let from19 = try #require(item.deltas.first { $0.fromVersion == "1.9.0" })
        #expect(from19.lengthBytes == 600_000)
        #expect(from19.edSignature == "MEUCIQDDeltaFromOnePointNineSig7890==")

        let garbageLength = try #require(item.deltas.first { $0.fromVersion == "1.0.0" })
        #expect(garbageLength.lengthBytes == nil)  // non-numeric length stays nil, never guessed

        // The item's FULL artifact enclosure is untouched by the delta parsing.
        #expect(item.enclosureURL?.absoluteString == "https://example.com/files/Delta-2.0.zip")
        #expect(item.edSignature == "MEUCIQDMainArtifactSignature1234==")
    }

    @Test
    func deltasSurfaceOnUpdateInfoWithHonestNotUsedNote() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: "/v1/deltas.xml", bundleVersion: "1.2.0"))

        let update = try #require(info)
        let deltas = try #require(update.sparkleDeltas)
        #expect(deltas.count == 3)
        #expect(deltas.contains { $0.fromVersion == "1.5.0" })

        // Honesty: the INSTALL artifact is still the full enclosure — never a delta URL.
        #expect(update.downloadURL?.absoluteString == "https://example.com/files/Delta-2.0.zip")

        let detail = try #require(update.sourceDetail)
        #expect(detail.contains(
            "3 delta update(s) available but not used (v1 installs full artifacts)"))
    }

    @Test
    func appcastWithoutDeltasKeepsFieldNilAndNoDeltaNote() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.main, bundleVersion: "1.2.3"))

        let update = try #require(info)
        #expect(update.sparkleDeltas == nil)  // absence stays nil across the wire
        #expect(update.sourceDetail?.lowercased().contains("delta") == false)
    }

    @Test
    func legacyUpdateInfoJSONWithoutDeltasKeyStillDecodes() throws {
        // Pre-delta payload shape (no sparkleDeltas key) must keep decoding — additive
        // Codable amendment, same contract as the suDefaultChannel/stagedCommand fields.
        let legacyJSON = #"""
        {"source":"sparkle","newestShortVersion":"2.0","newestBundleVersion":"2.0.0",
         "downloadURL":"https://example.com/files/Delta-2.0.zip","confidence":"high",
         "sourceDetail":"EdDSA signature present"}
        """#
        let decoded = try JSONDecoder().decode(UpdateInfo.self, from: Data(legacyJSON.utf8))
        #expect(decoded.source == .sparkle)
        #expect(decoded.newestBundleVersion == "2.0.0")
        #expect(decoded.sparkleDeltas == nil)

        // Forward path: a payload WITH deltas round-trips losslessly.
        var info = UpdateInfo(source: .sparkle, newestShortVersion: "2.0", confidence: .high)
        info.sparkleDeltas = [
            SparkleDelta(
                fromVersion: "1.9.0",
                url: URL(string: "https://example.com/files/Delta-1.9-2.0.bin"),
                lengthBytes: 600_000,
                edSignature: nil)
        ]
        let encoded = try JSONEncoder().encode(info)
        let back = try JSONDecoder().decode(UpdateInfo.self, from: encoded)
        #expect(back.sparkleDeltas == info.sparkleDeltas)
    }

    // MARK: - Per-app channel override (T17)

    @Test
    func channelOverrideAdmitsSelectedChannelWithoutAppDeclaration() async throws {
        let source = SparkleSource(
            urlProtocolClasses: [AppcastStubURLProtocol.self],
            channelOverrides: ["com.example.app": "nightly"])
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.channels, bundleVersion: "0.9.0"))
        let update = try #require(info)
        #expect(update.newestBundleVersion == "4.0.0")
        #expect(update.downloadURL?.absoluteString == "https://example.com/files/Channel-4.0n.zip")
        #expect(update.sourceDetail?.contains("channel override: nightly") == true)
        #expect(update.sourceDetail?.contains("channel: nightly") == true)
    }

    @Test
    func phasedRolloutAndInstallationTypeAreParsedAndSurfaced() async throws {
        let source = makeSource()
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: "/v1/attributes.xml", bundleVersion: "2.0.0"))
        let update = try #require(info)
        #expect(update.sparklePhasedRolloutInterval == 7)
        #expect(update.sparkleInstallationType == "package")
        #expect(update.sourceDetail?.contains("phased rollout: 7 day(s)") == true)
        #expect(update.sourceDetail?.contains("installation type: package") == true)
    }

    @Test
    func emptyChannelOverrideFallsBackToAppDeclaration() async throws {
        let source = SparkleSource(
            urlProtocolClasses: [AppcastStubURLProtocol.self],
            channelOverrides: ["com.example.app": "   "])
        let info = try await source.fetchUpdateInfo(
            for: makeApp(path: RoutePath.channels, bundleVersion: "2.5.0", suDefaultChannel: "delta"))
        let update = try #require(info)
        #expect(update.newestBundleVersion == "3.0.0")
        #expect(update.sourceDetail?.contains("channel override") == false)
    }
}
