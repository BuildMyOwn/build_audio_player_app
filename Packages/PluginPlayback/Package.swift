// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PluginPlayback",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PluginPlayback", targets: ["PluginPlayback"])
    ],
    dependencies: [
        .package(path: "../KitPluginRuntime"),
        .package(path: "../ProviderPlayback"),
        .package(path: "../ProviderLibrary"),
        .package(path: "../KitAudioEngine"),
    ],
    targets: [
        .target(
            name: "PluginPlayback",
            dependencies: [
                .product(name: "KitPluginRuntime", package: "KitPluginRuntime"),
                .product(name: "ProviderPlayback", package: "ProviderPlayback"),
                .product(name: "ProviderLibrary", package: "ProviderLibrary"),
                .product(name: "KitAudioEngine", package: "KitAudioEngine"),
            ]
        ),
        .testTarget(
            name: "PluginPlaybackTests",
            dependencies: [
                "PluginPlayback",
                .product(name: "KitPluginRuntime", package: "KitPluginRuntime"),
                .product(name: "ProviderPlayback", package: "ProviderPlayback"),
                .product(name: "ProviderLibrary", package: "ProviderLibrary"),
                .product(name: "KitAudioEngine", package: "KitAudioEngine"),
            ]
        ),
    ]
)
