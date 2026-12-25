import Foundation
import Testing
@testable import AppUpdaterCore

@Suite struct BenchmarkHarnessTests {
    @Test func benchmarkResultPassesAtOrBelowThreshold() {
        let pass = BenchmarkResult(name: "x", iterations: 1, durationMilliseconds: 10, thresholdMilliseconds: 10)
        let fail = BenchmarkResult(name: "x", iterations: 1, durationMilliseconds: 10.1, thresholdMilliseconds: 10)
        #expect(pass.passed)
        #expect(!fail.passed)
    }

    @Test func harnessRunsAllLocalBenchmarksAndPassesGenerousThresholds() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-benchmark-\(UUID().uuidString)", isDirectory: true)
        let app = root.appendingPathComponent("Fixture.app/Contents")
        try FileManager.default.createDirectory(
            at: app.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
        let plist: [String: Any] = [
            "CFBundleIdentifier": "io.appupdater.benchfixture",
            "CFBundleName": "Fixture",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: app.appendingPathComponent("Info.plist"))

        let report = await BenchmarkHarness.run(scanDirectories: [root])
        #expect(report.results.count == 5)
        #expect(report.results.map(\.name) == [
            "version-comparator", "version-oracle", "rule-evaluation",
            "check-json-roundtrip", "inventory-scan",
        ])
        #expect(report.results.allSatisfy { $0.passed })
        #expect(report.passed)
        let scan = try #require(report.results.last)
        #expect(scan.iterations == 1)
        #expect(scan.detail.contains("apps=1"))
    }
}
