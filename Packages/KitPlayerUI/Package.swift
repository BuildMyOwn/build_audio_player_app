// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KitPlayerUI",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KitPlayerUI", targets: ["KitPlayerUI"])
    ],
    dependencies: [
        .package(path: "../KitPluginRuntime"),
    ],
    targets: [
        .target(
            name: "KitPlayerUI",
            dependencies: [.product(name: "KitPluginRuntime", package: "KitPluginRuntime")]
        ),
        .testTarget(name: "KitPlayerUITests", dependencies: ["KitPlayerUI"]),
    ]
)
