// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RazerTune",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "RazerTune", path: "Sources/RazerTune"),
        .testTarget(name: "RazerTuneTests", dependencies: ["RazerTune"], path: "Tests/RazerTuneTests"),
    ]
)
