import Foundation

/// Orchestrates one app's update check across the configured sources and resolves the
/// result with the owner-locked precedence (`VersionOracle.sourcePrecedence`:
/// cask > sparkle > mas > github; unknown never wins while others exist).
///
/// Policies (v1, documented):
/// - Sources are attempted in precedence order; every source that produces a claim is
///   recorded as a candidate (ordering preserved), so a report manifest can show the full
///   truth of what was learned, not just the winner.
/// - A source that THROWS does not abort the check for the app: its kind and error
///   message are recorded in `failures` and the remaining sources still run. Honesty
///   over silence — a failed lookup is visible in the report.
/// - Resolution is VersionOracle's verdict, including its "strongest source's verdict
///   is final (no fall-through)" rule: if cask (strongest source attempted) says the
///   install is current, a newer sparkle claim does NOT override it.
/// - This engine performs NO writes and NO downloads. It only produces claims.
/// - MANUAL-OVER-BUILTIN (owner-locked gap-sprint decision): when the optional
///   `manualSource` resolver yields a source for an app, that pin is an owner
///   attestation and that source is the ONLY one consulted for the app —
///   built-ins are not queried (no surprise network traffic), the claim still
///   passes the standard strictly-greater gate at resolve time, and a pinned
///   source's throw is recorded verbatim in `failures`.
public struct UpdateCheckEngine: Sendable {
    /// Sources in precedence order (sorted from `VersionOracle.sourcePrecedence`).
    public let sortedSources: [any UpdateSource]

    /// Per-app manual pin seam (nil = no manual behavior; built-ins run as before).
    public let manualSource: ManualSourceResolver?

    /// Feed-derivation seam (nil = off; the feedderive lane's pure module plugs in
    /// here). For apps that declare NO `sparkleFeedURL`, derived candidate feeds
    /// (AppCenter/Hockey/DevMate) are attempted through the Sparkle source, each
    /// claim annotated with its derivation provenance. Declared feeds always win —
    /// derivation never doubles up a declared check.
    public let feedDerivation: FeedDerivationResolver?
    /// Verified-install seam (nil = off): a resolved claim that a recorded
    /// verified apply already delivered (vendor artifact under-declares its
    /// version) reads "current" with a note. See VerifiedInstallLedger.
    public let verifiedInstalls: VerifiedInstallLedger?
    /// Clock seam for `InstalledApp.checkedAt` stamps (tests pin it).
    let now: @Sendable () -> Date
    /// Soft per-source timeout in seconds (Updatest SparkleService.updateTimeout
    /// parity): a slow source is recorded as a soft-timeout failure and the
    /// batch continues with the remaining sources. nil/≤0 disables the bound.
    public let sourceTimeout: TimeInterval?

    /// Upper bound on derived feeds attempted per app (bounds network fan-out).
    static let maxDerivedFeedAttempts = 3

    /// Build an engine. Sources are automatically sorted into precedence order;
    /// unknown-kind sources are kept last (still attempted, winners recorded honestly).
    public init(
        sources: [any UpdateSource],
        manualSource: ManualSourceResolver? = nil,
        verifiedInstalls: VerifiedInstallLedger? = nil,
        feedDerivation: FeedDerivationResolver? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        sourceTimeout: TimeInterval? = 20
    ) {
        let precedence = VersionOracle.sourcePrecedence
        let rank: (SourceKind) -> Int = { kind in
            precedence.firstIndex(of: kind) ?? precedence.count
        }
        self.sortedSources = sources.sorted { rank($0.kindValue) < rank($1.kindValue) }
        self.manualSource = manualSource
        self.feedDerivation = feedDerivation
        self.verifiedInstalls = verifiedInstalls
        self.now = now
        self.sourceTimeout = sourceTimeout
    }

    /// Run one source for one app, appending its claim (or verbatim failure).
    /// A source that exceeds `sourceTimeout` is recorded as a soft-timeout
    /// failure and cancelled; the remaining sources still run.
    private func attempt(
        _ source: any UpdateSource,
        app: InstalledApp,
        into candidates: inout [UpdateInfo],
        failures: inout [CheckSourceFailure],
        softTimedOut: inout [SourceKind],
        timings: inout [SourceTiming]
    ) async {
        let startedAt = Date()
        let outcome = await fetchWithSoftTimeout(source, app: app, timeout: sourceTimeout)
        timings.append(SourceTiming(
            kind: source.kindValue,
            duration: Date().timeIntervalSince(startedAt),
            succeeded: !outcome.timedOut && outcome.errorMessage == nil,
            finishedAt: Date()))
        if outcome.timedOut {
            softTimedOut.append(source.kindValue)
            let budget = String(format: "%.1f", sourceTimeout ?? 0)
            failures.append(
                CheckSourceFailure(
                    kind: source.kindValue,
                    message: "soft timeout after \(budget)s — source did not block the batch"
                )
            )
            return
        }
        if let info = outcome.info {
            candidates.append(info)
        } else if let message = outcome.errorMessage {
            failures.append(CheckSourceFailure(kind: source.kindValue, message: message))
        }
    }

