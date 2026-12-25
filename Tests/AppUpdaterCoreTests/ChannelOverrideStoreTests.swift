import Foundation
import Testing
@testable import AppUpdaterCore

@Suite struct ChannelOverrideStoreTests {
    private func makeStore() -> ChannelOverrideStore {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-channelstore-\(UUID().uuidString)", isDirectory: true)
        return ChannelOverrideStore(directory: dir)
    }

    @Test func setDictionaryAndClearRoundTrip() async throws {
        let store = makeStore()
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try await store.setOverride("com.example.a", channel: "  beta ", at: date)
        _ = try await store.setOverride("com.example.b", channel: "nightly", at: date)
        #expect(try await store.dictionary() == ["com.example.a": "beta", "com.example.b": "nightly"])

        _ = try await store.setOverride("com.example.a", channel: "   ", at: date)
        #expect(try await store.dictionary() == ["com.example.b": "nightly"])

        _ = try await store.removeOverride("com.example.b")
        #expect(try await store.dictionary().isEmpty)
    }

    @Test func corruptFileLoadsAsEmptyAndNextSaveReplaces() async throws {
        let store = makeStore()
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: store.fileURL)
        #expect(try await store.load().isEmpty)
        _ = try await store.setOverride("com.example.a", channel: "alpha")
        #expect(try await store.dictionary() == ["com.example.a": "alpha"])
    }

    @Test func overlongChannelIsTruncated() async throws {
        let store = makeStore()
        _ = try await store.setOverride("com.example.a", channel: String(repeating: "z", count: 100))
        let channel = try await store.dictionary()["com.example.a"]
        #expect(channel?.count == 64)
    }
}
