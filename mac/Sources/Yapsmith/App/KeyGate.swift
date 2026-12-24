import AppKit

/// Rewrites need the user's own AI key; dictation doesn't. Explains that instead of failing.
@MainActor
enum KeyGate {
    static func allow(_ feature: String) -> Bool {
        guard !Settings.shared.canRewrite else { return true }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "\(feature) needs a free AI key"
        alert.informativeText = "Dictation works without one. For this, add a free key from Google Gemini, Groq or OpenRouter. It takes about a minute, and the key stays on this Mac."
        alert.addButton(withTitle: "Add a free key")
        alert.addButton(withTitle: "Not now")
        if alert.runModal() == .alertFirstButtonReturn {
            Navigation.shared.settingsPage = .ai
            (NSApp.delegate as? AppDelegate)?.showHome(.settings)
        }
        return false
    }
}
