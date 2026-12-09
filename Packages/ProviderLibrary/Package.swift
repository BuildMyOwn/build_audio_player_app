// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ProviderLibrary",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "ProviderLibrary", targets: ["ProviderLibrary"])
    ],
    dependencies: [
        .package(path: "../KitPluginRuntime"),
    ],
    targets: [
        .target(
            name: "ProviderLibrary",
            dependencies: [.product(name: "KitPluginRuntime", package: "KitPluginRuntime")]
        ),
        .testTarget(name: "ProviderLibraryTests", dependencies: ["ProviderLibrary"]),
    ]
)
