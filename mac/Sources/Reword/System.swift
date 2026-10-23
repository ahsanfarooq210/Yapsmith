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

/// Small pill docked to an edge of the screen: listening, progress, results and errors.
@MainActor
enum HUD {
    enum Style { case progress, done, error }
    /// Like Wispr Flow's flow bar: the pill only sits bottom centre or middle of the left or right edge.
    enum Edge: String, CaseIterable { case bottom, left, right }
    private static var panel: NSPanel?
    private static var hideTask: Task<Void, Never>?
    private static var resting = false // showing the dash, which turns upright on a side edge
    private nonisolated static let gap: CGFloat = 12 // panel to screen edge, clear of the Dock and menu bar

    /// The edge the user dragged the pill to.
    private static var edge: Edge {
        get { UserDefaults.standard.string(forKey: "pillEdge").flatMap(Edge.init) ?? .bottom }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "pillEdge") }
    }

    static func show(_ text: String, _ style: Style) {
        if style == .error { Log.add("Error shown: \(text)") }
        let seconds: Double? = switch style {
        case .progress: nil // stays until something replaces it
        case .done: 1.5
        case .error: 2.5
        }
        present(.message(text, style), hideAfter: seconds)
    }

    /// While dictating: the waveform, plus the timer, the hands-free hint or the command prompt.
    static func listen(_ mode: Dictation.Mode, since start: Date) {
        present(.listening(mode, since: start), hideAfter: nil)
    }

    /// Dictation with no text box to type into: the text in a card, one click to copy (Wispr's "dynamic island").
    static func offer(_ text: String) {
        place(DragView(NSHostingView(rootView: CopyCard(text: text))) {
            TextBridge.copy(text)
            show("Copied", .done)
        }, hideAfter: 20)
    }

    /// Back to the resting dash. Dragging the dash chooses where the pill appears, like Wispr Flow's.
    static func hide() {
        guard Settings.shared.showRestingBar else {
            hideTask?.cancel()
            panel?.orderOut(nil)
            return
        }
        present(.rest, hideAfter: nil)
        resting = true
    }

    private static func present(_ content: Pill.Content, hideAfter seconds: Double?) {
        place(DragView(NSHostingView(rootView: Pill(content: content, meter: .shared))), hideAfter: seconds)
    }

    private static func place(_ view: DragView, hideAfter seconds: Double?) {
        hideTask?.cancel()
        resting = false
        let panel = panel ?? makePanel()
        self.panel = panel
        let size = view.frame.size // before it becomes the content view, which resizes it to the panel's old size
        panel.contentView = view
        if let screen = mouseScreen { panel.setFrame(frame(size, edge, in: screen.visibleFrame), display: true) }
        panel.orderFrontRegardless()
        guard let seconds else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { hide() }
        }
    }

    /// The pill's frame while it's on screen; for `--pill-test`.
    static var shownFrame: NSRect? { panel?.isVisible == true ? panel?.frame : nil }

    private static var mouseScreen: NSScreen? { NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main }

    /// Where a pill of `size` docks: bottom centre, or vertically centred on a side, within `area` (a screen's visible frame).
    nonisolated static func frame(_ size: NSSize, _ edge: Edge, in area: NSRect) -> NSRect {
        let origin = switch edge {
        case .bottom: NSPoint(x: area.midX - size.width / 2, y: area.minY + gap)
        case .left: NSPoint(x: area.minX + gap, y: area.midY - size.height / 2)
        case .right: NSPoint(x: area.maxX - gap - size.width, y: area.midY - size.height / 2)
        }
        return NSRect(origin: origin, size: size)
    }

    /// The edge whose docked spot is closest to `point`, as Wispr picks one when the bar is dropped.
    nonisolated static func nearestEdge(to point: NSPoint, size: NSSize, in area: NSRect) -> Edge {
        Edge.allCases.min { a, b in
            let (fa, fb) = (frame(size, a, in: area), frame(size, b, in: area))
            return hypot(fa.midX - point.x, fa.midY - point.y) < hypot(fb.midX - point.x, fb.midY - point.y)
        }!
    }

    /// Dropped after a drag: glide to the nearest edge, like Wispr's return animation.
    private static func drop() {
        guard let panel, let screen = mouseScreen else { return }
        edge = nearestEdge(to: NSEvent.mouseLocation, size: panel.frame.size, in: screen.visibleFrame)
        // Blocks until it lands, so a still-running animation can't undo the redraw below.
        panel.setFrame(frame(panel.frame.size, edge, in: screen.visibleFrame), display: true, animate: true)
        if resting { hide() } // redraw the dash upright or flat for its new edge
    }

    /// Keeps the pill on the screen with the mouse: a jump to another screen snaps, a small shift (the Dock resizing) glides.
    private static func follow() {
        guard let panel, panel.isVisible, let screen = mouseScreen else { return }
        let target = frame(panel.frame.size, edge, in: screen.visibleFrame)
        guard target != panel.frame else { return }
        let glide = abs(target.minX - panel.frame.minX) < 100 && abs(target.minY - panel.frame.minY) < 100
        panel.setFrame(target, display: true, animate: glide)
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        // ponytail: polls every 400 ms like Wispr does; a global mouse-moved monitor would skip the idle wakeups.
        // Default run loop mode, so it pauses while the user is dragging the pill.
        Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in MainActor.assumeIsolated { follow() } }
        return panel
    }

    /// Covers the pill so every click drags it to an edge, or runs `onClick`. SwiftUI's own views would swallow the click.
    private final class DragView: NSView {
        private let onClick: (() -> Void)?
        init(_ content: NSView, onClick: (() -> Void)? = nil) {
            self.onClick = onClick
            super.init(frame: NSRect(origin: .zero, size: content.fittingSize))
            content.frame = bounds
            content.autoresizingMask = [.width, .height]
            addSubview(content)
        }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            if let onClick { return onClick() }
            guard let window else { return }
            let start = NSEvent.mouseLocation, origin = window.frame.origin
            window.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: .infinity, mode: .eventTracking) { event, stop in
                guard event?.type == .leftMouseDragged else { stop.pointee = true; return }
                let mouse = NSEvent.mouseLocation
                window.setFrameOrigin(NSPoint(x: origin.x + mouse.x - start.x, y: origin.y + mouse.y - start.y))
            }
            HUD.drop()
        }
    }

    /// A small dark capsule like Wispr Flow's: a live waveform while listening, a word or two otherwise.
    private struct Pill: View {
        enum Content {
            case rest // the idle dash
            case listening(Dictation.Mode, since: Date)
            case message(String, Style)
        }

        let content: Content
        @ObservedObject var meter: Meter

        var body: some View {
            if case .rest = content {
                // Resting dash: always there, drag it to move the pill. Upright on a side edge; the padding makes it easy to grab.
                let upright = HUD.edge != .bottom
                Capsule().fill(.black.opacity(0.55)).overlay(Capsule().strokeBorder(.white.opacity(0.4)))
                    .frame(width: upright ? 7 : 40, height: upright ? 40 : 7).padding(6)
            } else {
                capsule
            }
        }

        private var capsule: some View {
            HStack(spacing: 8) {
                switch content {
                case .rest: EmptyView()
                case .listening(let mode, let start):
                    if mode == .command {
                        Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(UI.accentText)
                    }
                    waveform
                    switch mode {
                    case .dictate:
                        // Fixed width: the panel is sized once, so the text must not grow as the seconds tick.
                        TimelineView(.periodic(from: start, by: 1)) { context in
                            Text(Duration.seconds(context.date.timeIntervalSince(start)).formatted(.time(pattern: .minuteSecond)))
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(UI.secondary)
                                .frame(width: 34, alignment: .leading)
                        }
                    case .handsFree: label("tap fn to finish", UI.secondary)
                    case .command: label("Say what to change", UI.ink)
                    }
                case .message(let text, let style):
                    switch style {
                    case .progress: ProgressView().controlSize(.mini).tint(.white)
                    case .done: Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.green)
                    case .error: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(UI.dangerText)
                    }
                    if !text.isEmpty { label(text, UI.ink) }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(.black.opacity(0.88)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.12)))
            .fixedSize()
            .environment(\.colorScheme, .dark) // dark in both appearances, like the palette
        }

        private func label(_ text: String, _ color: Color) -> some View {
            Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(color)
        }

        /// Bars follow the microphone level; a gentle wobble keeps them alive between buffers.
        private var waveform: some View {
            TimelineView(.animation) { timeline in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let loudness = min(1, sqrt(Double(meter.level)) * 3)
                HStack(spacing: 2.5) {
                    ForEach(0..<9, id: \.self) { bar in
                        let shape = [0.45, 0.65, 0.85, 1, 0.9, 1, 0.85, 0.65, 0.45][bar]
                        let wobble = 0.65 + 0.35 * sin(time * 9 + Double(bar) * 1.3)
                        Capsule().fill(.white)
                            .frame(width: 2.5, height: 3 + 15 * loudness * shape * wobble)
                    }
                }
                .frame(height: 18)
                .animation(.easeOut(duration: 0.08), value: meter.level)
            }
        }
    }
}

/// What was dictated when no text box had focus, with a Copy button. The whole card is the click target.
private struct CopyCard: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.system(size: 13)).foregroundStyle(UI.ink).lineLimit(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                Text("No text box was selected").font(.system(size: 11)).foregroundStyle(UI.secondary)
                Spacer()
                Label("Copy", systemImage: "doc.on.doc").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5).background(Capsule().fill(UI.accent))
            }
        }
        .padding(14)
        .frame(width: 380)
        .background(RoundedRectangle(cornerRadius: 16).fill(.black.opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.12)))
        .fixedSize(horizontal: false, vertical: true)
        .environment(\.colorScheme, .dark) // dark in both appearances, like the pill
    }
}

/// The microphone's loudness for the pill's waveform, updated from the audio tap.
@MainActor
final class Meter: ObservableObject {
    static let shared = Meter()
    @Published var level: Float = 0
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
