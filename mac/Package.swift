// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Yapsmith",
    platforms: [.macOS(.v14)], // 26 brings the better speech engine (Recognizer) and offline AI (Foundation Models)
    targets: [
        .target(name: "ObjCCatch", path: "Sources/ObjCCatch"), // Objective-C exceptions from AVAudioEngine, as errors
        .executableTarget(name: "Yapsmith", dependencies: ["ObjCCatch"], path: "Sources/Yapsmith",
                          resources: [.copy("Resources/Fonts")]), // AppFont finds them; build.sh and Xcode copy them into the app
        .testTarget(name: "YapsmithTests", dependencies: ["Yapsmith"], path: "Tests/YapsmithTests")
    ],
    swiftLanguageModes: [.v5]
)
