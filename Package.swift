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
        ),
        .testTarget(
            name: "DictateTests",
            dependencies: ["Dictate"],
            // Command Line Tools keep the Swift Testing macros where SwiftPM does not look.
            swiftSettings: [
                .unsafeFlags([
                    "-plugin-path", "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing",
                ])
            ]
        ),
    ]
)