    private struct SoftTimeoutOutcome: Sendable {
        var info: UpdateInfo?
        var errorMessage: String?
        var timedOut: Bool
    }

    private func fetchWithSoftTimeout(
        _ source: any UpdateSource,
        app: InstalledApp,
        timeout: TimeInterval?
    ) async -> SoftTimeoutOutcome {
        guard let timeout, timeout > 0 else {
            do {
                return SoftTimeoutOutcome(
                    info: try await source.fetchUpdateInfo(for: app),
                    errorMessage: nil,
                    timedOut: false)
            } catch {
                return SoftTimeoutOutcome(
                    info: nil, errorMessage: String(describing: error), timedOut: false)
            }
        }
        let gate = CheckRaceGate()
        return await withCheckedContinuation { continuation in
            let work = Task {
                do {
                    let info = try await source.fetchUpdateInfo(for: app)
                    if gate.claim() {
                        continuation.resume(returning: SoftTimeoutOutcome(
                            info: info, errorMessage: nil, timedOut: false))
                    }
                } catch {
                    if gate.claim() {
                        continuation.resume(returning: SoftTimeoutOutcome(
                            info: nil, errorMessage: String(describing: error), timedOut: false))
                    }
                }
            }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                if gate.claim() {
                    work.cancel()
                    continuation.resume(returning: SoftTimeoutOutcome(
                        info: nil, errorMessage: nil, timedOut: true))
                }
            }
        }
    }

    /// Run every source for one app and resolve a verdict. Network errors are captured,
    /// not thrown, so a dead cask network still lets sparkle/MAS produce claims.
    public func check(app: InstalledApp) async -> UpdateCheck {
        let checkStartedAt = Date()
        var candidates: [UpdateInfo] = []
        var failures: [CheckSourceFailure] = []
        var softTimedOut: [SourceKind] = []
        var timings: [SourceTiming] = []

        if let manualSource, let pinned = await manualSource.resolve(app) {
            // Manual pin: the pinned source is the ONLY source consulted for
            // this app (see header policy). Built-ins stay silent.
            await attempt(pinned, app: app, into: &candidates, failures: &failures, softTimedOut: &softTimedOut, timings: &timings)
        } else if let sparkleIndex = sortedSources.firstIndex(where: { $0.kindValue == .sparkle }),
                  app.sparkleFeedURL == nil,
                  let derivation = feedDerivation {
            // No declared feed + derivation enabled: the Sparkle source runs
            // against DERIVED feeds only (bounded), each claim annotated with
            // its derivation provenance. All other sources run normally.
            for source in sortedSources where source.kindValue != .sparkle {
                await attempt(source, app: app, into: &candidates, failures: &failures, softTimedOut: &softTimedOut, timings: &timings)
            }
            let sparkle = sortedSources[sparkleIndex]
            for candidate in derivation.derive(app).prefix(Self.maxDerivedFeedAttempts) {
                var derivedApp = app
                derivedApp.sparkleFeedURL = candidate.url.absoluteString
                await attempt(sparkle, app: derivedApp, into: &candidates, failures: &failures, softTimedOut: &softTimedOut, timings: &timings)
                // Annotate the freshest sparkle claim (if any) with provenance.
                if let last = candidates.last, last.source == .sparkle {
                    candidates[candidates.count - 1].sourceDetail =
                        (last.sourceDetail.map { $0 + "; " } ?? "")
                        + "feed derived from \(candidate.framework) (\(candidate.derivation))"
                }
            }
        } else {
            for source in sortedSources {
                await attempt(source, app: app, into: &candidates, failures: &failures, softTimedOut: &softTimedOut, timings: &timings)
            }
        }

        let resolved = VersionOracle().resolve(
            candidates: candidates,
            installedShortVersion: app.shortVersion,
            installedBundleVersion: app.bundleVersion,
            installedBundleIdentifier: app.bundleIdentifier
        )
        // Stamp WHEN this app was checked: `InstalledApp.checkedAt` existed but
        // was never set, so "Recently Checked" sorting and the detail pane's
        // "checked … ago" had nothing to show (live finding 2026-10-30).
        var checkedApp = app
        checkedApp.checkedAt = now()
        let check = UpdateCheck(
            app: checkedApp,
            candidates: candidates,
            failures: failures,
            resolved: resolved,
            softTimedOutSources: softTimedOut.isEmpty ? nil : softTimedOut,
            timings: timings,
            duration: Date().timeIntervalSince(checkStartedAt)
        )
        return verifiedInstalls?.apply(to: check) ?? check
    }

    /// Check many apps with BOUNDED concurrency and an OVERALL deadline,
    /// returning results in INPUT order so reports stay deterministic.
    ///
    /// - `maxConcurrent`: maximum in-flight app checks (default 6; clamped to
    ///   at least 1). A sliding window keeps the pipeline full without
    ///   fanning out one task per app.
    /// - `deadline`: overall wall-clock budget in seconds (default 180; nil =
    ///   no deadline). Apps that do not finish in time are returned as honest
    ///   partial results: verdict "failed" with a deadline failure note.
    ///   A timed-out check task is cancelled; the caller gets the partial
    ///   result set immediately rather than waiting for a hung source.
    public func checkAll(
        apps: [InstalledApp],
        maxConcurrent: Int = 6,
        deadline: TimeInterval? = 180
    ) async -> [UpdateCheck] {
        guard !apps.isEmpty else { return [] }
        let limit = max(1, min(maxConcurrent, apps.count))
        let deadlineDate = deadline.map { Date().addingTimeInterval(max(0, $0)) }
        var landing: [UpdateCheck?] = Array(repeating: nil, count: apps.count)
        var nextIndex = 0

        func remaining() -> TimeInterval? {
            deadlineDate.map { max(0, $0.timeIntervalSinceNow) }
        }

        await withTaskGroup(of: (Int, UpdateCheck).self) { group in
            func addTask(_ index: Int) {
                let app = apps[index]
                group.addTask { [self] in
                    if let remaining = remaining(), remaining <= 0 {
                        return (index, Self.deadlineCheck(app: app, deadline: deadline))
                    }
                    if let check = await checkWithTimeout(app: app, timeout: remaining()) {
                        return (index, check)
                    }
                    return (index, Self.deadlineCheck(app: app, deadline: deadline))
                }
            }

            while nextIndex < limit {
                addTask(nextIndex)
                nextIndex += 1
            }
            while let (index, check) = await group.next() {
                landing[index] = check
                if nextIndex < apps.count {
                    if let remaining = remaining(), remaining <= 0 {
                        while nextIndex < apps.count {
                            landing[nextIndex] = Self.deadlineCheck(
                                app: apps[nextIndex], deadline: deadline)
                            nextIndex += 1
                        }
                    } else {
                        addTask(nextIndex)
                        nextIndex += 1
                    }
                }
            }
        }

        return landing.enumerated().map { index, check in
            check ?? Self.deadlineCheck(app: apps[index], deadline: deadline)
        }
    }

    /// Batch check that also returns aggregate telemetry (per-app timings,
    /// slowest app, per-source metrics). `checkAll` remains the plain API.
    public func checkAllWithMetrics(
        apps: [InstalledApp],
        maxConcurrent: Int = 6,
        deadline: TimeInterval? = 180
    ) async -> (checks: [UpdateCheck], metrics: UpdateCheckMetrics) {
        let batchStart = Date()
        let checks = await checkAll(apps: apps, maxConcurrent: maxConcurrent, deadline: deadline)
        return (checks, UpdateCheckMetrics.from(checks: checks, batchStart: batchStart))
    }

    /// Runs one app check under an optional per-app timeout. The timeout is
    /// enforced with an unstructured task + one-shot gate so a source that
    /// ignores cancellation cannot hold the whole batch past the deadline.
    private func checkWithTimeout(app: InstalledApp, timeout: TimeInterval?) async -> UpdateCheck? {
        guard let timeout else { return await check(app: app) }
        guard timeout > 0 else { return nil }
        let gate = CheckRaceGate()
        return await withCheckedContinuation { continuation in
            let work = Task { [self] in
                let result = await check(app: app)
                if gate.claim() {
                    continuation.resume(returning: result)
                }
            }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                if gate.claim() {
                    work.cancel()
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    private static func deadlineCheck(app: InstalledApp, deadline: TimeInterval?) -> UpdateCheck {
        let budget = deadline.map { String(format: "%.1f", $0) } ?? "unknown"
        return UpdateCheck(
            app: app,
            candidates: [],
            failures: [CheckSourceFailure(
                kind: .unknown,
                message: "check deadline exceeded (\(budget)s overall budget) — partial result")],
            resolved: nil)
    }
}

/// One-shot race gate for the per-app deadline (thread-safe, Sendable).
private final class CheckRaceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var claimed = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if claimed { return false }
        claimed = true
        return true
    }
}

