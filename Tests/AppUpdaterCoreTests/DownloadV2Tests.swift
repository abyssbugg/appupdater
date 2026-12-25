// Download reliability tests (T13): retry/backoff, Range resume, 416 restart,
// non-retryable verification/4xx failures, and progress reporting.
// Hermetic: custom URLProtocol stub, no network.

import Foundation
import Testing
@testable import AppUpdaterCore

private let v2Payload = "AppUpdater download v2 reliability fixture payload — retry, resume, progress.\n"
private let v2Zip = Data([0x50, 0x4B, 0x03, 0x04]) + Data(v2Payload.utf8)


private struct DLV2Step: Sendable {
    var status: Int = 200
    var headers: [String: String] = [:]
    var body: Data = Data()
    var failAfterBody: URLError?
    var failBeforeResponse: URLError?

    static func ok(_ body: Data, headers: [String: String] = [:]) -> DLV2Step {
        var h = headers
        h["Content-Length"] = String(body.count)
        return DLV2Step(status: 200, headers: h, body: body)
    }

    static func shortBody(_ body: Data, declaredLength: Int) -> DLV2Step {
        DLV2Step(
            status: 200,
            headers: ["Content-Length": String(declaredLength)],
            body: body)
    }

    static func range(_ body: Data, start: Int, total: Int) -> DLV2Step {
        DLV2Step(
            status: 206,
            headers: [
                "Content-Length": String(body.count),
                "Content-Range": "bytes \(start)-\(start + body.count - 1)/\(total)",
            ],
            body: body)
    }

    static func status(_ code: Int) -> DLV2Step {
        DLV2Step(status: code, headers: ["Content-Length": "0"])
    }
}

private struct DLV2RecordedRequest: Sendable {
    let url: URL
    let range: String?
}

private final class DLV2Box<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ initial: Value) { value = initial }
    func with<Result>(_ mutate: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return mutate(&value)
    }
}

private final class DLV2StubURLProtocol: URLProtocol {
    struct State: Sendable {
        var steps: [String: [DLV2Step]] = [:]
        var requests: [DLV2RecordedRequest] = []
    }

    private static let state = DLV2Box<State>(State())

    static func reset() {
        state.with { s in
            s.steps = [:]
            s.requests = []
        }
    }

    static func enqueue(_ steps: [DLV2Step], for url: String) {
        state.with { s in s.steps[url] = steps }
    }

