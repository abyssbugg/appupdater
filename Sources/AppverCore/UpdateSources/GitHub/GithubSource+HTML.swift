// GithubSource HTML parsing for the page-first fallback path.

import Foundation

extension GithubSource {
    static func tagFromReleasePage(finalURL: URL?, html: String) -> String? {
        if let finalURL {
            let components = finalURL.pathComponents
            if let index = components.firstIndex(of: "tag"), index + 1 < components.count {
                let raw = components[index + 1]
                if let decoded = raw.removingPercentEncoding, !decoded.isEmpty {
                    return decoded
                }
            }
        }
        guard let regex = try? NSRegularExpression(
            pattern: #"/releases/tag/([^"?#\s]+)"#,
            options: [.caseInsensitive]),
            let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
            match.numberOfRanges >= 2,
            let range = Range(match.range(at: 1), in: html) else { return nil }
        let raw = String(html[range])
        return raw.removingPercentEncoding ?? raw
    }

    static func assetsFromExpandedHTML(
        _ html: String, owner: String, repo: String, tag: String
    ) -> [GithubAssetRecord] {
        let blocks = html.components(separatedBy: "<li data-view-component=\"true\" class=\"Box-row")
        var assets: [GithubAssetRecord] = []
        let hrefRegex = try? NSRegularExpression(
            pattern: #"<a[^>]+href="([^"]+/releases/download/[^"]+)"[^>]*>"#,
            options: [.caseInsensitive])
        let digestRegex = try? NSRegularExpression(
            pattern: #"sha256:[a-fA-F0-9]{64}"#,
            options: [.caseInsensitive])
        for block in blocks.dropFirst() {
            guard let hrefRegex,
                  let match = hrefRegex.firstMatch(in: block, range: NSRange(block.startIndex..., in: block)),
                  match.numberOfRanges >= 2,
                  let range = Range(match.range(at: 1), in: block) else { continue }
            var href = String(block[range])
            href = href.replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: href.hasPrefix("http") ? href : "https://github.com" + href) else { continue }
            let name = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
            guard !name.isEmpty else { continue }
            var digest: String?
            if let digestRegex,
               let digestMatch = digestRegex.firstMatch(in: block, range: NSRange(block.startIndex..., in: block)),
               let digestRange = Range(digestMatch.range, in: block) {
                digest = String(block[digestRange])
            }
            assets.append(GithubAssetRecord(
                name: name,
                browserDownloadUrl: url.absoluteString,
                digest: digest))
        }
        return assets
    }

    static func releaseDateStringFromHTML(_ html: String) -> String? {
        guard let regex = try? NSRegularExpression(
            pattern: #"<relative-time[^>]*datetime="([^"]+)""#,
            options: [.caseInsensitive]),
            let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
            match.numberOfRanges >= 2,
            let range = Range(match.range(at: 1), in: html) else { return nil }
        return String(html[range])
    }

    static func isPrereleaseHTML(_ html: String) -> Bool {
        guard let regex = try? NSRegularExpression(
            pattern: #"<span[^>]*class="Label[^"]*"[^>]*>\s*Pre-release\s*</span>"#,
            options: [.caseInsensitive]) else { return false }
        return regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)) != nil
    }

    static func releaseNotesFromHTML(_ html: String) -> String? {
        guard let regex = try? NSRegularExpression(
            pattern: #"<div[^>]*data-test-selector="body-content"[^>]*>(.*?)</div>"#,
            options: [.caseInsensitive, .dotMatchesLineSeparators]),
            let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
            match.numberOfRanges >= 2,
            let range = Range(match.range(at: 1), in: html) else { return nil }
        var text = String(html[range])
        text = text.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "</(p|li|h[1-6]|div|tr)>", with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<li[^>]*>", with: "• ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: [.regularExpression])
        let entities: [(String, String)] = [
            ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
            ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&mdash;", "—"),
            ("&ndash;", "–"), ("&hellip;", "…"), ("&rsquo;", "’"), ("&lsquo;", "‘"),
            ("&ldquo;", "“"), ("&rdquo;", "”"),
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        text = text.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: [.regularExpression])
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
