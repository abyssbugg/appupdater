// T14 engine reliability tests: bounded concurrency, overall deadline, and
// honest partial results. Hermetic: no network.

import Foundation
import Testing
@testable import AppUpdaterCore

private final class EngineBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ initial: Value) { value = initial }
    func with<Result>(_ mutate: (inout Value) -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return mutate(&value)
    }
}

private struct ProbeState: Sendable {
    var active = 0
    var maxActive = 0
    var calls = 0
}

private struct ConcurrencyProbeSource: UpdateSource {
    static var kind: SourceKind { .cask }
    let state: EngineBox<ProbeState>
    let delayNanoseconds: UInt64

    func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        state.with { s in
            s.active += 1
            s.calls += 1
            s.maxActive = max(s.maxActive, s.active)
        }
        try? await Task.sleep(nanoseconds: delayNanoseconds)
        state.with { s in s.active -= 1 }
        return nil
    }
}

private struct SoftSlowSource: UpdateSource {
    static var kind: SourceKind { .cask }

    func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        try await Task.sleep(nanoseconds: 5_000_000_000)
        return UpdateInfo(source: .cask, newestShortVersion: "9.9.9")
    }
}

private struct SoftFastSource: UpdateSource {
    static var kind: SourceKind { .sparkle }

    func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        UpdateInfo(source: .sparkle, newestShortVersion: "2.0.0")
    }
}

private struct DeadlineSource: UpdateSource {
    static var kind: SourceKind { .cask }

    func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        if app.name == "Slow" {
            try await Task.sleep(nanoseconds: 5_000_000_000)
        }
        return nil
    }
}

@Suite(.serialized)
struct EngineConcurrencyTests {
    private func app(_ name: String) -> InstalledApp {
        InstalledApp(
            bundleIdentifier: "com.example.\(name.lowercased())",
            name: name,
            path: "/Applications/\(name).app",
            shortVersion: "1.0")
    }

    @Test func checkAllBoundsConcurrentChecks() async {
        let state = EngineBox(ProbeState())
        let source = ConcurrencyProbeSource(state: state, delayNanoseconds: 30_000_000)
        let engine = UpdateCheckEngine(sources: [source])
        let apps = (0..<12).map { app("App\($0)") }

        let checks = await engine.checkAll(apps: apps, maxConcurrent: 3, deadline: 5)

        #expect(checks.count == 12)
        #expect(checks.map(\.app.name) == apps.map(\.name))
        let snapshot = state.with { $0 }
        #expect(snapshot.calls == 12)
        #expect(snapshot.maxActive <= 3)
        #expect(snapshot.maxActive >= 2)
        #expect(snapshot.active == 0)
    }

    @Test func checkAllReturnsPartialResultsAtOverallDeadline() async {
        let engine = UpdateCheckEngine(sources: [DeadlineSource()])
        let apps = [app("Slow"), app("Fast1"), app("Fast2"), app("Fast3")]
        let started = Date()

        let checks = await engine.checkAll(apps: apps, maxConcurrent: 2, deadline: 0.15)

        let elapsed = Date().timeIntervalSince(started)
        #expect(elapsed < 2.0)
        #expect(checks.count == 4)
        #expect(checks[0].app.name == "Slow")
        #expect(checks[0].verdict == "failed")
        #expect(checks[0].failures.contains { $0.message.contains("deadline") })
        for index in 1..<4 {
            #expect(checks[index].verdict == "unknown")
            #expect(checks[index].failures.isEmpty)
        }
    }

    @Test func softTimeoutDoesNotBlockBatchAndRecordsSource() async {
        let engine = UpdateCheckEngine(
            sources: [SoftSlowSource(), SoftFastSource()],
            sourceTimeout: 0.1)
        let started = Date()
        let check = await engine.check(app: app("Soft"))

        let elapsed = Date().timeIntervalSince(started)
        #expect(elapsed < 1.5)
        #expect(check.softTimedOutSources == [.cask])
        #expect(check.failures.contains { $0.kind == .cask && $0.message.contains("soft timeout") })
        #expect(check.resolved?.source == .sparkle)
        #expect(check.resolved?.newestShortVersion == "2.0.0")
    }

    @Test func zeroDeadlineReturnsAllTimedOutWithoutCallingSources() async {
        let state = EngineBox(ProbeState())
        let source = ConcurrencyProbeSource(state: state, delayNanoseconds: 1_000_000)
        let engine = UpdateCheckEngine(sources: [source])
        let apps = [app("A"), app("B")]

        let checks = await engine.checkAll(apps: apps, maxConcurrent: 2, deadline: 0)

        #expect(checks.count == 2)
        #expect(checks.allSatisfy { $0.verdict == "failed" })
        #expect(checks.allSatisfy { $0.failures.contains { $0.message.contains("deadline") } })
        #expect(state.with { $0.calls } == 0)
    }
}
