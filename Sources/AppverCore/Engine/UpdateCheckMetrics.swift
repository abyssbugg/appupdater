// UpdateCheckMetrics.swift — Updatest engine telemetry parity: per-app and
// per-source check timing with slowest-app attribution. Pure aggregation over
// the timings recorded by UpdateCheckEngine; no I/O, no clock reads.

import Foundation

/// One source attempt's timing for one app.
public struct SourceTiming: Codable, Hashable, Sendable {
    public var kind: SourceKind
    public var duration: TimeInterval
    public var succeeded: Bool
    public var finishedAt: Date

    public init(kind: SourceKind, duration: TimeInterval, succeeded: Bool, finishedAt: Date) {
        self.kind = kind
        self.duration = duration
        self.succeeded = succeeded
        self.finishedAt = finishedAt
    }
}

/// One app's check timing with its per-source breakdown.
public struct AppCheckTiming: Codable, Hashable, Sendable {
    public var appName: String
    public var duration: TimeInterval
    public var sourceDurations: [SourceTiming]

    public init(appName: String, duration: TimeInterval, sourceDurations: [SourceTiming]) {
        self.appName = appName
        self.duration = duration
        self.sourceDurations = sourceDurations
    }
}

/// Aggregate metrics for one source across a batch.
public struct SourceCheckMetrics: Codable, Hashable, Sendable {
    public var kind: SourceKind
    public var checkCount: Int
    public var updateCount: Int
    public var failureCount: Int
    public var lastFinish: Date?
    public var slowestAppName: String?
    public var slowestDuration: TimeInterval?

    public init(
        kind: SourceKind,
        checkCount: Int = 0,
        updateCount: Int = 0,
        failureCount: Int = 0,
        lastFinish: Date? = nil,
        slowestAppName: String? = nil,
        slowestDuration: TimeInterval? = nil
    ) {
        self.kind = kind
        self.checkCount = checkCount
        self.updateCount = updateCount
        self.failureCount = failureCount
        self.lastFinish = lastFinish
        self.slowestAppName = slowestAppName
        self.slowestDuration = slowestDuration
    }
}

/// Batch-level telemetry: start time, per-app timings, slowest app, and
/// per-source aggregates.
public struct UpdateCheckMetrics: Codable, Hashable, Sendable {
    public var batchStart: Date
    public var metrics: [AppCheckTiming]
    public var slowestApp: AppCheckTiming?
    public var sourceMetrics: [SourceCheckMetrics]

    public init(
        batchStart: Date,
        metrics: [AppCheckTiming],
        slowestApp: AppCheckTiming?,
        sourceMetrics: [SourceCheckMetrics]
    ) {
        self.batchStart = batchStart
        self.metrics = metrics
        self.slowestApp = slowestApp
        self.sourceMetrics = sourceMetrics
    }

    public static func from(checks: [UpdateCheck], batchStart: Date) -> UpdateCheckMetrics {
        let appTimings = checks.map { check in
            AppCheckTiming(
                appName: check.app.name,
                duration: check.duration ?? 0,
                sourceDurations: check.timings ?? [])
        }
        let slowest = appTimings.max { lhs, rhs in lhs.duration < rhs.duration }

        var byKind: [SourceKind: SourceCheckMetrics] = [:]
        for check in checks {
            for timing in check.timings ?? [] {
                var aggregate = byKind[timing.kind] ?? SourceCheckMetrics(kind: timing.kind)
                aggregate.checkCount += 1
                if let last = aggregate.lastFinish {
                    if timing.finishedAt > last { aggregate.lastFinish = timing.finishedAt }
                } else {
                    aggregate.lastFinish = timing.finishedAt
                }
                if aggregate.slowestDuration == nil || timing.duration > (aggregate.slowestDuration ?? 0) {
                    aggregate.slowestDuration = timing.duration
                    aggregate.slowestAppName = check.app.name
                }
                byKind[timing.kind] = aggregate
            }
            if let resolved = check.resolved {
                var aggregate = byKind[resolved.source] ?? SourceCheckMetrics(kind: resolved.source)
                aggregate.updateCount += 1
                byKind[resolved.source] = aggregate
            }
            for failure in check.failures {
                var aggregate = byKind[failure.kind] ?? SourceCheckMetrics(kind: failure.kind)
                aggregate.failureCount += 1
                byKind[failure.kind] = aggregate
            }
        }
        let sourceMetrics = byKind.values.sorted { lhs, rhs in
            lhs.kind.rawValue < rhs.kind.rawValue
        }
        return UpdateCheckMetrics(
            batchStart: batchStart,
            metrics: appTimings,
            slowestApp: slowest,
            sourceMetrics: sourceMetrics)
    }
}
