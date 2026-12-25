import Foundation

/// Status of Touch ID for sudo (reads /etc/pam.d/sudo_local only).
public enum SudoTouchIDStatus: Equatable, Sendable {
    case enabled
    case disabled
    case unavailable
    case unreadable(String)

    public var title: String {
        switch self {
        case .enabled: return "On"
        case .disabled: return "Off"
        case .unavailable: return "Unavailable"
        case .unreadable: return "Unreadable"
        }
    }
}

/// Read-only status + staged commands for Touch ID for sudo. AppUpdater never
/// modifies /etc/pam.d/sudo_local itself; the UI copies the exact command for
/// the owner to run in Terminal (threat model: docs/competitive-analysis/30).
public struct SudoTouchIDService: Sendable {
    public let path: String

    public init(path: String = "/etc/pam.d/sudo_local") {
        self.path = path
    }

    public func status() -> SudoTouchIDStatus {
        guard FileManager.default.fileExists(atPath: path) else { return .unavailable }
        do {
            let text = try String(contentsOfFile: path, encoding: .utf8)
            let active = text.split(separator: "\n").contains { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.hasPrefix("#") else { return false }
                return trimmed.contains("pam_tid.so")
            }
            return active ? .enabled : .disabled
        } catch {
            return .unreadable(String(describing: error))
        }
    }

    public func stagedCommand(enable: Bool) -> String {
        if enable {
            return "sudo sh -c 'grep -q \"pam_tid.so\" /etc/pam.d/sudo_local 2>/dev/null || printf \"auth       sufficient     pam_tid.so\\n\" >> /etc/pam.d/sudo_local'"
        }
        return "sudo sed -i '' 's/^auth[[:space:]]*sufficient[[:space:]]*pam_tid.so/#&/' /etc/pam.d/sudo_local"
    }
}
