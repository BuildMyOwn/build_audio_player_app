// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PluginNowPlaying",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PluginNowPlaying", targets: ["PluginNowPlaying"])
    ],
    dependencies: [
        .package(path: "../KitPluginRuntime"),
        .package(path: "../ProviderPlayback"),
        .package(path: "../ProviderLibrary"),
    ],
    targets: [
        .target(
            name: "PluginNowPlaying",
            dependencies: [
                .product(name: "KitPluginRuntime", package: "KitPluginRuntime"),
                .product(name: "ProviderPlayback", package: "ProviderPlayback"),
                .product(name: "ProviderLibrary", package: "ProviderLibrary"),
            ]
        ),
        .testTarget(name: "PluginNowPlayingTests", dependencies: ["PluginNowPlaying"]),
    ]
)