// MARK: - Feed-derivation resolver seam

/// Derived-Sparkle-feed seam (coordinator-owned; the feedderive lane's pure
/// module plugs in here). Given one app, yield the candidate feeds derivable
/// from update frameworks embedded inside its bundle (may be empty — honest
/// cannot-derive). The engine attempts each through the Sparkle source, capped,
/// only when the app declares NO feed of its own.
public struct FeedDerivationResolver: Sendable {
    public typealias Derive = @Sendable (InstalledApp) -> [DerivedSparkleFeed]
    public let derive: Derive

    public init(_ derive: @escaping Derive) {
        self.derive = derive
    }
}

// MARK: - Manual-source resolver seam

/// Per-app manual source pin seam (coordinator-owned; the manual-sources wave
/// plugs its store in here). Given one app, yield the ONE `UpdateSource` that
/// must exclusively be consulted for it, or nil when the app has no pin.
///
/// Semantics (owner-locked manual-over-builtin): a pin is an owner attestation
/// — the engine runs ONLY the pinned source for that app (built-ins are never
/// queried for it), and the resulting claim still goes through the standard
/// strictly-greater comparison at resolve time, so pinning never manufactures
/// an update that the installed version refutes.
public struct ManualSourceResolver: Sendable {
    public typealias Resolve = @Sendable (InstalledApp) async -> (any UpdateSource)?
    public let resolve: Resolve

