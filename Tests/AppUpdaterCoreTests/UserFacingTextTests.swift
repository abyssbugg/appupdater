import Testing
import Foundation
@testable import AppUpdaterCore

@Suite(.serialized)
struct UserFacingTextTests {
    @Test func stripsInternalTeardownCitationsFromNotes() {
        let raw = "documented InstallBuilder marker check (path presence only; the teardown documents no byte/offset/string markers) — docs/reverse/MACUPDATER-FINDINGS.md §5 step 8 (candidate selection)"
        let clean = UserFacingText.sanitized(raw)
        #expect(clean == "documented InstallBuilder marker check")
        #expect(!UserFacingText.containsInternalReference(clean ?? ""))
    }

    @Test func stripsInternalParentheticalsButKeepsProbeOutput() {
        let raw = "marker present: 'Contents/InstallBuilder' (UPDATEST-FINDINGS §3.1)"
        let clean = UserFacingText.sanitized(raw)
        #expect(clean == "marker present: 'Contents/InstallBuilder'")
    }

    @Test func entirelyInternalNoteFallsBackToPlainCopy() {
        let raw = "docs/reverse/GAP-ANALYSIS.md #19 — teardown evidence"
        #expect(UserFacingText.sanitized(raw) == nil)
        let display = UserFacingText.display(raw)
        #expect(display == "Probe details are available in the CLI report.")
        #expect(!UserFacingText.containsInternalReference(display))
    }

    @Test func sanitizedNotesDropsInternalOnlyEntries() {
        let notes = [
            "codesign exit 0",
            "docs/reverse/MACUPDATER-FINDINGS.md §5",
            "spctl accepted (source: Notarized Developer ID)",
        ]
        let clean = UserFacingText.sanitizedNotes(notes)
        #expect(clean == ["codesign exit 0", "spctl accepted (source: Notarized Developer ID)"])
    }

    @Test func ordinaryUserCopyIsPreserved() {
        let text = "The newest version was found in the app's own Sparkle update feed."
        #expect(UserFacingText.sanitized(text) == text)
        #expect(!UserFacingText.containsInternalReference(text))
    }
}
