import AppKit

CommandLineTools.runIfAsked()

Keychain.migrateOldInstall() // before anything reads Settings

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
