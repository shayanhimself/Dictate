// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Dictate",
    platforms: [.macOS(.v14)],
    dependencies: [
        // No traits: speech recognition only, without text-to-speech or diarization.
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.8", traits: [])
    ],
    targets: [
        .executableTarget(
            name: "Dictate",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")]
        )
    ]
)
