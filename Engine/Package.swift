// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Engine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "Engine", targets: ["Engine"]),
        // Synthetic Health-like streams for demo mode and tests.
        .library(name: "SyntheticHealth", targets: ["SyntheticHealth"]),
    ],
    targets: [
        .target(name: "Engine"),
        .target(name: "SyntheticHealth", dependencies: ["Engine"]),
        .testTarget(name: "EngineTests", dependencies: ["Engine", "SyntheticHealth"], resources: [.copy("Fixtures")]),
    ]
)
