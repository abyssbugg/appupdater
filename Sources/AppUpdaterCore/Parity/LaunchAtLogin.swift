import Foundation
import ServiceManagement

/// Launch-at-login status (Updatest General setting).
public enum LaunchAtLoginStatus: String, Codable, Hashable, Sendable {
    case enabled
    case disabled
    case requiresApproval
    case notFound
    case unknown
}

/// Injectable launch-at-login service over SMAppService.mainApp.
public struct LaunchAtLoginService: Sendable {
    public typealias StatusProvider = @Sendable () -> LaunchAtLoginStatus
    public typealias Register = @Sendable () throws -> Void
    public typealias Unregister = @Sendable () throws -> Void

    public let status: StatusProvider
    public let register: Register
    public let unregister: Unregister

    public init(status: @escaping StatusProvider, register: @escaping Register, unregister: @escaping Unregister) {
        self.status = status
        self.register = register
        self.unregister = unregister
    }

    public static func live() -> LaunchAtLoginService {
        LaunchAtLoginService(
            status: {
                switch SMAppService.mainApp.status {
                case .enabled: return .enabled
                case .notRegistered: return .disabled
                case .requiresApproval: return .requiresApproval
                case .notFound: return .notFound
                @unknown default: return .unknown
                }
            },
            register: { try SMAppService.mainApp.register() },
            unregister: { try SMAppService.mainApp.unregister() })
    }

    public func enable() throws {
        try register()
    }

    public func disable() throws {
        try unregister()
    }
}
