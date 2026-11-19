// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Dictator",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "0.18.0"),
    ],
    targets: [
        .executableTarget(
            name: "Dictator",
            dependencies: [.product(name: "WhisperKit", package: "WhisperKit")],
            path: "Sources/Dictator"
        ),
    ]
)
