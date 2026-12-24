// swift-tools-version: 6.2
import PackageDescription

let settings: [SwiftSetting] = [
    // The same as the app's build settings "Approachable Concurrency" and "Member Import Visibility".
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
    // Without this, every import is public, and `public import` says nothing.
    .enableUpcomingFeature("InternalImportsByDefault"),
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
