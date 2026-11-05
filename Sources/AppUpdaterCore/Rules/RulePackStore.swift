// RulePackStore.swift — persistence for VERIFIED rule packs (GAP #24 wiring,
// glue-wiring completion 2026-11-04). The verification engine lives in
// SignedRulePack.swift (EdDSA over canonical payload bytes; a refused pack
// contributes ZERO rules); THIS store is what a coordinator persists a
// VERIFIED pack into and what the cask-alias / cask-pin consumers read.
//
// Store conventions mirror ManualSourceStore verbatim (the sibling rules
// store): directory init that touches NOTHING on disk (reads create
// nothing; directory + file appear lazily on first mutation), a serial lock
// around every read/write, save-through mutations (persist on success, a
// refused mutation leaves disk untouched), and honest failures — an
// unparseable store file THROWS clean text (never fake-empty, never
// auto-deleted), so corruption surfaces where an error channel exists
// instead of silently dropping every pack rule.
//
// MERGE SEMANTICS (deterministic, test-pinned):
//   • Packs are ordered by import time (importedAt), ties by sourceFile —
//     the same pack re-imported REPLACES its earlier entry in place.
//   • `mergedAliases` merges packs in that order: on a key conflict the
//     LATER-imported pack wins (the newest attestation).
//   • `packPins`/`packPin(for:)` walk packs in that order; the FIRST pack
//     carrying a pin for a bundle id wins. Consumers layer these UNDER the
//     owner's manual pins (ManualSourceResolver) and UNDER the built-in
//     alias table (CaskAliases) — a pack is publisher-attested, never
//     owner-authored, so it never outranks either.

import Foundation
import os

// MARK: - Stored pack

/// One VERIFIED pack as persisted. The signature itself is not retained —
/// verification happened at load time and the store only ever holds packs a
/// loader returned as `.success` (the coordinator's contract; nothing here
/// re-verifies, and nothing here can mint rules).
public struct StoredRulePack: Codable, Hashable, Sendable, Identifiable {
    /// The pack file's path verbatim (the loader's receipt field) — also the
    /// identity a re-import replaces by.
    public let sourceFile: String
    /// When the coordinator imported it (caller-supplied clock — the store
    /// owns no clock, mirroring the engine's pure discipline).
    public let importedAt: Date
    /// The verified alias map (derived token → target token).
    public let caskAliases: [String: String]
    /// The verified per-app cask-token pins.
    public let caskTokenPins: [RulePackCaskPin]
    /// Payload keys the pack carried but schema v1 does not act on. They were
    /// signature-covered; the store keeps them so receipts can say honestly
    /// what was verified but not consumed.
    public let unconsumedPayloadKeys: [String]

    public var id: String { sourceFile }

    public init(sourceFile: String, importedAt: Date, caskAliases: [String: String], caskTokenPins: [RulePackCaskPin], unconsumedPayloadKeys: [String] = []) {
        self.sourceFile = sourceFile
        self.importedAt = importedAt
        self.caskAliases = caskAliases
        self.caskTokenPins = caskTokenPins
        self.unconsumedPayloadKeys = unconsumedPayloadKeys
    }

    /// The canonical order: importedAt ascending, ties by sourceFile.
    static func sorted(_ packs: [StoredRulePack]) -> [StoredRulePack] {
        packs.sorted { left, right in
            if left.importedAt != right.importedAt { return left.importedAt < right.importedAt }
            return left.sourceFile < right.sourceFile
        }
    }
}

// MARK: - Store

public struct RulePackStore: Sendable {

    static let log = Logger(subsystem: "io.appupdater.AppUpdater", category: "rule-pack-store")

    private static let fileName = "rule_packs.json"
    private static let schemaVersion = 1

    /// Honest persistence failure (mirrors ManualSourceError's clean-text
    /// contract: what failed, never a stack trace).
    public struct RulePackStoreError: LocalizedError, Sendable {
        public let reason: String
        public var errorDescription: String? { reason }
        public init(reason: String) { self.reason = reason }
    }

    private struct FileShape: Codable {
        var schemaVersion: Int
        var packs: [StoredRulePack]
    }

    private let lock = NSLock()
    private let directory: URL

    private var fileURL: URL { directory.appendingPathComponent(Self.fileName) }

    /// Builds a store rooted at `directory`, touching NOTHING on disk.
    public init(directory: URL) {
        self.directory = directory
    }

    // MARK: Reading

    /// The persisted packs, oldest import first. Missing file → `[]` (honest
    /// absence; reads create nothing). Unparseable bytes / unsupported
    /// schemaVersion → THROW clean text — never fake-empty, never auto-delete.
    public func packs() throws -> [StoredRulePack] {
        lock.lock(); defer { lock.unlock() }
        return try loadPacksLocked()
    }

