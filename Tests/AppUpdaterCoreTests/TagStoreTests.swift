import Foundation
import Testing
@testable import AppUpdaterCore

@Suite struct TagStoreTests {
    private func makeStore() -> TagStore {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("appupdater-tagstore-\(UUID().uuidString)", isDirectory: true)
        return TagStore(directory: dir)
    }

    @Test func setLoadAndRemoveTagsRoundTrip() async throws {
        let store = makeStore()
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try await store.setTag("com.example.a", tag: "  Work  ", at: date)
        _ = try await store.setTag("com.example.a", tag: "work", at: date.addingTimeInterval(10))
        _ = try await store.setTag("com.example.b", tag: "Games", at: date)

        let loaded = try await store.load()
        #expect(loaded.count == 2)
        #expect(try await store.tags(for: "com.example.a") == ["Work"])
        #expect(try await store.allTagNames() == ["games", "work"])

        _ = try await store.removeTag("com.example.a", tag: "WORK")
        #expect(try await store.tags(for: "com.example.a").isEmpty)
        #expect(try await store.tags(for: "com.example.b") == ["Games"])

        _ = try await store.removeAllTags(for: "com.example.b")
        #expect(try await store.load().isEmpty)
    }

    @Test func emptyAndOverlongTagsAreNormalized() async throws {
        let store = makeStore()
        _ = try await store.setTag("com.example.a", tag: "   ")
        #expect(try await store.load().isEmpty)
        let long = String(repeating: "x", count: 80)
        _ = try await store.setTag("com.example.a", tag: long)
        let tags = try await store.tags(for: "com.example.a")
        #expect(tags.count == 1)
        #expect(tags[0].count == 32)
    }

    @Test func perBundleCapKeepsNewestTags() async throws {
        let store = makeStore()
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        for index in 0..<25 {
            _ = try await store.setTag(
                "com.example.cap", tag: "tag-\(index)", at: base.addingTimeInterval(Double(index)))
        }
        let tags = try await store.tags(for: "com.example.cap")
        #expect(tags.count == 20)
        #expect(tags.contains("tag-24"))
        #expect(!tags.contains("tag-0"))
    }

    @Test func corruptFileLoadsAsEmptyAndNextSaveReplaces() async throws {
        let store = makeStore()
        try FileManager.default.createDirectory(at: store.directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.fileURL)
        #expect(try await store.load().isEmpty)
        _ = try await store.setTag("com.example.a", tag: "Recovered")
        #expect(try await store.tags(for: "com.example.a") == ["Recovered"])
    }
}
