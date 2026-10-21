// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Reword",
    platforms: [.macOS(.v26)], // SpeechAnalyzer (dictation) and Foundation Models (on-device AI) need macOS 26
    targets: [
        .executableTarget(name: "Reword", path: "Sources/Reword")
    ],
    swiftLanguageModes: [.v5]
)
