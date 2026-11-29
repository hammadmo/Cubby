// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Cubby",
    platforms: [.macOS(.v26)],
    dependencies: [
        // In-app updates. Pinned: bump on purpose, then check build.sh's signing still covers it.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        // Rules and data logic with no SwiftUI, so tests run without the app.
        .target(name: "CubbyKit"),
        // Objective-C bridge to macOS 27's private MenuBarClientCore (catches exceptions).
        .target(name: "MenuBarShim"),
        .executableTarget(
            name: "Cubby",
            dependencies: ["CubbyKit", "MenuBarShim", .product(name: "Sparkle", package: "Sparkle")],
            // App code runs on the main thread unless you say otherwise.
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "CubbyKitTests", dependencies: ["CubbyKit"]),
    ]
)
