// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Voiceover",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "VoiceoverCore"),
        .executableTarget(name: "Voiceover", dependencies: ["VoiceoverCore"]),
        .testTarget(
            name: "VoiceoverCoreTests", dependencies: ["VoiceoverCore"],
            resources: [.copy("Resources")]),
    ]
)
