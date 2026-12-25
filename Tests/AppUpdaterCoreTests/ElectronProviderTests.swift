// Electron provider taxonomy tests: app-update.yml → ElectronInfo with
// provider-specific URL construction (generic/github/s3/spaces/keygen/custom/
// squirrelServer/snapStore).

import Foundation
import Testing
@testable import AppUpdaterCore

@Suite(.serialized)
struct ElectronProviderTests {
    private func info(_ yml: String) -> ElectronInfo? {
        ElectronYaml.electronInfo(from: ElectronYaml.parseAppUpdateYml(Data(yml.utf8)))
    }

    @Test func parsesAllProviderCases() {
        #expect(ElectronProvider.parse("generic") == .generic)
        #expect(ElectronProvider.parse("github") == .github)
        #expect(ElectronProvider.parse("s3") == .s3)
        #expect(ElectronProvider.parse("spaces") == .spaces)
        #expect(ElectronProvider.parse("keygen") == .keygen)
        #expect(ElectronProvider.parse("snapStore") == .snapStore)
        #expect(ElectronProvider.parse("custom") == .custom)
        #expect(ElectronProvider.parse("squirrelServer") == .squirrelServer)
        #expect(ElectronProvider.parse("unknown-provider") == nil)
    }

    @Test func genericProviderBuildsHTTPSBase() {
        let parsed = info("""
        provider: generic
        url: 'https://desktop-release.notion-static.com'
        channel: arm64
        updaterCacheDirName: notion-updater
        """)
        #expect(parsed?.provider == .generic)
        #expect(parsed?.updateURL?.absoluteString == "https://desktop-release.notion-static.com/")
        #expect(parsed?.channel == "arm64")
        #expect(parsed?.updaterCacheDirName == "notion-updater")
        #expect(parsed?.supportsAutoUpdate == true)
    }

    @Test func githubProviderCarriesOwnerAndRepo() {
        let parsed = info("""
        owner: granola-inc
        repo: granola-electron
        provider: github
        """)
        #expect(parsed?.provider == .github)
        #expect(parsed?.owner == "granola-inc")
        #expect(parsed?.repo == "granola-electron")
        #expect(parsed?.updateURL?.absoluteString == "https://github.com/granola-inc/granola-electron")
    }

    @Test func s3ProviderBuildsBucketAndEndpointURLs() {
        let bucket = info("""
        provider: s3
        bucket: bionic-updaters
        region: us-east-1
        path: releases/mac
        """)
        #expect(bucket?.provider == .s3)
        #expect(bucket?.updateURL?.absoluteString == "https://bionic-updaters.s3.us-east-1.amazonaws.com/releases/mac/")

        let endpoint = info("""
        provider: s3
        bucket: bionic-updaters
        endpoint: https://example.r2.cloudflarestorage.com
        path: mac
        """)
        #expect(endpoint?.updateURL?.absoluteString == "https://example.r2.cloudflarestorage.com/mac/")
    }

    @Test func spacesProviderBuildsDigitalOceanURL() {
        let parsed = info("""
        provider: spaces
        name: my-updates
        region: nyc3
        path: stable
        """)
        #expect(parsed?.provider == .spaces)
        #expect(parsed?.updateURL?.absoluteString == "https://my-updates.nyc3.digitaloceanspaces.com/stable/")
    }

    @Test func keygenCustomAndSquirrelUseHTTPSURL() {
        for provider in ["keygen", "custom", "squirrelServer"] {
            let parsed = info("""
            provider: \(provider)
            url: https://updates.example.com/feed
            channel: stable
            """)
            #expect(parsed?.provider == ElectronProvider.parse(provider))
            #expect(parsed?.updateURL?.absoluteString == "https://updates.example.com/feed/")
            #expect(parsed?.channel == "stable")
        }
    }

    @Test func snapStoreIsUnsupportedForMacAutoUpdate() {
        let parsed = info("""
        provider: snapStore
        """)
        #expect(parsed?.provider == .snapStore)
        #expect(parsed?.updateURL == nil)
        #expect(parsed?.supportsAutoUpdate == false)
    }

    @Test func httpURLsAreRefused() {
        let parsed = info("""
        provider: generic
        url: http://localhost:8081
        """)
        #expect(parsed == nil)
    }
}
