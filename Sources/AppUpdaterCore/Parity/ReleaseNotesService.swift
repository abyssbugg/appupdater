import Foundation

/// Resolved release-notes content for the detail pane.
public enum ReleaseNotesContent: Hashable, Sendable {
    case html(String)
    case text(String)
    case none(reason: String?)
}

/// Resolves release notes that may be inline HTML, plain text, or an HTTPS
/// link (Sparkle releaseNotesLink, GitHub release page, etc.).
public struct ReleaseNotesResolver: Sendable {
    public let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func resolve(notes: String?, releaseNotesURL: URL? = nil) async -> ReleaseNotesContent {
        if let releaseNotesURL {
            return await fetch(releaseNotesURL)
        }
        guard let raw = notes?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return .none(reason: nil)
        }
        if let url = URL(string: raw), let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return await fetch(url)
        }
        if raw.contains("<") {
            return .html(raw)
        }
        return .text(raw)
    }

    private func fetch(_ url: URL) async -> ReleaseNotesContent {
        guard url.scheme?.lowercased() == "https" else {
            return .none(reason: "release notes link is not HTTPS: " + url.absoluteString)
        }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("AppUpdater/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .none(reason: "release notes response was not HTTP")
            }
            guard http.url?.scheme?.lowercased() == "https" else {
                return .none(reason: "release notes redirect left HTTPS")
            }
            guard (200..<300).contains(http.statusCode) else {
                return .none(reason: "release notes returned HTTP " + String(http.statusCode))
            }
            let body = String(decoding: data, as: UTF8.self)
            if body.contains("<") { return .html(body) }
            return .text(body)
        } catch {
            return .none(reason: "release notes could not be loaded: " + String(describing: error))
        }
    }
}
