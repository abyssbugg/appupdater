// swift-tools-version: 6.3
// Appver — macOS app updater (verified install engine + serverless source strategy)
import PackageDescription

let package = Package(
    name: "Appver",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "AppverCore", targets: ["AppverCore"]),
        .executable(name: "AppverApp", targets: ["AppverApp"]),
        .executable(name: "appver-cli", targets: ["appver-cli"]),
        .executable(name: "AppverHelper", targets: ["AppverHelper"]),
    ],
    dependencies: [
        // Self-update ONLY (LOCKED decision 8). Pinned exactly for reproducible
        // release builds; AppverCore stays dependency-free by design.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        // Engine: scanner, sources (cask/sparkle/MAS), version oracle, installer (later phases)
        .target(name: "AppverCore"),
        // Front shell: menu-bar item + normal window (both, per owner requirement)
        .executableTarget(
            name: "AppverApp",
            dependencies: [
                "AppverCore",
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            resources: [.process("Resources")]
        ),
        // Scriptable surface: scan + live-check with honest JSON reports (Phase 2 gate instrument).
        .executableTarget(
            name: "appver-cli",
            dependencies: ["AppverCore"]
        ),
        // Privileged helper executable — BUILT-DORMANT (T18): speaks the
        // HelperRequest/HelperResponse contract, never executes installer(8).
        .executableTarget(
            name: "AppverHelper",
            dependencies: ["AppverCore"]
        ),
        .testTarget(name: "AppverCoreTests", dependencies: ["AppverCore"]),
    ]
)
