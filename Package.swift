// swift-tools-version: 5.9
// Alleen voor de rekenkern: hiermee draaien de unit tests ook zonder Xcode (`swift test`),
// bijvoorbeeld op Linux of in CI. De app zelf bouw je met het Xcode-project (zie README).
import PackageDescription

let package = Package(
    name: "NuWegCore",
    targets: [
        .target(
            name: "NuWegCore",
            path: "NuWeg",
            sources: ["Calculator", "Models/TransportMode.swift"]
        ),
        .testTarget(
            name: "NuWegCoreTests",
            dependencies: ["NuWegCore"],
            path: "NuWegTests"
        ),
    ]
)
