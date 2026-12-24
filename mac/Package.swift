// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Yapsmith",
    platforms: [.macOS(.v26)], // SpeechAnalyzer (dictation) and Foundation Models (on-device AI) need macOS 26
    targets: [
        .target(name: "ObjCCatch", path: "Sources/ObjCCatch"), // Objective-C exceptions from AVAudioEngine, as errors
        .executableTarget(name: "Yapsmith", dependencies: ["ObjCCatch"], path: "Sources/Yapsmith"),
        .testTarget(name: "YapsmithTests", dependencies: ["Yapsmith"], path: "Tests/YapsmithTests")
    ],
    swiftLanguageModes: [.v5]
)