    public init(_ resolve: @escaping Resolve) {
        self.resolve = resolve
    }
}

extension UpdateSource {
    /// Access a source's declared kind through the existential protocol value
    /// (the frozen protocol declares `kind` as `static`, so this is the portal).
    var kindValue: SourceKind { type(of: self).kind }
}

/// Honest failure record for one source attempt on one app.
public struct CheckSourceFailure: Codable, Hashable, Sendable {
    public var kind: SourceKind
    public var message: String

    public init(kind: SourceKind, message: String) {
        self.kind = kind
        self.message = message
    }
}

/// Per-app result of an orchestrated check.
public struct UpdateCheck: Codable, Hashable, Sendable {
    public var app: InstalledApp
    /// Every claim produced, in the order sources were attempted (precedence order).
    public var candidates: [UpdateInfo]
    /// Sources that threw during lookup, with their error text.
    public var failures: [CheckSourceFailure]
    /// VersionOracle's verdict — nil means "no update claim survives the comparison".
    public var resolved: UpdateInfo?
    /// Machine-readable verdict, stored so JSON reports carry it verbatim.
    /// Honest strings, never "success" theater:
    /// - "update": a resolved claim exists
    /// - "current": sources produced claims but none beat the installed version
    /// - "failed": every source either failed or produced nothing, so nothing is known
    /// - "unknown": sources succeeded but produced no claims for this app identity
    public var verdict: String
    /// Set when a verified-install record turned a resolved claim into
    /// "current" (VerifiedInstallLedger). nil otherwise; additive Codable.
    public var verifiedInstallNote: String?
    /// Sources that hit the soft per-source timeout (nil when none did).
    public var softTimedOutSources: [SourceKind]?
    /// Per-source timing breakdown for this app check (nil on legacy JSON).
    public var timings: [SourceTiming]?
    /// Total wall-clock duration of this app check (nil on legacy JSON).
    public var duration: TimeInterval?

    public init(
        app: InstalledApp,
        candidates: [UpdateInfo],
        failures: [CheckSourceFailure] = [],
        resolved: UpdateInfo?,
        softTimedOutSources: [SourceKind]? = nil,
        timings: [SourceTiming]? = nil,
        duration: TimeInterval? = nil
    ) {
        self.app = app
        self.candidates = candidates
        self.failures = failures
        self.resolved = resolved
        self.softTimedOutSources = softTimedOutSources
        self.timings = timings
        self.duration = duration
        self.verdict = Self.computeVerdict(
            resolved: resolved,
            candidates: candidates,
            failures: failures
        )
    }

    /// Semantic equality: telemetry (timings/duration) is excluded so two
    /// engines producing the same verdict compare equal.
    public static func == (lhs: UpdateCheck, rhs: UpdateCheck) -> Bool {
        lhs.app == rhs.app
            && lhs.candidates == rhs.candidates
            && lhs.failures == rhs.failures
            && lhs.resolved == rhs.resolved
            && lhs.verdict == rhs.verdict
            && lhs.verifiedInstallNote == rhs.verifiedInstallNote
            && lhs.softTimedOutSources == rhs.softTimedOutSources
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(app)
        hasher.combine(candidates)
        hasher.combine(failures)
        hasher.combine(resolved)
        hasher.combine(verdict)
        hasher.combine(verifiedInstallNote)
        hasher.combine(softTimedOutSources)
    }

    private static func computeVerdict(resolved: UpdateInfo?, candidates: [UpdateInfo], failures: [CheckSourceFailure]) -> String {
        if resolved != nil { return "update" }
        if candidates.isEmpty {
            return failures.isEmpty ? "unknown" : "failed"
        }
        return "current"
    }
}
