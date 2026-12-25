import Foundation

/// One measured benchmark with its threshold verdict.
public struct BenchmarkResult: Codable, Hashable, Sendable {
    public var name: String
    public var iterations: Int
    public var durationMilliseconds: Double
    public var thresholdMilliseconds: Double
    public var passed: Bool
    public var detail: String

    public init(
        name: String,
        iterations: Int,
        durationMilliseconds: Double,
        thresholdMilliseconds: Double,
        detail: String = ""
    ) {
        self.name = name
        self.iterations = iterations
        self.durationMilliseconds = durationMilliseconds
        self.thresholdMilliseconds = thresholdMilliseconds
        self.passed = durationMilliseconds <= thresholdMilliseconds
        self.detail = detail
    }
}

/// Full `--benchmark` report (T20): deterministic local measurements with
/// explicit thresholds; `passed` is the AND of every result.
public struct BenchmarkReport: Codable, Hashable, Sendable {
    public var generatedAt: Date
    public var passed: Bool
    public var results: [BenchmarkResult]
    public var notes: [String]

    public init(generatedAt: Date, results: [BenchmarkResult], notes: [String] = []) {
        self.generatedAt = generatedAt
        self.results = results
        self.notes = notes
        self.passed = results.allSatisfy(\.passed)
    }
}

/// Local benchmark harness for CI thresholds: comparator, oracle, rule
/// evaluation, JSON round-trip and a real inventory scan. No network calls.
public enum BenchmarkHarness {
    public static let comparatorThresholdMs: Double = 3_000
    public static let oracleThresholdMs: Double = 3_000
    public static let rulesThresholdMs: Double = 2_000
    public static let jsonThresholdMs: Double = 2_000
    public static let scanThresholdMs: Double = 15_000

    public static func run(
        scanDirectories: [URL]? = nil,
        now: Date = Date()
    ) async -> BenchmarkReport {
        var results: [BenchmarkResult] = []
        var notes: [String] = []

        // 1. Version comparator throughput.
        let comparatorIterations = 100_000
        let comparatorStart = ProcessInfo.processInfo.systemUptime
        var comparatorSink = 0
        let versions = ["1.2.3", "1.10.0", "2.0.0-beta.1", "1.2.3+meta", "0.9.9"]
        for index in 0..<comparatorIterations {
            let left = AppVersion(versions[index % versions.count])
            let right = AppVersion(versions[(index + 1) % versions.count])
            if left.compare(to: right) != .equal { comparatorSink += 1 }
        }
        let comparatorDuration = (ProcessInfo.processInfo.systemUptime - comparatorStart) * 1000
        results.append(BenchmarkResult(
            name: "version-comparator",
            iterations: comparatorIterations,
            durationMilliseconds: comparatorDuration,
            thresholdMilliseconds: comparatorThresholdMs,
            detail: "sink=\(comparatorSink)"))

        // 2. Version oracle resolution throughput.
        let oracleIterations = 50_000
        let oracleStart = ProcessInfo.processInfo.systemUptime
        let oracle = VersionOracle()
        let update = UpdateInfo(
            source: .cask, newestShortVersion: "2.0.0", newestBundleVersion: "200",
            confidence: .high)
        var oracleSink = 0
        for _ in 0..<oracleIterations {
            if oracle.resolve(
                candidates: [update],
                installedShortVersion: "1.9.0",
                installedBundleVersion: "190") != nil {
                oracleSink += 1
            }
        }
        let oracleDuration = (ProcessInfo.processInfo.systemUptime - oracleStart) * 1000
        results.append(BenchmarkResult(
            name: "version-oracle",
            iterations: oracleIterations,
            durationMilliseconds: oracleDuration,
            thresholdMilliseconds: oracleThresholdMs,
            detail: "resolved=\(oracleSink)"))

        // 3. Rule evaluation throughput.
        let ruleIterations = 20_000
        let rules = [
            IgnoreRule(kind: .ignoreBundle, bundleIdentifier: "com.example.ignored"),
            IgnoreRule(kind: .ignoreVersion, bundleIdentifier: "com.example.pinned", version: "1.0"),
            IgnoreRule(kind: .noAutoCheck, bundleIdentifier: "com.example.manual"),
        ]
        let rulesStart = ProcessInfo.processInfo.systemUptime
        var ruleSink = 0
        for index in 0..<ruleIterations {
            let decision = RuleStore.evaluate(
                rules: rules,
                bundleIdentifier: index % 3 == 0 ? "com.example.ignored" : "com.example.other",
                version: "1.0")
            if decision.ignoredBundle || decision.ignoredVersion || !decision.autoCheck {
                ruleSink += 1
            }
        }
        let rulesDuration = (ProcessInfo.processInfo.systemUptime - rulesStart) * 1000
        results.append(BenchmarkResult(
            name: "rule-evaluation",
            iterations: ruleIterations,
            durationMilliseconds: rulesDuration,
            thresholdMilliseconds: rulesThresholdMs,
            detail: "matched=\(ruleSink)"))

        // 4. UpdateCheck JSON round-trip throughput.
        let jsonIterations = 500
        let check = UpdateCheck(
            app: InstalledApp(
                bundleIdentifier: "com.example.app", name: "Example",
                path: "/Applications/Example.app", shortVersion: "1.0"),
            candidates: [update],
            failures: [],
            resolved: update)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let jsonStart = ProcessInfo.processInfo.systemUptime
        var jsonSink = 0
        for _ in 0..<jsonIterations {
            if let data = try? encoder.encode(check),
               let back = try? decoder.decode(UpdateCheck.self, from: data),
               back.verdict == "update" {
                jsonSink += 1
            }
        }
        let jsonDuration = (ProcessInfo.processInfo.systemUptime - jsonStart) * 1000
        results.append(BenchmarkResult(
            name: "check-json-roundtrip",
            iterations: jsonIterations,
            durationMilliseconds: jsonDuration,
            thresholdMilliseconds: jsonThresholdMs,
            detail: "roundtrips=\(jsonSink)"))

        // 5. Real inventory scan.
        let roots: [URL]
        if let scanDirectories, !scanDirectories.isEmpty {
            roots = scanDirectories
        } else {
            roots = DefaultScanRoots.roots()
        }
        let scanStart = ProcessInfo.processInfo.systemUptime
        do {
            let apps = try await ProductionAppScanner().scan(directoryURLs: roots)
            let scanDuration = (ProcessInfo.processInfo.systemUptime - scanStart) * 1000
            results.append(BenchmarkResult(
                name: "inventory-scan",
                iterations: apps.count,
                durationMilliseconds: scanDuration,
                thresholdMilliseconds: scanThresholdMs,
                detail: "apps=\(apps.count) roots=\(roots.count)"))
        } catch {
            let scanDuration = (ProcessInfo.processInfo.systemUptime - scanStart) * 1000
            notes.append("inventory scan failed: \(error)")
            results.append(BenchmarkResult(
                name: "inventory-scan",
                iterations: 0,
                durationMilliseconds: scanDuration,
                thresholdMilliseconds: 0,
                detail: "scan failed: \(error)"))
        }

        return BenchmarkReport(generatedAt: now, results: results, notes: notes)
    }
}
