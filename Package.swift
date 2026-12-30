// swift-tools-version: 6.0
import Foundation
import PackageDescription

let devDirEnv = ProcessInfo.processInfo.environment["DEVELOPER_DIR"]
let selectedDevDir = try? FileManager.default.destinationOfSymbolicLink(atPath: "/var/select/developer_dir")
let activeDevDir = devDirEnv ?? selectedDevDir ?? (
    FileManager.default.fileExists(atPath: "/Applications/Xcode.app/Contents/Developer")
        ? "/Applications/Xcode.app/Contents/Developer"
        : "/Library/Developer/CommandLineTools"
)
let cltTestingPlugin = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
var testSwiftSettings: [SwiftSetting] = []
if activeDevDir.hasPrefix("/Library/Developer/CommandLineTools"),
   FileManager.default.fileExists(atPath: cltTestingPlugin) {
    testSwiftSettings.append(.unsafeFlags(["-plugin-path", cltTestingPlugin]))
}

let package = Package(
    name: "MakiDuo",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MakiDuoCore", targets: ["MakiDuoCore"]),
        .executable(name: "MakiDuo", targets: ["MakiDuo"])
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
                .copy("Resources/AppIcon.icns"),
                .copy("Resources/Credits.html")
            ]
        ),
        .testTarget(
            name: "MakiDuoTests",
            dependencies: ["MakiDuoCore"],
            path: "Tests/MakiDuoTests",
            swiftSettings: testSwiftSettings
        )
    ],
    swiftLanguageModes: [.v5]
)
