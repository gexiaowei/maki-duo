// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MakiDuo",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MakiDuoCore", targets: ["MakiDuoCore"]),
        .executable(name: "MakiDuo", targets: ["MakiDuo"]),
        .executable(name: "MakiDuoTestRunner", targets: ["MakiDuoTestRunner"])
    ],
    targets: [
        .target(
            name: "MakiDuoCore",
            path: "Sources/MakiDuoCore",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "MakiDuo",
            dependencies: ["MakiDuoCore"],
            path: "Sources/MakiDuo",
            resources: [
                .copy("Resources/PreviewAssets"),
                .copy("Resources/CustomIcons"),
                .copy("Resources/AppIcon.icns")
            ]
        ),
        .executableTarget(
            name: "MakiDuoTestRunner",
            dependencies: ["MakiDuoCore"],
            path: "Tests/MakiDuoTests"
        )
    ]
)
