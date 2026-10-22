import AppKit
import Carbon
import SwiftUI

struct Shortcut: Codable, Equatable {
    var keyCode: Int
    var modifiers: Int // Carbon flags
    var label: String
}

/// Global hotkeys through Carbon: still the only public API that works system-wide without Input Monitoring.
enum Hotkeys {
    static let actions: [(id: String, title: String, fallback: Shortcut)] = [
        ("palette", "Open palette", Shortcut(keyCode: kVK_ANSI_2, modifiers: optionKey, label: "⌥2")),
        ("rephrase", "Rephrase selection", Shortcut(keyCode: kVK_ANSI_3, modifiers: optionKey, label: "⌥3")),
        ("shorten", "Shorten selection", Shortcut(keyCode: kVK_ANSI_4, modifiers: optionKey, label: "⌥4")),
        ("formalize", "Formalize selection", Shortcut(keyCode: kVK_ANSI_5, modifiers: optionKey, label: "⌥5")),
        ("pasteLast", "Paste last dictation", Shortcut(keyCode: kVK_ANSI_1, modifiers: optionKey, label: "⌥1")),
    ]
    static var run: (String) -> Void = { _ in }
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var refs: [EventHotKeyRef] = []
    private static var installed = false

    static func shortcut(_ id: String) -> Shortcut {
        UserDefaults.standard.data(forKey: "hotkey.\(id)").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) }
            ?? actions.first { $0.id == id }!.fallback
    }

    static func set(_ id: String, _ shortcut: Shortcut?) {
        UserDefaults.standard.set(shortcut.flatMap { try? JSONEncoder().encode($0) }, forKey: "hotkey.\(id)")
        apply()
    }

    /// (Re)registers every hotkey; call again after the user changes one.
    static func apply() {
        if !installed { installHandler(); installed = true }
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        for (index, action) in actions.enumerated() {
            let shortcut = shortcut(action.id), id = UInt32(index + 1)
            handlers[id] = { run(action.id) }
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.modifiers), EventHotKeyID(signature: OSType(0x5257_4F44), id: id),
                                   GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
            }
        }
    }

    /// Turns a key press from the recorder into a shortcut; bare keys are refused so typing still works.
    static func shortcut(from event: NSEvent) -> Shortcut? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers = 0, label = ""
        if flags.contains(.control) { modifiers |= controlKey; label += "⌃" }
        if flags.contains(.option) { modifiers |= optionKey; label += "⌥" }
        if flags.contains(.shift) { modifiers |= shiftKey; label += "⇧" }
        if flags.contains(.command) { modifiers |= cmdKey; label += "⌘" }
        guard modifiers != 0, let key = event.charactersIgnoringModifiers?.uppercased(), !key.isEmpty else { return nil }
        return Shortcut(keyCode: Int(event.keyCode), modifiers: modifiers, label: label + key)
    }

    private static func installHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            Hotkeys.handlers[key.id]?()
            return noErr
        }, 1, &spec, nil, nil)
    }
}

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

/// Small pill near the bottom of the screen for quick-mode progress and errors.
@MainActor
enum HUD {
    enum Style { case listening, progress, done, error }
    private static var panel: NSPanel?
    private static var hideTask: Task<Void, Never>?
    private static var placing = false // our own setFrame, not the user dragging

    /// Where the user dragged the pill: its bottom centre. Nil until they move it.
    private static var savedSpot: NSPoint? {
        get { UserDefaults.standard.string(forKey: "pillSpot").map(NSPointFromString) }
        set { UserDefaults.standard.set(newValue.map(NSStringFromPoint), forKey: "pillSpot") }
    }

    static func show(_ text: String, _ style: Style) {
        if style == .error { Log.add("Error shown: \(text)") }
        hideTask?.cancel()
        let panel = panel ?? makePanel()
        self.panel = panel
        let view = DraggableHost(rootView: Pill(text: text, style: style))
        panel.contentView = view
        let size = view.fittingSize
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        // The dragged spot wins while it's still on a connected screen; otherwise bottom centre of the screen in use.
        let spot = savedSpot.flatMap { point in NSScreen.screens.contains { $0.frame.contains(point) } ? point : nil }
            ?? screen.map { NSPoint(x: $0.visibleFrame.midX, y: $0.visibleFrame.minY + 60) }
        if let spot {
            placing = true
            panel.setFrame(NSRect(x: spot.x - size.width / 2, y: spot.y, width: size.width, height: size.height), display: true)
            placing = false
        }
        panel.orderFrontRegardless()
        guard style != .progress, style != .listening else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(style == .error ? 2.5 : 1.5))
            if !Task.isCancelled { panel.orderOut(nil) }
        }
    }

    static func hide() {
        hideTask?.cancel()
        panel?.orderOut(nil)
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true // drag it anywhere, like Wispr Flow's
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { _ in
            MainActor.assumeIsolated {
                guard !placing else { return }
                savedSpot = NSPoint(x: panel.frame.midX, y: panel.frame.minY)
            }
        }
        return panel
    }

    /// SwiftUI's host view doesn't let a click on it move the window; this one does.
    private final class DraggableHost<Content: View>: NSHostingView<Content> {
        override var mouseDownCanMoveWindow: Bool { true }
    }

    private struct Pill: View {
        let text: String
        let style: Style
        var body: some View {
            HStack(spacing: 8) {
                switch style {
                case .listening: Image(systemName: "mic.fill").foregroundStyle(.red)
                case .progress: ProgressView().controlSize(.small).tint(.white)
                case .done: Image(systemName: "checkmark").foregroundStyle(.green)
                case .error: Image(systemName: "exclamationmark.circle").foregroundStyle(Theme.danger)
                }
                Text(text).font(.system(size: 13)).foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Capsule().fill(Theme.panel))
            .fixedSize()
        }
    }
}

/// Developer mode's log: what Reword heard, sent, got back and how long it took, so a user can share it when
/// something goes wrong. Off by default; never records the API key.
enum Log {
    static let url = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Logs/Reword/reword.log")
    private static let queue = DispatchQueue(label: "reword.log")
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "devMode") }

    static func add(_ message: String) {
        guard isOn else { return }
        let line = "\(Date().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .current))) \(message)\n"
        queue.async {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // shortcut: starts over past 2 MB instead of rotating; plenty for sharing a recent problem.
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 2_000_000 { try? FileManager.default.removeItem(at: url) }
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(Data(line.utf8))
                try? handle.close()
            } else {
                try? Data(line.utf8).write(to: url)
            }
        }
    }

    /// The log with a header that says which build and Mac it came from, ready to paste to a person or an AI.
    static func shareable() -> String {
        let text = queue.sync { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        return "Reword \(Updates.version) · macOS \(os)\n\n" + text.split(separator: "\n").suffix(400).joined(separator: "\n")
    }

    static func clear() { queue.sync { try? FileManager.default.removeItem(at: url) } }
}
