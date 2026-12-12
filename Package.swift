// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "aim-trainer",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "AimCore"),
        .executableTarget(name: "AimTrainer", dependencies: ["AimCore"]),
        .testTarget(name: "AimCoreTests", dependencies: ["AimCore"]),
    ],
    swiftLanguageModes: [.v5]
)
