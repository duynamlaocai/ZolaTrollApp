// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ZolaKit",
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "ZolaKit",
            targets: ["ZolaKit"]
        ),
    ],
    targets: [
        .target(
            name: "ZolaKit",
            dependencies: []
        ),
    ]
)
