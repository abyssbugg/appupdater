// InstallFixtureSupport.swift — the real-disk fixture layer shared by the
// install-coordinator suites (extracted from InstallCoordinatorTests.swift
// for file-length lint, 2026-11-04; `private` dropped so both files can use
// them — internal to the test target only). Behavior moved VERBATIM:
// a binary-capable URLProtocol stub (String-based stubs corrupt dmg bytes —
// gotcha ledger) and real-process fixtures (ditto / hdiutil).

import Foundation
import Testing
@testable import AppUpdaterCore

// MARK: - Binary-capable download stub (LockedBox pattern; see gotcha ledger)

final class ApplyStubURLProtocol: URLProtocol {
    struct Stub: Sendable {
        let status: Int
        let body: Data
    }

    private static let routes = LockedBox<[String: Stub]>([:])

    static func reset() {
        routes.with { routes in routes = [:] }
    }

    static func stub(_ body: Data, status: Int = 200, for absoluteURL: String) {
        routes.with { routes in routes[absoluteURL] = Stub(status: status, body: body) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    // Gotcha ledger: CFNetwork teardown requires the no-op override.
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        let stub = Self.routes.with { routes in routes[url.absoluteString] }
        let response = HTTPURLResponse(
            url: url,
            statusCode: stub?.status ?? 404,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": "application/octet-stream",
                "Content-Length": String(stub?.body.count ?? 0),
            ]
        )
        guard let response, let client else { return }
        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client.urlProtocol(self, didLoad: stub?.body ?? Data())
        client.urlProtocolDidFinishLoading(self)
    }
}

func applyStubSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [ApplyStubURLProtocol.self]
    return URLSession(configuration: configuration)
}

// MARK: - Real-disk fixtures (real processes: ditto / hdiutil)

enum ApplyFixture {
    struct Outcome {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    /// Builds a physical .app fixture (Info.plist + executable stub) on disk.
    static func makeApp(
        in parent: URL,
        name: String,
        bundleID: String,
        shortVersion: String,
        bundleVersion: String
    ) throws -> URL {
        let appURL = parent.appendingPathComponent("\(name).app", isDirectory: true)
        try FileManager.default.createDirectory(
            at: appURL.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: appURL.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>CFBundleName</key><string>\(name)</string>
            <key>CFBundleIdentifier</key><string>\(bundleID)</string>
            <key>CFBundleShortVersionString</key><string>\(shortVersion)</string>
            <key>CFBundleVersion</key><string>\(bundleVersion)</string>
        </dict>
        </plist>
        """
        try plist.write(
            to: appURL.appendingPathComponent("Contents/Info.plist"),
            atomically: true, encoding: .utf8)
        let binary = appURL.appendingPathComponent("Contents/MacOS/\(name)")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: binary)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: binary.path)
        return appURL
    }

    /// Zips `appURL` WITH its parent bundle (ditto -c -k --keepParent).
    static func makeZip(of appURL: URL, at zipURL: URL) throws -> Outcome {
        run("/usr/bin/ditto", ["-c", "-k", "--keepParent", appURL.path, zipURL.path])
    }

    /// Builds a dmg whose volume root contains `appURL` (wrapped in its own
    /// srcfolder — a volume root that IS the app is an honest deploy refusal).
    static func makeDmg(containing appURL: URL, srcFolder: URL, at dmgURL: URL) throws -> Outcome {
        try FileManager.default.createDirectory(at: srcFolder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: appURL, to: srcFolder.appendingPathComponent(
            appURL.lastPathComponent, isDirectory: true))
        return run("/usr/bin/hdiutil", [
            "create", "-srcfolder", srcFolder.path, "-ov", "-fs", "HFS+", dmgURL.path,
        ])
    }

    /// Extracts a ditto zip for integrity checks.
    static func unzip(_ zipURL: URL, into dir: URL) throws -> Outcome {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return run("/usr/bin/ditto", ["-x", "-k", zipURL.path, dir.path])
    }

    static func run(_ launchPath: String, _ arguments: [String]) -> Outcome {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        try? process.run()
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Outcome(
            status: process.terminationStatus,
            stdout: String(decoding: outData, as: UTF8.self),
            stderr: String(decoding: errData, as: UTF8.self))
    }

    /// Raw Info.plist bytes (for byte-equality backups / tamper checks).
    static func plistBytes(of appURL: URL) throws -> Data {
        try Data(contentsOf: appURL.appendingPathComponent("Contents/Info.plist"))
    }

    /// Short version read straight off disk (independent of the coordinator).
    static func shortVersion(of appURL: URL) throws -> String? {
        let plist = InfoProbe.infoDictionary(appBundleURL: appURL)
        return InfoProbe.string(for: ["CFBundleShortVersionString"], in: plist)
    }
}