    static var recordedRequests: [DLV2RecordedRequest] {
        state.with { s in s.requests }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let range = request.value(forHTTPHeaderField: "Range")
        let step: DLV2Step? = Self.state.with { s in
            s.requests.append(DLV2RecordedRequest(url: url, range: range))
            guard var queue = s.steps[url.absoluteString], !queue.isEmpty else { return nil }
            let next = queue.removeFirst()
            s.steps[url.absoluteString] = queue.isEmpty ? [next] : queue
            return next
        }
        guard let step else {
            guard let response = HTTPURLResponse(
                url: url, statusCode: 404, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Length": "0"]) else { return }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if let error = step.failBeforeResponse {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        var headers = step.headers
        if headers["Content-Type"] == nil {
            headers["Content-Type"] = "application/octet-stream"
        }
        guard let response = HTTPURLResponse(
            url: url, statusCode: step.status, httpVersion: "HTTP/1.1", headerFields: headers) else { return }
        guard let client else { return }
        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !step.body.isEmpty {
            client.urlProtocol(self, didLoad: step.body)
        }
        if let error = step.failAfterBody {
            client.urlProtocol(self, didFailWithError: error)
        } else {
            client.urlProtocolDidFinishLoading(self)
        }
    }
}

@Suite(.serialized)
struct DownloadV2Tests {
    private func makeDownloader(maxAttempts: Int = 3, retryBaseDelay: TimeInterval = 0.01) -> UpdateDownloader {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DLV2StubURLProtocol.self]
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return UpdateDownloader(
            session: URLSession(configuration: configuration),
            maxAttempts: maxAttempts,
            retryBaseDelay: retryBaseDelay)
    }

    private func makeStagingDir(named name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-download-v2-tests")
            .appendingPathComponent("\(name)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func dirFiles(_ dir: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
    }

    private func writeTemp(_ data: Data) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-v2-fixture-\(UUID().uuidString).zip")
        try? data.write(to: url)
        return url
    }

    private func sha256(_ data: Data) throws -> String {
        let url = writeTemp(data)
        defer { try? FileManager.default.removeItem(at: url) }
        return try Checksum.sha256Hex(ofFile: url)
    }

    @Test func retriesTransient500ThenSucceedsAndReportsProgress() async throws {
        DLV2StubURLProtocol.reset()
        let url = URL(string: "https://updates.example.test/downloads/retry.zip")!
        DLV2StubURLProtocol.enqueue([.status(500), .ok(v2Zip)], for: url.absoluteString)
        let dir = try makeStagingDir(named: "retry500")
        let progressBox = DLV2Box<[DownloadProgress]>([])
        let update = UpdateInfo(
            source: .github, newestShortVersion: "2.0.0",
            downloadURL: url, sha256Hex: try sha256(v2Zip))

        let result = try await makeDownloader().downloadAndVerify(
            from: update, into: dir, progress: { p in progressBox.with { $0.append(p) } })

        #expect(try Data(contentsOf: result.stagedURL) == v2Zip)
        #expect(DLV2StubURLProtocol.recordedRequests.count == 2)
        let progress = progressBox.with { $0 }
        #expect(!progress.isEmpty)
        #expect(progress.last?.bytesReceived == Int64(v2Zip.count))
        #expect(progress.last?.totalBytes == Int64(v2Zip.count))
        #expect(progress.last?.attempt == 2)
        #expect(progress.last?.fractionCompleted == 1.0)
        #expect(try dirFiles(dir) == ["retry.zip"])
    }

    @Test func retriesTransientNetworkErrorThenSucceeds() async throws {
        DLV2StubURLProtocol.reset()
        let url = URL(string: "https://updates.example.test/downloads/network.zip")!
        DLV2StubURLProtocol.enqueue(
            [DLV2Step(failBeforeResponse: URLError(.timedOut)), .ok(v2Zip)],
            for: url.absoluteString)
        let dir = try makeStagingDir(named: "retryNet")
        let update = UpdateInfo(
            source: .github, newestShortVersion: "2.0.0",
            downloadURL: url, sha256Hex: try sha256(v2Zip))

        let result = try await makeDownloader().downloadAndVerify(from: update, into: dir)

        #expect(try Data(contentsOf: result.stagedURL) == v2Zip)
        #expect(DLV2StubURLProtocol.recordedRequests.count == 2)
    }

    @Test func resumesPartialDownloadWithRange() async throws {
        DLV2StubURLProtocol.reset()
        let url = URL(string: "https://updates.example.test/downloads/resume.zip")!
        let split = 40
        let first = v2Zip.prefix(split)
        let rest = v2Zip.dropFirst(split)
        DLV2StubURLProtocol.enqueue([
            .shortBody(Data(first), declaredLength: v2Zip.count),
            .range(Data(rest), start: split, total: v2Zip.count),
        ], for: url.absoluteString)
        let dir = try makeStagingDir(named: "resume")
        let progressBox = DLV2Box<[DownloadProgress]>([])
        let update = UpdateInfo(
            source: .github, newestShortVersion: "2.0.0",
            downloadURL: url, sha256Hex: try sha256(v2Zip))

        let result = try await makeDownloader().downloadAndVerify(
            from: update, into: dir, progress: { p in progressBox.with { $0.append(p) } })

        #expect(try Data(contentsOf: result.stagedURL) == v2Zip)
        let requests = DLV2StubURLProtocol.recordedRequests
        #expect(requests.count == 2)
        #expect(requests[0].range == nil)
        #expect(requests[1].range == "bytes=\(split)-")
        let progress = progressBox.with { $0 }
        #expect(progress.contains { $0.attempt == 1 && $0.bytesReceived == Int64(split) })
        #expect(progress.last?.attempt == 2)
        #expect(progress.last?.bytesReceived == Int64(v2Zip.count))
        #expect(try dirFiles(dir) == ["resume.zip"])
    }

    @Test func restartsFreshAfter416() async throws {
        DLV2StubURLProtocol.reset()
        let url = URL(string: "https://updates.example.test/downloads/restart.zip")!
        let split = 40
        DLV2StubURLProtocol.enqueue([
            .shortBody(Data(v2Zip.prefix(split)), declaredLength: v2Zip.count),
            .status(416),
            .ok(v2Zip),
        ], for: url.absoluteString)
        let dir = try makeStagingDir(named: "restart416")
        let update = UpdateInfo(
            source: .github, newestShortVersion: "2.0.0",
            downloadURL: url, sha256Hex: try sha256(v2Zip))

        let result = try await makeDownloader(maxAttempts: 4).downloadAndVerify(from: update, into: dir)

        #expect(try Data(contentsOf: result.stagedURL) == v2Zip)
        let requests = DLV2StubURLProtocol.recordedRequests
        #expect(requests.count == 3)
        #expect(requests[1].range == "bytes=\(split)-")
        #expect(requests[2].range == nil)
    }

    @Test func doesNotRetry404() async throws {
        DLV2StubURLProtocol.reset()
        let url = URL(string: "https://updates.example.test/downloads/missing.zip")!
        DLV2StubURLProtocol.enqueue([.status(404)], for: url.absoluteString)
        let dir = try makeStagingDir(named: "no404")
        let update = UpdateInfo(
            source: .github, newestShortVersion: "2.0.0",
            downloadURL: url, sha256Hex: try sha256(v2Zip))

        do {
            _ = try await makeDownloader().downloadAndVerify(from: update, into: dir)
            Issue.record("expected 404 failure")
        } catch let error as URLError {
            #expect(error.code == .badServerResponse)
            #expect(error.localizedDescription.contains("HTTP 404"))
        }
        #expect(DLV2StubURLProtocol.recordedRequests.count == 1)
        #expect(try dirFiles(dir) == [])
    }

    @Test func doesNotRetrySha256Mismatch() async throws {
        DLV2StubURLProtocol.reset()
        let url = URL(string: "https://updates.example.test/downloads/badsha.zip")!
        DLV2StubURLProtocol.enqueue([.ok(v2Zip)], for: url.absoluteString)
        let dir = try makeStagingDir(named: "badsha")
        let update = UpdateInfo(
            source: .github, newestShortVersion: "2.0.0",
            downloadURL: url, sha256Hex: String(repeating: "0", count: 64))

        do {
            _ = try await makeDownloader().downloadAndVerify(from: update, into: dir)
            Issue.record("expected sha256Mismatch")
        } catch let error as InstallerError {
            guard case .sha256Mismatch = error else {
                Issue.record("wrong InstallerError: \(error)")
                return
            }
        }
        #expect(DLV2StubURLProtocol.recordedRequests.count == 1)
        #expect(try dirFiles(dir) == [])
    }

    @Test func exhaustedRetriesCleanPartialArtifact() async throws {
        DLV2StubURLProtocol.reset()
        let url = URL(string: "https://updates.example.test/downloads/exhaust.zip")!
        let partial = DLV2Step.shortBody(Data(v2Zip.prefix(20)), declaredLength: v2Zip.count)
        DLV2StubURLProtocol.enqueue([partial, partial], for: url.absoluteString)
        let dir = try makeStagingDir(named: "exhaust")
        let update = UpdateInfo(
            source: .github, newestShortVersion: "2.0.0",
            downloadURL: url, sha256Hex: try sha256(v2Zip))

        do {
            _ = try await makeDownloader(maxAttempts: 2).downloadAndVerify(from: update, into: dir)
            Issue.record("expected failure after exhausted retries")
        } catch let error as URLError {
            #expect(error.code == .badServerResponse)
            #expect(error.localizedDescription.contains("content-length mismatch"))
        }
        #expect(DLV2StubURLProtocol.recordedRequests.count == 2)
        #expect(try dirFiles(dir) == [])
    }

    @Test func progressFractionIsBounded() {
        #expect(DownloadProgress(bytesReceived: 50, totalBytes: 100, attempt: 1).fractionCompleted == 0.5)
        #expect(DownloadProgress(bytesReceived: 150, totalBytes: 100, attempt: 1).fractionCompleted == 1.0)
        #expect(DownloadProgress(bytesReceived: 50, totalBytes: nil, attempt: 1).fractionCompleted == nil)
        #expect(DownloadProgress(bytesReceived: 50, totalBytes: 0, attempt: 1).fractionCompleted == nil)
    }
}
