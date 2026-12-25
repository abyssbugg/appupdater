import Foundation
import Testing
@testable import AppUpdaterCore

private final class VendorBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ initial: Value) { value = initial }
    func with<Result>(_ mutate: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return mutate(&value)
    }
}

private final class VendorStubURLProtocol: URLProtocol {
    struct State: Sendable {
        var status = 200
        var body = Data()
        var requests: [URL] = []
    }

    private static let state = VendorBox(State())

    static func reset(status: Int = 200, body: String) {
        state.with { s in
            s.status = status
            s.body = Data(body.utf8)
            s.requests = []
        }
    }

    static var requests: [URL] { state.with { $0.requests } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let snapshot = Self.state.with { s -> State in
            s.requests.append(url)
            return s
        }
        guard let response = HTTPURLResponse(
            url: url, statusCode: snapshot.status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: snapshot.body)
        client?.urlProtocolDidFinishLoading(self)
    }
}

@Suite(.serialized)
struct VendorAPISourceTests {
    private func makeSource() -> VendorAPISource {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [VendorStubURLProtocol.self]
        return VendorAPISource(session: URLSession(configuration: configuration))
    }

    private func app(name: String, bundleID: String, version: String) -> InstalledApp {
        InstalledApp(
            bundleIdentifier: bundleID, name: name,
            path: "/Applications/\(name).app", shortVersion: version)
    }

    @Test func ghosttyStableReleaseSelectedAndBuildParsed() async throws {
        VendorStubURLProtocol.reset(body: """
        [
          {"tag_name":"v1.6.0-beta.1","body":"beta","draft":false,"prerelease":true,"published_at":"2026-12-01T00:00:00Z","assets":[]},
          {"tag_name":"v1.5.0","body":"Release notes\\nBuild: 19211","draft":false,"prerelease":false,"published_at":"2026-11-20T00:00:00Z","assets":[
            {"name":"Ghostty-1.5.0.dmg","browser_download_url":"https://github.com/ghostty-org/ghostty/releases/download/v1.5.0/Ghostty-1.5.0.dmg"}
          ]}
        ]
        """)
        let info = try await makeSource().fetchUpdateInfo(
            for: app(name: "Ghostty", bundleID: "com.mitchellh.ghostty", version: "1.4.0"))
        let update = try #require(info)
        #expect(update.newestShortVersion == "1.5.0")
        #expect(update.newestBuild == "19211")
        #expect(update.downloadURL?.lastPathComponent == "Ghostty-1.5.0.dmg")
        #expect(update.source == .vendor)
        #expect(update.sourceDetail?.contains("Vendor API") == true)
        #expect(VendorStubURLProtocol.requests.first?.absoluteString.contains("ghostty-org/ghostty") == true)
    }

    @Test func t3NightlyInstalledSelectsNightlyRelease() async throws {
        VendorStubURLProtocol.reset(body: """
        [
          {"tag_name":"v0.1.17","body":"stable","draft":false,"prerelease":false,"published_at":"2026-12-01T00:00:00Z","assets":[]},
          {"tag_name":"v0.1.18-nightly.20261223.6701","body":"nightly","draft":false,"prerelease":true,"published_at":"2026-12-23T00:00:00Z","assets":[
            {"name":"T3-Code-0.1.18-nightly.20261223.6701-arm64.dmg","browser_download_url":"https://github.com/pingdotgg/t3code/releases/download/v0.1.18-nightly.20261223.6701/T3-Code-arm64.dmg"}
          ]}
        ]
        """)
        let info = try await makeSource().fetchUpdateInfo(
            for: app(name: "T3 Code (Nightly)", bundleID: "com.t3code.nightly",
                     version: "0.1.18-nightly.20261221.6559"))
        let update = try #require(info)
        #expect(update.newestShortVersion == "0.1.18-nightly.20261223.6701")
        #expect(update.sourceDetail?.contains("nightly") == true)
    }

    @Test func t3StableInstalledSkipsNightly() async throws {
        VendorStubURLProtocol.reset(body: """
        [
          {"tag_name":"v0.1.17","body":"stable","draft":false,"prerelease":false,"published_at":"2026-12-01T00:00:00Z","assets":[]},
          {"tag_name":"v0.1.18-nightly.20261223.6701","body":"nightly","draft":false,"prerelease":true,"published_at":"2026-12-23T00:00:00Z","assets":[]}
        ]
        """)
        let info = try await makeSource().fetchUpdateInfo(
            for: app(name: "T3 Code", bundleID: "com.t3code.app", version: "0.1.17"))
        let update = try #require(info)
        #expect(update.newestShortVersion == "0.1.17")
        #expect(update.sourceDetail?.contains("stable") == true)
    }

    @Test func egoLiteIsNotMatchedBecauseGitHubRepoIsSkillPackage() async throws {
        VendorStubURLProtocol.reset(body: "[]")
        let info = try await makeSource().fetchUpdateInfo(
            for: app(name: "ego lite", bundleID: "com.citrolabs.ego.lite", version: "0.6.5.39"))
        #expect(info == nil)
        #expect(VendorStubURLProtocol.requests.isEmpty)
    }

    @Test func unparseableReleaseTagIsSkipped() async throws {
        VendorStubURLProtocol.reset(body: """
        [
          {"tag_name":"latest","body":"rolling","draft":false,"prerelease":false,"published_at":"2026-12-01T00:00:00Z","assets":[]},
          {"tag_name":"v0.1.17","body":"stable","draft":false,"prerelease":false,"published_at":"2026-11-01T00:00:00Z","assets":[]}
        ]
        """)
        let info = try await makeSource().fetchUpdateInfo(
            for: app(name: "T3 Code", bundleID: "com.t3code.app", version: "0.1.16"))
        let update = try #require(info)
        #expect(update.newestShortVersion == "0.1.17")
    }

    @Test func unknownAppMakesNoRequest() async throws {
        VendorStubURLProtocol.reset(body: "[]")
        let info = try await makeSource().fetchUpdateInfo(
            for: app(name: "Unknown App", bundleID: "com.example.unknown", version: "1.0"))
        #expect(info == nil)
        #expect(VendorStubURLProtocol.requests.isEmpty)
    }

    @Test func nonSuccessStatusThrowsHonestly() async throws {
        VendorStubURLProtocol.reset(status: 500, body: "{}")
        do {
            _ = try await makeSource().fetchUpdateInfo(
                for: app(name: "Ghostty", bundleID: "com.mitchellh.ghostty", version: "1.4.0"))
            Issue.record("expected HTTP 500 to throw")
        } catch let error as URLError {
            #expect(error.localizedDescription.contains("Vendor API HTTP 500"))
        }
    }
}
