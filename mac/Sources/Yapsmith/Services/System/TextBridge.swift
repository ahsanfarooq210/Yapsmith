import AppKit
import Carbon

/// Reads and replaces the selection in the frontmost app by sending ⌘C / ⌘V, then puts the user's clipboard back.
enum TextBridge {
    static func isTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    static func copySelection() async -> String? {
        let board = NSPasteboard.general
        let saved = snapshot(board)
        let before = board.changeCount
        press(kVK_ANSI_C)
        for _ in 0..<20 where board.changeCount == before {
            try? await Task.sleep(for: .milliseconds(25))
        }
        // No clipboard change means nothing was selected (or the app ignores ⌘C).
        guard board.changeCount != before else { return nil }
        let text = board.string(forType: .string)
        restore(board, saved)
        return text
    }

    /// Puts text on the clipboard, replacing what was there.
    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func paste(_ text: String) async {
        let board = NSPasteboard.general
        let saved = snapshot(board)
        board.clearContents()
        board.setString(text, forType: .string)
        press(kVK_ANSI_V)
        // Give the target app time to read the clipboard before we restore the old contents.
        try? await Task.sleep(for: .milliseconds(350))
        restore(board, saved)
    }

    private static func press(_ key: Int) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: down)
            event?.flags = .maskCommand // explicit, so the still-held ⌥ from the hotkey doesn't leak in
            event?.post(tap: .cghidEventTap)
        }
    }

    static func snapshot(_ board: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (board.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type, $0) } })
        }
    }

    static func restore(_ board: NSPasteboard, _ items: [[NSPasteboard.PasteboardType: Data]]) {
        board.clearContents()
        board.writeObjects(items.map { saved in
            let item = NSPasteboardItem()
            for (type, data) in saved { item.setData(data, forType: type) }
            return item
        })
    }
}
