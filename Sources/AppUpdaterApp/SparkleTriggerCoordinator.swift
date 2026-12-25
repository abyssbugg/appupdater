import Foundation
import Sparkle

/// Triggers another app's own Sparkle updater on explicit user action
/// (Updatest parity). The target app's bundle is passed as Sparkle's host and
/// application bundle, so Sparkle reads that app's SUFeedURL / SUPublicEDKey
/// and presents its own update UI. Nothing runs automatically.
@MainActor
final class SparkleTriggerCoordinator: NSObject, SPUUpdaterDelegate {
    enum TriggerError: LocalizedError {
        case invalidBundle
        case frameworkMissing
        case startFailed(String)

        var errorDescription: String? {
            switch self {
            case .invalidBundle:
                return "Failed to load application bundle"
            case .frameworkMissing:
                return "Sparkle framework not found in application bundle"
            case .startFailed(let reason):
                return "Failed to trigger Sparkle update: " + reason
            }
        }
    }

    private var updater: SPUUpdater?
    private var driver: SPUStandardUserDriver?
    private var hostBundle: Bundle?
    private var timeoutTask: Task<Void, Never>?
    private(set) var lastMessage: String?

    var isRunning: Bool { updater != nil }

    func trigger(appURL: URL) throws {
        guard let host = Bundle(url: appURL) else { throw TriggerError.invalidBundle }
        let framework = appURL.appendingPathComponent("Contents/Frameworks/Sparkle.framework")
        guard FileManager.default.fileExists(atPath: framework.path) else {
            throw TriggerError.frameworkMissing
        }
        let driver = SPUStandardUserDriver(hostBundle: host, delegate: nil)
        let updater = SPUUpdater(
            hostBundle: host,
            applicationBundle: host,
            userDriver: driver,
            delegate: self)
        do {
            try updater.start()
        } catch {
            throw TriggerError.startFailed(error.localizedDescription)
        }
        self.driver = driver
        self.updater = updater
        self.hostBundle = host
        self.lastMessage = nil
        updater.checkForUpdates()
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 120_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.updater != nil else { return }
                self.lastMessage = "Sparkle update timed out for " + (host.bundleURL.lastPathComponent)
                self.finish()
            }
        }
    }

    private func finish() {
        timeoutTask?.cancel()
        timeoutTask = nil
        updater = nil
        driver = nil
        hostBundle = nil
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        lastMessage = "Starting Sparkle update for " + (hostBundle?.bundleURL.lastPathComponent ?? "app")
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        lastMessage = "Sparkle found no update: " + error.localizedDescription
        finish()
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        lastMessage = "Failed to trigger Sparkle update: " + error.localizedDescription
        finish()
    }

    func updater(
        _ updater: SPUUpdater,
        didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
        error: Error?
    ) {
        if let error {
            lastMessage = "Failed to trigger Sparkle update: " + error.localizedDescription
        } else if lastMessage == nil {
            lastMessage = "Sparkle update check finished."
        }
        finish()
    }
}
