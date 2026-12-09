// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PluginPlayer",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PluginPlayer", targets: ["PluginPlayer"])
    ],
    dependencies: [
        .package(path: "../KitPluginRuntime"),
        .package(path: "../ProviderPlayback"),
        .package(path: "../ProviderLibrary"),
        .package(path: "../KitPlayerUI"),
    ],
    targets: [
        .target(
            name: "PluginPlayer",
            dependencies: [
                .product(name: "KitPluginRuntime", package: "KitPluginRuntime"),
                .product(name: "ProviderPlayback", package: "ProviderPlayback"),
                .product(name: "ProviderLibrary", package: "ProviderLibrary"),
                .product(name: "KitPlayerUI", package: "KitPlayerUI"),
            ]
        ),
        .testTarget(
            name: "PluginPlayerTests",
            dependencies: [
                "PluginPlayer",
                .product(name: "KitPluginRuntime", package: "KitPluginRuntime"),
                .product(name: "ProviderPlayback", package: "ProviderPlayback"),
                .product(name: "ProviderLibrary", package: "ProviderLibrary"),
            ]
        ),
    ]
)
