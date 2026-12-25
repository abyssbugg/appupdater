// DMG trailing-magic tests: UDIF images end with a 512-byte `koly` trailer.

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct DMGMagicTests {
    private func tempFile(_ bytes: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-dmgmagic-\\(UUID().uuidString).dmg")
        try bytes.write(to: url)
        return url
    }

    @Test func acceptsUDIFKolyTrailer() throws {
        var bytes = Data(repeating: 0x41, count: 1024)
        bytes.append(Data("koly".utf8))
        bytes.append(Data(repeating: 0x00, count: 508))
        let url = try tempFile(bytes)
        defer { try? FileManager.default.removeItem(at: url) }
        try UpdateDownloader.verifyDMGMagic(at: url)
    }

    @Test func rejectsMissingKolyTrailer() throws {
        let url = try tempFile(Data(repeating: 0x41, count: 1024))
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try UpdateDownloader.verifyDMGMagic(at: url)
            Issue.record("expected magicMismatch")
        } catch {
            #expect(String(describing: error).contains("koly"))
        }
    }

    @Test func rejectsTooSmallFile() throws {
        let url = try tempFile(Data("koly".utf8))
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            try UpdateDownloader.verifyDMGMagic(at: url)
            Issue.record("expected magicMismatch")
        } catch {
            #expect(String(describing: error).contains("too small"))
        }
    }
}
