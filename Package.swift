// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DualSenseMac",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "DualSenseMacCore", targets: ["DualSenseMacCore"]),
        .executable(name: "DualSenseMac", targets: ["DualSenseMac"])
    ],
    targets: [
        .target(
            name: "DualSenseMacCore",
            dependencies: []
        ),
        .executableTarget(
            name: "DualSenseMac",
            dependencies: ["DualSenseMacCore"],
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Network"),
                .linkedFramework("Accelerate")
            ]
        ),
        .testTarget(
            name: "DualSenseMacCoreTests",
            dependencies: ["DualSenseMacCore"]
        )
    ]
)