    /// The merged alias layer across all packs (import order; later wins on
    /// a key conflict). See the merge semantics in the file header.
    public func mergedAliases() throws -> [String: String] {
        lock.lock(); defer { lock.unlock() }
        var merged: [String: String] = [:]
        for pack in try loadPacksLocked() {
            merged.merge(pack.caskAliases) { _, later in later }
        }
        return merged
    }

    /// Every pack pin across all packs, in import order (first pack wins at
    /// the consumer).
    public func packPins() throws -> [RulePackCaskPin] {
        lock.lock(); defer { lock.unlock() }
        return try loadPacksLocked().flatMap { $0.caskTokenPins }
    }

    /// The FIRST pin for `bundleID` across the packs, in import order — the
    /// single lookup consumers use (ManualSourceResolver's pack layer).
    public func packPin(for bundleID: String) throws -> RulePackCaskPin? {
        lock.lock(); defer { lock.unlock() }
        for pack in try loadPacksLocked() {
            if let pin = pack.caskTokenPins.first(where: { $0.bundleID == bundleID }) {
                return pin
            }
        }
        return nil
    }

    // MARK: Mutations (save-through: persist on success, refuse = untouched disk)

    /// Persists a VERIFIED pack. CONTRACT (enforced by the caller, documented
    /// here because the store cannot re-verify): `pack` came from
    /// ``SignedRulePackLoader`` as a `.success` — this store never mints or
    /// amends rules. A re-import of the SAME sourceFile replaces the earlier
    /// entry (an updated pack file supersedes itself); anything else appends.
    public func apply(_ pack: SignedRulePack, importedAt: Date) throws {
        lock.lock(); defer { lock.unlock() }
        var packs = try loadPacksLocked()
        if let index = packs.firstIndex(where: { $0.sourceFile == pack.sourceFile }) {
            packs[index] = StoredRulePack(
                sourceFile: pack.sourceFile, importedAt: importedAt,
                caskAliases: pack.caskAliases, caskTokenPins: pack.caskTokenPins,
                unconsumedPayloadKeys: pack.unconsumedPayloadKeys)
        } else {
            packs.append(StoredRulePack(
                sourceFile: pack.sourceFile, importedAt: importedAt,
                caskAliases: pack.caskAliases, caskTokenPins: pack.caskTokenPins,
                unconsumedPayloadKeys: pack.unconsumedPayloadKeys))
        }
        try savePacksLocked(packs)
    }

    /// Removes the pack imported from `sourceFile`. Removing an absent pack
    /// is an honest no-op success (idempotent removal; the caller's receipt
    /// already says what it asked for).
    public func remove(sourceFile: String) throws {
        lock.lock(); defer { lock.unlock() }
        var packs = try loadPacksLocked()
        packs.removeAll { $0.sourceFile == sourceFile }
        try savePacksLocked(packs)
    }

    // MARK: File I/O (locked callers only)

    private func loadPacksLocked() throws -> [StoredRulePack] {
        guard let data = try? Data(contentsOf: fileURL) else {
            return [] // missing/unreadable-before-first-write → honest absence
        }
        let shape: FileShape
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601 // matches savePacksLocked's encoder
            shape = try decoder.decode(FileShape.self, from: data)
        } catch {
            throw RulePackStoreError(
                reason: "rule_packs.json is unparseable (\(error)) — refusing to fake-empty it; "
                    + "remove or repair the file, then re-import packs")
        }
        guard shape.schemaVersion == Self.schemaVersion else {
            throw RulePackStoreError(
                reason: "rule_packs.json schemaVersion \(shape.schemaVersion) unsupported "
                    + "(this build reads version \(Self.schemaVersion)) — refusing to guess")
        }
        return StoredRulePack.sorted(shape.packs)
    }

    private func savePacksLocked(_ packs: [StoredRulePack]) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data: Data
        do {
            data = try encoder.encode(FileShape(schemaVersion: Self.schemaVersion, packs: packs))
        } catch {
            throw RulePackStoreError(reason: "rule_packs.json encode failed: \(error)")
        }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
        } catch {
            throw RulePackStoreError(
                reason: "could not create \(directory.path): \(error)")
        }
        let staging = directory.appendingPathComponent(
            ".\(Self.fileName)-\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: staging) }
        do {
            try data.write(to: staging, options: [.atomic])
        } catch {
            throw RulePackStoreError(reason: "staging rule_packs.json write failed: \(error)")
        }
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: staging)
            } else {
                try FileManager.default.moveItem(at: staging, to: fileURL)
            }
        } catch {
            throw RulePackStoreError(reason: "rule_packs.json swap failed: \(error)")
        }
    }
}
