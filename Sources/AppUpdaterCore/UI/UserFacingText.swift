import Foundation

/// Sanitizes engine notes before they reach user-facing UI. Internal audit
/// documents, teardown citations, and file paths are useful in CLI/JSON
/// reports but must never leak into the app's copy (T15 / IR-07).
public enum UserFacingText {
    private static let internalMarkers: [String] = [
        "docs/", "FINDINGS", "GAP-ANALYSIS", "teardown", "MACUPDATER",
        "UPDATEST", "§", "E-0", "audit", "IR-", "file-line", "file:line",
    ]

    public static func containsInternalReference(_ text: String) -> Bool {
        internalMarkers.contains { text.localizedCaseInsensitiveContains($0) }
    }

    /// Returns a user-facing version of `text`, or nil when nothing safe
    /// remains. Parentheticals and trailing clauses that cite internal
    /// documents are removed; ordinary probe output is preserved verbatim.
    public static func sanitized(_ text: String) -> String? {
        var result = text
        let parenthetical = #"\s*\([^)]*(?:docs/|FINDINGS|GAP-ANALYSIS|teardown|MACUPDATER|UPDATEST|§|E-0|audit|IR-)[^)]*\)"#
        result = result.replacingOccurrences(
            of: parenthetical, with: "", options: .regularExpression)
        let clauses = result.components(separatedBy: " — ")
        result = clauses.filter { !containsInternalReference($0) }.joined(separator: " — ")
        let lines = result.components(separatedBy: .newlines)
            .filter { !containsInternalReference($0) }
        result = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    /// User-facing fallback when a note was entirely internal.
    public static func display(_ text: String) -> String {
        sanitized(text) ?? "Probe details are available in the CLI report."
    }

    public static func sanitizedNotes(_ notes: [String]) -> [String] {
        notes.compactMap(sanitized)
    }
}
