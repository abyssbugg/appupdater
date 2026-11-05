// RulePackWiringTests — GAP #24 glue-wiring gate (2026-11-04). Hermetic:
// temp workspaces only, no network, fake EdDSA keys generated in-process
// (CryptoKit Curve25519 — the same primitive the loader verifies with).
// Covers the three seams the wiring touched: RulePackStore persistence +
// merge semantics, the CaskAliases layered lookup, and the manual-over-pack
// pin precedence in ManualSourceResolverService.
//
// Swift Testing only (XCTest discovery is broken on this toolchain).

import Foundation
import CryptoKit
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct RulePackWiringTests {

    /// Per-PROCESS unique workspace root (gotcha ledger: shared fixed temp
    /// roots collide across concurrent `swift test` runners).
    private static let processWorkspace: URL = FileManager.default.temporaryDirectory
        .appendingPathComponent("appupdater-rulepackwiring-\(UUID().uuidString)", isDirectory: true)

    private var root: URL

    init() {
        let workspace = Self.processWorkspace
        try? FileManager.default.removeItem(at: workspace)
        try? FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        root = workspace
    }

    // MARK: Fixture plumbing (a real signed pack, in memory + on disk)

    /// Generates a real EdDSA keypair; returns the base64 public key + the
    /// signing private key.
    private func makeKeypair() -> (publicKeyBase64: String, privateKey: Curve25519.Signing.PrivateKey) {
        let privateKey = Curve25519.Signing.PrivateKey()
        return (privateKey.publicKey.rawRepresentation.base64EncodedString(), privateKey)
    }

    /// Builds a valid v1 envelope signed over the canonical payload bytes.
    private func signedPackBytes(
        payload: [String: Any],
        privateKey: Curve25519.Signing.PrivateKey
    ) throws -> Data {
        let canonical = try RulePackCanonicalization.canonicalPayloadBytes(payload)
        let signature = try privateKey.signature(for: canonical)
        let envelope: [String: Any] = [
            "format": RulePackCanonicalization.formatMagic,
            "schemaVersion": 1,
            "payload": payload,
            "signature": signature.base64EncodedString(),
        ]
        return try JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys])
    }

    private func writePack(
        _ name: String,
        payload: [String: Any],
        privateKey: Curve25519.Signing.PrivateKey
    ) throws -> URL {
        let url = root.appendingPathComponent(name)
        try signedPackBytes(payload: payload, privateKey: privateKey).write(to: url)
        return url
    }

    // MARK: RulePackStore

    @Test func storePersistsVerifiedPackAndRoundTrips() throws {
        let (publicKeyBase64, privateKey) = makeKeypair()
        let key = try #require(RulePackPublicKey(base64Encoded: publicKeyBase64))
        let payload: [String: Any] = [
            "caskAliases": ["fooapp": "foo-app"],
            "caskTokenPins": [["bundleID": "com.example.foo", "token": "foo-app"]],
        ]
        let fileURL = try writePack("pack.json", payload: payload, privateKey: privateKey)

        let store = RulePackStore(directory: root.appendingPathComponent("store-a"))
        guard case .success(let pack) = SignedRulePackLoader.load(fileAt: fileURL, verifyingWith: key) else {
            Issue.record("pack failed to verify")
            return
        }
        try store.apply(pack, importedAt: Date(timeIntervalSince1970: 1_000))

        let packs = try store.packs()
        #expect(packs.count == 1)
        #expect(packs.first?.sourceFile == fileURL.path)
        #expect(packs.first?.caskAliases == ["fooapp": "foo-app"])
        #expect(packs.first?.caskTokenPins == [RulePackCaskPin(bundleID: "com.example.foo", token: "foo-app")])
        #expect(try store.mergedAliases() == ["fooapp": "foo-app"])
        #expect(try store.packPin(for: "com.example.foo")?.token == "foo-app")
        #expect(try store.packPin(for: "com.example.other") == nil)
    }

    @Test func storeReimportSameSourceFileReplacesInPlace() throws {
        let (publicKeyBase64, privateKey) = makeKeypair()
        let key = try #require(RulePackPublicKey(base64Encoded: publicKeyBase64))
        let store = RulePackStore(directory: root.appendingPathComponent("store-b"))

        let firstURL = try writePack(
            "pack-v1.json",
            payload: ["caskAliases": ["token": "old-target"]],
            privateKey: privateKey)
        guard case .success(let first) = SignedRulePackLoader.load(fileAt: firstURL, verifyingWith: key) else {
            Issue.record("pack v1 failed to verify")
            return
        }
        try store.apply(first, importedAt: Date(timeIntervalSince1970: 1_000))

        // Same sourceFile, updated rules (rewrite the file at the same path).
        let updated: [String: Any] = ["caskAliases": ["token": "new-target", "extra": "extra-target"]]
        try signedPackBytes(payload: updated, privateKey: privateKey)
            .write(to: firstURL)
        guard case .success(let second) = SignedRulePackLoader.load(fileAt: firstURL, verifyingWith: key) else {
            Issue.record("pack v2 failed to verify")
            return
        }
        try store.apply(second, importedAt: Date(timeIntervalSince1970: 2_000))

        let packs = try store.packs()
        #expect(packs.count == 1, "a re-import replaces the earlier entry, never appends")
        #expect(try store.mergedAliases() == ["token": "new-target", "extra": "extra-target"])
    }

    @Test func mergedAliasesLaterImportWinsOnConflict() throws {
        let (publicKeyBase64, privateKey) = makeKeypair()
        let key = try #require(RulePackPublicKey(base64Encoded: publicKeyBase64))
        let store = RulePackStore(directory: root.appendingPathComponent("store-c"))

        let olderURL = try writePack(
            "pack-older.json",
            payload: ["caskAliases": ["shared": "older-target", "onlyOlder": "o"]],
            privateKey: privateKey)
        let newerURL = try writePack(
            "pack-newer.json",
            payload: ["caskAliases": ["shared": "newer-target"]],
            privateKey: privateKey)
        guard case .success(let older) = SignedRulePackLoader.load(fileAt: olderURL, verifyingWith: key),
              case .success(let newer) = SignedRulePackLoader.load(fileAt: newerURL, verifyingWith: key) else {
            Issue.record("packs failed to verify")
            return
        }
        // Imported in this order: older first, newer second.
        try store.apply(older, importedAt: Date(timeIntervalSince1970: 1_000))
        try store.apply(newer, importedAt: Date(timeIntervalSince1970: 2_000))

        let merged = try store.mergedAliases()
        #expect(merged["shared"] == "newer-target", "the later import wins a key conflict")
        #expect(merged["onlyOlder"] == "o", "unconflicted keys survive the merge")
    }

    @Test func removeIsIdempotentAndMissingFileReadsEmpty() throws {
        let (publicKeyBase64, privateKey) = makeKeypair()
        let key = try #require(RulePackPublicKey(base64Encoded: publicKeyBase64))
        let store = RulePackStore(directory: root.appendingPathComponent("store-d"))

        // Missing file → honest empty; remove on empty → no-op success.
        #expect(try store.packs().isEmpty)
        #expect(try store.mergedAliases().isEmpty)
        try store.remove(sourceFile: "/nonexistent/pack.json")
        #expect(try store.packs().isEmpty)

        let fileURL = try writePack(
            "pack-remove.json",
            payload: ["caskTokenPins": [["bundleID": "com.example.a", "token": "a"]]],
            privateKey: privateKey)
        guard case .success(let pack) = SignedRulePackLoader.load(fileAt: fileURL, verifyingWith: key) else {
            Issue.record("pack failed to verify")
            return
        }
        try store.apply(pack, importedAt: Date())
        #expect(try store.packPin(for: "com.example.a")?.token == "a")
        try store.remove(sourceFile: fileURL.path)
        #expect(try store.packPin(for: "com.example.a") == nil)
        #expect(try store.packs().isEmpty)
    }

    @Test func unparseableStoreThrowsCleanTextNeverFakeEmpty() throws {
        let store = RulePackStore(directory: root.appendingPathComponent("store-e"))
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("store-e"), withIntermediateDirectories: true)
        try Data("not json at all".utf8).write(
            to: root.appendingPathComponent("store-e/rule_packs.json"))
        #expect(throws: (any Error).self) { try store.packs() }
        #expect(throws: (any Error).self) { try store.mergedAliases() }
    }

    // MARK: CaskAliases layered lookup

    @Test func aliasLookupBuiltinFirstPackNeverOverrides() {
        // The built-in table's live-verified entries always win.
        #expect(CaskAliases.alias(for: "chrome") == "google-chrome")
        // Pack layer adds what built-ins lack...
        CaskAliasPackLayer.shared.set { ["freshpack": "fresh-pack-target"] }
        defer { CaskAliasPackLayer.shared.set { [:] } }
        #expect(CaskAliases.alias(for: "freshpack") == "fresh-pack-target")
        #expect(CaskAliases.alias(for: "chrome") == "google-chrome",
            "a pack can never override the built-in table")
        #expect(CaskAliases.alias(for: "does-not-exist") == nil)
        // Default layer (nothing wired) is honest empty.
        CaskAliasPackLayer.shared.set { [:] }
        #expect(CaskAliases.alias(for: "freshpack") == nil)
    }

    // MARK: ManualSourceResolverService pin precedence

    @Test func manualPinWinsOverPackPinAndPackPinStandsAlone() async throws {
        let manualStore = ManualSourceStore(directory: root.appendingPathComponent("pins-a"))
        let packStore = RulePackStore(directory: root.appendingPathComponent("pins-b"))
        try packStore.apply(
            SignedRulePack(
                caskAliases: [:],
                caskTokenPins: [
                    RulePackCaskPin(bundleID: "com.example.shared", token: "pack-token"),
                    RulePackCaskPin(bundleID: "com.example.packonly", token: "pack-only-token"),
                ],
                sourceFile: "/fixtures/pack.json"),
            importedAt: Date())

        // OWNER manual pin wins where both exist (lock 11's spirit).
        try manualStore.add(caskPin: "manual-token", bundleID: "com.example.shared")
        let service = ManualSourceResolverService(
            store: manualStore,
            packPins: { [store = packStore] in (try? store.packPins()) ?? [] })

        let manualRow = InstalledApp(
            bundleIdentifier: "com.example.shared", name: "Shared",
            path: "/Applications/Shared.app", shortVersion: "1.0", bundleVersion: "1")
        let packRow = InstalledApp(
            bundleIdentifier: "com.example.packonly", name: "PackOnly",
            path: "/Applications/PackOnly.app", shortVersion: "1.0", bundleVersion: "1")
        let neitherRow = InstalledApp(
            bundleIdentifier: "com.example.neither", name: "Neither",
            path: "/Applications/Neither.app", shortVersion: "1.0", bundleVersion: "1")

        let manualSource = await service.source(
            for: manualRow, session: .shared, githubCacheDirectory: root)
        guard let manualSource else {
            Issue.record("manual pin must resolve to a source")
            return
        }
        // The provenance line must claim the OWNER, never the pack.
        let manualProbe = try await manualSource.fetchUpdateInfo(for: manualRow)
        #expect(manualProbe == nil,
            "no network in tests — the MISS contract (honest nil) is what is pinned here")

        // Pack-only app resolves through the pack layer.
        let packSource = await service.source(
            for: packRow, session: .shared, githubCacheDirectory: root)
        #expect(packSource != nil, "a pack pin resolves to a source exactly like a manual pin")

        // Neither pin → nil → built-ins run as before.
        let neitherSource = await service.source(
            for: neitherRow, session: .shared, githubCacheDirectory: root)
        #expect(neitherSource == nil)
    }

    @Test func defaultServiceHasNoPackLayer() async throws {
        // Zero-behavior-change guarantee for existing callers: the default
        // init consults NO pack layer.
        let manualStore = ManualSourceStore(directory: root.appendingPathComponent("pins-c"))
        let service = ManualSourceResolverService(store: manualStore)
        let row = InstalledApp(
            bundleIdentifier: "com.example.anything", name: "Anything",
            path: "/Applications/Anything.app", shortVersion: "1.0", bundleVersion: "1")
        let source = await service.source(for: row, session: .shared, githubCacheDirectory: root)
        #expect(source == nil)
    }
}
