// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ProviderPlayback",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ProviderPlayback", targets: ["ProviderPlayback"])
    ],
    dependencies: [
        .package(path: "../KitPluginRuntime"),
        .package(path: "../ProviderLibrary"),
    ],
    targets: [
        .target(
            name: "ProviderPlayback",
            dependencies: [
                .product(name: "KitPluginRuntime", package: "KitPluginRuntime"),
                .product(name: "ProviderLibrary", package: "ProviderLibrary"),
            ]
        ),
        .testTarget(name: "ProviderPlaybackTests", dependencies: ["ProviderPlayback"]),
    ]
)
