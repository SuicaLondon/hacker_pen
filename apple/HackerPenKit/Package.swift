// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [
    // The package counterpart of the app's "Approachable Concurrency" build setting.
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "HackerPenKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "HackerPenKit", targets: ["HackerPenKit"]),
    ],
    targets: [
        .target(name: "HackerPenKit", swiftSettings: settings),
        .testTarget(name: "HackerPenKitTests", dependencies: ["HackerPenKit"], swiftSettings: settings),
    ],
    swiftLanguageModes: [.v6]
)
