import AppKit

#if DEBUG
// Xcode runs the tests inside the app: an empty one, without AppDelegate, so they never touch settings or the Keychain.
if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
    MainActor.assumeIsolated { NSApplication.shared.run() }
}
#endif

CommandLineTools.runIfAsked()

// Notifications and the microphone need a real Yapsmith.app; without one the app would crash a moment later.
precondition(Bundle.main.bundleIdentifier != nil, "Not running as an app. In Xcode, open Yapsmith.xcodeproj instead of Package.swift.")

Keychain.migrateOldInstall() // before anything reads Settings

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() } // the app holds its delegate weakly
}
