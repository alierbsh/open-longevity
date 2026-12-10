// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Engine",
    platforms: [.iOS(.v17), .macOS(.v14), .watchOS(.v10)],
    products: [
        .library(name: "Engine", targets: ["Engine"]),
        // Synthetic Health-like streams for demo mode and tests.
        .library(name: "SyntheticHealth", targets: ["SyntheticHealth"]),
        // What the screens, widgets and watch say, in Turkish and English (no UI framework).
        .library(name: "Presentation", targets: ["Presentation"]),
        // The app's bridge between Health and the engine that needs no Apple framework: the clock, the
        // ledger kept up to date over an async reader, what the screens show, the widget's file.
        .library(name: "Sync", targets: ["Sync"]),
    ],
    targets: [
        .target(name: "Engine"),
        .target(name: "SyntheticHealth", dependencies: ["Engine"]),
        .target(name: "Presentation", dependencies: ["Engine"]),
        .target(name: "Sync", dependencies: ["Engine", "Presentation"]),
        .testTarget(name: "EngineTests", dependencies: ["Engine", "SyntheticHealth"], resources: [.copy("Fixtures")]),
        .testTarget(name: "PresentationTests", dependencies: ["Presentation", "Engine", "SyntheticHealth"]),
        .testTarget(name: "SyncTests", dependencies: ["Sync", "Presentation", "Engine", "SyntheticHealth"]),
    ]
)
