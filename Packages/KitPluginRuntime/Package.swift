// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KitPluginRuntime",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KitPluginRuntime", targets: ["KitPluginRuntime"])
    ],
    targets: [
        .target(name: "KitPluginRuntime"),
        .testTarget(name: "KitPluginRuntimeTests", dependencies: ["KitPluginRuntime"]),
    ]
)
