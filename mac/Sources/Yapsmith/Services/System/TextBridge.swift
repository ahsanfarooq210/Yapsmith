import AppKit
import Carbon

/// Reads and replaces the selection in the frontmost app by sending ⌘C / ⌘V, then puts the user's clipboard back.
enum TextBridge {
    static func isTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    @MainActor private static var last: Task<Void, Never>?

    /// One at a time: the second of two at once would take the first one's text for the user's clipboard and keep it there.
    @MainActor private static func inTurn<T: Sendable>(_ work: @escaping @Sendable () async -> T) async -> T {
        let before = last
        let task = Task { await before?.value; return await work() }
        last = Task { _ = await task.value }
        return await task.value
    }

    @MainActor static func copySelection() async -> String? { await inTurn { await copyNow() } }
    @MainActor static func paste(_ text: String) async { await inTurn { await pasteNow(text) } }

    // Off the main thread: reading the clipboard can wait on the app that filled it.
    private static func copyNow() async -> String? {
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

    private static func pasteNow(_ text: String) async {
        let board = NSPasteboard.general
        let saved = snapshot(board)
        board.clearContents()
        board.setString(text, forType: .string)
        let ours = board.changeCount
        press(kVK_ANSI_V)
        // Give the target app time to read the clipboard before we restore the old contents.
        try? await Task.sleep(for: .milliseconds(350))
        if board.changeCount == ours { restore(board, saved) } // else something was copied meanwhile, and that wins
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
