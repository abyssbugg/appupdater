import Foundation

/// Paid-upgrade policy (T17): an installed build whose version carries a
/// demo/trial qualifier is a trial SKU; a newer release is labeled an
/// "Upgrade available" rather than a routine free update. The comparator
/// already treats demo/trial as prerelease, so the strictly-newer gate still
/// owns whether the row is offered at all.
public enum UpgradePolicy {
    public static func isDemoOrTrial(_ version: String?) -> Bool {
        guard let version else { return false }
        let lowered = version.lowercased()
        return lowered.contains("demo") || lowered.contains("trial")
    }

    public static func isPaidUpgradeCandidate(installedVersion: String?) -> Bool {
        isDemoOrTrial(installedVersion)
    }

    public static func actionLabel(installedVersion: String?) -> String {
        isPaidUpgradeCandidate(installedVersion: installedVersion) ? "Upgrade…" : "Update…"
    }

    public static func badgeLabel(installedVersion: String?) -> String? {
        isPaidUpgradeCandidate(installedVersion: installedVersion) ? "Upgrade available" : nil
    }
}
