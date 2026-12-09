// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PluginLibrary",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PluginLibrary", targets: ["PluginLibrary"])
    ],
    dependencies: [
        .package(path: "../KitPluginRuntime"),
        .package(path: "../ProviderLibrary"),
        .package(path: "../ProviderPlayback"),
        .package(path: "../KitPlayerUI"),
    ],
    targets: [
        .target(
            name: "PluginLibrary",
            dependencies: [
                .product(name: "KitPluginRuntime", package: "KitPluginRuntime"),
                .product(name: "ProviderLibrary", package: "ProviderLibrary"),
                .product(name: "ProviderPlayback", package: "ProviderPlayback"),
                .product(name: "KitPlayerUI", package: "KitPlayerUI"),
            ]
        ),
        .testTarget(
            name: "PluginLibraryTests",
            dependencies: [
                "PluginLibrary",
                .product(name: "KitPluginRuntime", package: "KitPluginRuntime"),
                .product(name: "ProviderLibrary", package: "ProviderLibrary"),
                .product(name: "ProviderPlayback", package: "ProviderPlayback"),
            ]
        ),
    ]
)
