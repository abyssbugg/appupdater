import Foundation

/// Validation result for a GitHub token.
public enum GitHubTokenValidation: Equatable, Sendable {
    case valid(login: String?)
    case invalid
    case unreachable(String)
}

/// Keychain-backed GitHub token store (Updatest Advanced setting). The token
/// is never written to preferences or logs.
public struct GitHubTokenStore: Sendable {
    public static let service = "io.appupdater.AppUpdater.github"
    public static let account = "github-token"

    private let store: KeychainStoring

    public init(store: KeychainStoring = SecurityKeychainStore()) {
        self.store = store
    }

    public func load() throws -> String? {
        try store.loadPassword(service: Self.service, account: Self.account)
    }

    public func save(_ token: String) throws {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            try store.deletePassword(service: Self.service, account: Self.account)
            return
        }
        try store.savePassword(service: Self.service, account: Self.account, password: trimmed)
    }

    public func delete() throws {
        try store.deletePassword(service: Self.service, account: Self.account)
    }

    public func validate(_ token: String, session: URLSession = .shared) async -> GitHubTokenValidation {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .invalid }
        guard let url = URL(string: "https://api.github.com/user") else { return .unreachable("invalid URL") }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer " + trimmed, forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("AppUpdater/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .unreachable("GitHub returned a non-HTTP response")
            }
            guard http.url?.scheme?.lowercased() == "https" else {
                return .unreachable("GitHub request left HTTPS")
            }
            switch http.statusCode {
            case 200:
                let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                return .valid(login: object?["login"] as? String)
            case 401, 403:
                return .invalid
            default:
                return .unreachable("GitHub returned HTTP " + String(http.statusCode))
            }
        } catch {
            return .unreachable(String(describing: error))
        }
    }
}
