// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "notchTerm",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "NotchTermCore",
            targets: ["NotchTermCore"]
        ),
        .executable(
            name: "notchTerm",
            targets: ["NotchTermApp"]
        ),
        .executable(
            name: "notchTermCoreChecks",
            targets: ["NotchTermCoreChecks"]
        )
    ],
    targets: [
        .target(
            name: "NotchTermCore"
        ),
        .executableTarget(
            name: "NotchTermApp",
            dependencies: ["NotchTermCore"]
        ),
        .executableTarget(
            name: "NotchTermCoreChecks",
            dependencies: ["NotchTermCore"]
        )
    ]
)
