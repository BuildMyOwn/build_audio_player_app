// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KitAudioEngine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KitAudioEngine", targets: ["KitAudioEngine"])
    ],
    targets: [
        .target(name: "KitAudioEngine"),
        .testTarget(name: "KitAudioEngineTests", dependencies: ["KitAudioEngine"]),
    ]
)
