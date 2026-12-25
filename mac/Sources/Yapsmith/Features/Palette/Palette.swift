import AppKit
import Combine
import SwiftUI

/// Borderless panels refuse key status by default; the palette needs it for typing.
final class PalettePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
    override func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        let editor = super.fieldEditor(createFlag, for: object)
        editor?.useAppColors()
        return editor
    }
    // Like Spotlight: clicking into another app closes the palette, since Esc can't reach it once it lost focus.
    override func resignKey() {
        super.resignKey()
        close()
    }
}

@MainActor
final class Palette: ObservableObject {
    static let shared = Palette()

    @Published var source = ""
    @Published var versions: [String] = []
    @Published var selected = 0
    @Published var busy = false
    @Published var error: String?
    @Published var length = Length.same
    @Published var instruction = ""
    @Published var lastAction: Action?
    private var panel: PalettePanel?
    @Published var sourceApp = ""

    /// Nothing selected: the palette writes new text at the cursor instead of rewriting.
    var isWriting: Bool { source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func open() async {
        guard KeyGate.allow("Rewriting"), Self.trusted() else { return }
        sourceApp = Self.frontApp
        source = await TextBridge.copySelection() ?? ""
        versions = []
        error = nil
        instruction = ""
        lastAction = nil
        show()
    }

    /// Hotkey straight to an action: no palette, just the pill.
    func quick(_ action: Action) async {
        guard KeyGate.allow("Rewriting") else { return }
        let app = Self.frontApp
        guard let text = await Self.grabSelection() else { return }
        HUD.show("\(action.title)…", .progress)
        do {
            let versions = try await Rewriter.run(action, text: text, count: 1)
            await TextBridge.paste(versions[0])
            History.shared.add(action: action.title, app: app, original: text, result: versions[0])
            HUD.show("Replaced · ⌘Z to undo", .done)
        } catch {
            HUD.show(error.localizedDescription, .error)
        }
    }

    func run(_ action: Action) {
        lastAction = action
        busy = true
        error = nil
        let count = Settings.shared.showVersions ? 3 : 1
        Task {
            do {
                let result = try await Rewriter.run(action, text: source, length: length, count: count)
                busy = false
                if count == 1 { replace(with: result[0]) } else { versions = result; selected = 0 }
            } catch {
                busy = false
                self.error = error.localizedDescription
            }
        }
    }

    func retry() { if let lastAction { run(lastAction) } }

    func refine() {
        let extra = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !extra.isEmpty else { return }
        instruction = ""
        if let lastAction, !versions.isEmpty {
            run(.custom("\(lastAction.instruction) Also: \(extra)"))
        } else {
            run(.custom(extra))
        }
    }

    func replace(with text: String) {
        record(text)
        close()
        Task {
            try? await Task.sleep(for: .milliseconds(80)) // let focus return to the app before pasting
            await TextBridge.paste(text)
            HUD.show(isWriting ? "Inserted · ⌘Z to undo" : "Replaced · ⌘Z to undo", .done)
        }
    }

    func copy(_ text: String) {
        record(text)
        TextBridge.copy(text)
        close()
        HUD.show("Copied", .done)
    }

    private func record(_ result: String) {
        History.shared.add(action: lastAction?.title ?? "Rewrite", app: sourceApp, original: source, result: result)
    }

    private static var frontApp: String { Library.appName(NSWorkspace.shared.frontmostApplication?.localizedName) }

    /// fn + ⌃ with text selected: the spoken words become the instruction.
    func openVoiceCommand(_ spoken: String, on text: String, app: String) {
        source = text
        sourceApp = app
        versions = []
        error = nil
        instruction = ""
        show()
        run(Action(id: "voice", title: "Voice command", symbol: "mic", instruction: spoken))
    }

    func back() { versions = []; error = nil }
    func close() { panel?.close() }

    private static func trusted() -> Bool {
        guard TextBridge.isTrusted(prompt: true) else {
            HUD.show("Allow Yapsmith in Privacy & Security › Accessibility", .error)
            return false
        }
        return true
    }

    private static func grabSelection() async -> String? {
        guard trusted() else { return nil }
        guard let text = await TextBridge.copySelection(), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            HUD.show("Select some text first", .error)
            return nil
        }
        return text
    }

    private func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        let mouse = NSEvent.mouseLocation
        let size = NSSize(width: 600, height: 620)
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        var origin = NSPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height - 20)
        if let frame = screen?.visibleFrame {
            origin.x = min(max(origin.x, frame.minX + 12), frame.maxX - size.width - 12)
            origin.y = min(max(origin.y, frame.minY + 12), frame.maxY - size.height - 12)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func makePanel() -> PalettePanel {
        let panel = PalettePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: PaletteView(palette: self, settings: .shared))
        return panel
    }
}
