// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RackPulseCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "RackPulseCore",
            targets: ["RackPulseCore"]
        )
    ],
    targets: [
        .target(
            name: "RackPulseCore",
            path: "Sources/RackPulseCore"
        ),
        .testTarget(
            name: "RackPulseCoreTests",
            dependencies: ["RackPulseCore"],
            path: "Tests/RackPulseCoreTests"
        )
    ]
)
