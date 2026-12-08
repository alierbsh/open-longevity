// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Engine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "Engine", targets: ["Engine"]),
        // Synthetic Health-like streams for demo mode and tests.
        .library(name: "SyntheticHealth", targets: ["SyntheticHealth"]),
        // What the screens, widgets and watch say, in Turkish and English (no UI framework).
        .library(name: "Presentation", targets: ["Presentation"]),
    ],
    targets: [
        .target(name: "Engine"),
        .target(name: "SyntheticHealth", dependencies: ["Engine"]),
        .target(name: "Presentation", dependencies: ["Engine"]),
        .testTarget(name: "EngineTests", dependencies: ["Engine", "SyntheticHealth"], resources: [.copy("Fixtures")]),
        .testTarget(name: "PresentationTests", dependencies: ["Presentation", "Engine", "SyntheticHealth"]),
    ]
)
