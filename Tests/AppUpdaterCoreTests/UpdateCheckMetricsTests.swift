// Engine telemetry tests: per-app/per-source timings, slowest-app attribution,
// and per-source aggregate metrics.

import Foundation
import Testing
@testable import AppUpdaterCore

private struct MetricsSlowSource: UpdateSource {
    static var kind: SourceKind { .cask }

    func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        try await Task.sleep(nanoseconds: 60_000_000)
        return UpdateInfo(source: .cask, newestShortVersion: "2.0.0")
    }
}

private struct MetricsFastSource: UpdateSource {
    static var kind: SourceKind { .sparkle }

    func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        UpdateInfo(source: .sparkle, newestShortVersion: "1.5.0")
    }
}

private struct MetricsFailingSource: UpdateSource {
    static var kind: SourceKind { .github }

    struct Boom: Error {}
    func fetchUpdateInfo(for app: InstalledApp) async throws -> UpdateInfo? {
        throw Boom()
    }
}

@Suite(.serialized)
struct UpdateCheckMetricsTests {
    private func app(_ name: String) -> InstalledApp {
        InstalledApp(
            bundleIdentifier: "com.example.\(name.lowercased())",
            name: name,
            path: "/Applications/\(name).app",
            shortVersion: "1.0")
    }

    @Test func batchMetricsAggregatePerAppAndPerSource() async {
        let engine = UpdateCheckEngine(
            sources: [MetricsSlowSource(), MetricsFastSource(), MetricsFailingSource()])
        let apps = [app("Alpha"), app("Beta")]
        let result = await engine.checkAllWithMetrics(apps: apps, maxConcurrent: 2, deadline: 5)

        #expect(result.checks.count == 2)
        #expect(result.metrics.metrics.count == 2)
        #expect(result.metrics.slowestApp?.appName == "Alpha" || result.metrics.slowestApp?.appName == "Beta")
        #expect((result.metrics.slowestApp?.duration ?? 0) >= 0.05)

        let cask = result.metrics.sourceMetrics.first { $0.kind == .cask }
        #expect(cask?.checkCount == 2)
        #expect(cask?.updateCount == 2)
        #expect(cask?.failureCount == 0)
        #expect(cask?.slowestDuration ?? 0 >= 0.05)
        #expect(cask?.lastFinish != nil)

        let sparkle = result.metrics.sourceMetrics.first { $0.kind == .sparkle }
        #expect(sparkle?.checkCount == 2)
        #expect(sparkle?.updateCount == 0)

        let github = result.metrics.sourceMetrics.first { $0.kind == .github }
        #expect(github?.checkCount == 2)
        #expect(github?.failureCount == 2)

        let first = result.checks[0]
        #expect(first.timings?.count == 3)
        #expect(first.duration ?? 0 >= 0.05)
    }

    @Test func singleCheckRecordsTimingsAndDuration() async {
        let engine = UpdateCheckEngine(sources: [MetricsFastSource()])
        let check = await engine.check(app: app("Solo"))
        #expect(check.timings?.count == 1)
        #expect(check.timings?.first?.kind == .sparkle)
        #expect(check.timings?.first?.succeeded == true)
        #expect((check.duration ?? 0) >= 0)
    }
}
