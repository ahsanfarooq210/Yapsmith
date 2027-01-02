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
    // Nothing may arrive after it's closed: with "Replace right away" it would land in whatever app is in front by then.
    override func close() {
        super.close()
        Palette.shared.stop()
    }
    // Like Spotlight: clicking into another app closes the palette, since Esc can't reach it once it lost focus.
    override func resignKey() {
        super.resignKey()
        close()
    }
    // The text field has focus throughout and would keep the arrow keys to itself.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.modifierFlags.isDisjoint(with: [.shift, .command, .option, .control]),
           let step = [123: (-1, 0), 124: (1, 0), 125: (0, 1), 126: (0, -1)][Int(event.keyCode)], Palette.shared.move(step.0, step.1) { return }
        super.sendEvent(event)
    }
}

@MainActor
final class Palette: ObservableObject {
    static let shared = Palette()
    static let width: CGFloat = 560
    static let examples = ["Reply to Ali that the meeting moved to Friday", "Write a short thank-you note to the team",
                           "Client ko email likho ke invoice kal tak bhej dunga"]

    @Published var source = ""
    @Published var sourceApp = ""
    /// What was asked for on top of the action. Every one is worked out from `source`, never from an earlier result.
    struct Ask: Hashable { var length = Length.same, refinements: [String] = [] }
    struct Answer { var versions: [String], selected = 0 }
    @Published private(set) var ask = Ask()
    /// Kept until another action runs, so going back to a length shows the same versions again.
    @Published private(set) var answers: [Ask: Answer] = [:]
    /// The last one that was answered: it stays as an outline while the next one loads.
    private var answered = Ask()
    @Published var busy = false
    @Published var error: String?
    /// What's typed at the top, or in the refine box under the results.
    @Published var instruction = "" { didSet { if instruction != oldValue { row = firstRow } } }
    @Published var lastAction: Action?
    @Published var needsKey = false
    /// The highlighted action in the columns, and the highlighted row when it's a list.
    @Published var picked = Action.rewrite[0]
    @Published var row = 0
    private var panel: PalettePanel?
    private var task: Task<Void, Never>?
    private var isQuick = false
    /// Tests put their own here.
    var rewrite: (Action, String, Length, Int) async throws -> [String] = { try await Rewriter.run($0, text: $1, length: $2, count: $3) }

    var versions: [String] {
        get { answers[ask]?.versions ?? [] }
        set { answers[ask] = newValue.isEmpty ? nil : Answer(versions: newValue) }
    }
    var selected: Int {
        get { answers[ask]?.selected ?? 0 }
        set { answers[ask]?.selected = newValue }
    }
    var length: Length {
        get { ask.length }
        set { show(Ask(length: newValue, refinements: ask.refinements)) }
    }
    var showsResults: Bool { !answers.isEmpty || (busy && Settings.shared.showVersions) }
    /// What stands in for the versions while they load: the ones before, or the original text.
    var outline: [String] {
        let sample = isWriting ? String(repeating: "Something new to say ", count: 5) : source
        return answers[ask]?.versions ?? answers[answered]?.versions ?? Array(repeating: sample, count: 3)
    }

    /// Nothing selected: the palette writes new text at the cursor instead of rewriting.
    var isWriting: Bool { source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// The examples start with none highlighted, so Return in an empty palette doesn't write one of them.
    private var firstRow: Int { isWriting && request.isEmpty ? -1 : 0 }
    private var request: String { instruction.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: What it lists

    enum Row: Hashable { case action(Action), say(String) }

    /// The actions that match what's typed, then the typed words as an instruction. Empty while the columns show.
    var rows: [Row] {
        if isWriting { return (request.isEmpty ? Self.examples : [request]).map(Row.say) }
        return request.isEmpty ? [] : Action.matching(request).map(Row.action) + [.say(request)]
    }

    /// An arrow key. False when the text field should have it.
    func move(_ dx: Int, _ dy: Int) -> Bool {
        guard !needsKey else { return false }
        if showsResults {
            if dx != 0 {
                guard instruction.isEmpty else { return false }
                length = Length(rawValue: length.rawValue + dx) ?? length
                return true
            }
            guard !busy, !versions.isEmpty else { return false }
            selected = min(max(selected + dy, 0), versions.count - 1)
            return true
        }
        guard !busy else { return false }
        if !rows.isEmpty {
            guard dy != 0 else { return false }
            row = min(max(row + dy, 0), rows.count - 1)
            return true
        }
        let columns = Action.groups.map(\.actions)
        guard let column = columns.firstIndex(where: { $0.contains(picked) }), let index = columns[column].firstIndex(of: picked) else { return false }
        let target = columns[min(max(column + dx, 0), columns.count - 1)]
        picked = target[min(max(index + dy, 0), target.count - 1)]
        return true
    }

    /// Return: replaces with the picked version, or runs what's highlighted.
    func submit() {
        guard !busy else { return }
        if !versions.isEmpty { return request.isEmpty ? replace(with: versions[selected]) : refine() }
        guard !rows.isEmpty else { return run(picked) }
        if row >= 0 { run(rows[min(row, rows.count - 1)]) }
    }

    func run(_ row: Row) {
        instruction = ""
        switch row {
        case .action(let action): run(action)
        case .say(let words): run(.custom(words, title: isWriting ? "Write" : "Rewrite"))
        }
    }

    // MARK: Opening

    func open() async {
        if panel?.isVisible == true { return close() } // the same key again; ⌘C would go to the palette itself
        guard Settings.shared.canRewrite else { return askForKey() }
        guard Self.trusted() else { return }
        let app = Self.frontApp
        start(on: await TextBridge.copySelection() ?? "", from: app)
    }

    /// fn + ⌃ with text selected: the spoken words become the instruction.
    func openVoiceCommand(_ spoken: String, on text: String, app: String) {
        guard Settings.shared.canRewrite else { return askForKey() }
        start(on: text, from: app)
        run(Action(id: "voice", title: "Voice command", instruction: spoken))
    }

    private func start(on text: String, from app: String) {
        stop() // or the last text's result could land here
        source = text
        sourceApp = app
        (ask, answered, answers) = (Ask(), Ask(), [:])
        error = nil
        instruction = ""
        lastAction = nil
        needsKey = false
        picked = Action.rewrite[0]
        row = firstRow
        if !Settings.shared.offlineMode { Rewriter.connect() } // while they choose
        show()
    }

    /// Rewrites need the user's own AI key; dictation doesn't. Explains that instead of failing.
    private func askForKey() {
        needsKey = true
        show()
    }

    /// Hotkey straight to an action: no palette, just the pill.
    func quick(_ action: Action) async {
        guard Settings.shared.canRewrite else { return askForKey() }
        guard !isQuick else { return } // the same key again: both would be pasted
        isQuick = true
        defer { isQuick = false }
        let app = Self.frontApp, front = Self.frontID
        guard let text = await Self.grabSelection() else { return }
        HUD.show(action.progress, .progress)
        do {
            let versions = try await Rewriter.run(action, text: text, count: 1)
            History.shared.add(action: action.title, app: app, original: text, result: versions[0])
            guard Self.frontID == front else { // pasting would land in the app they went to
                return HUD.show("\(action.title) is ready. Click to copy it.", .info("square.on.square")) {
                    TextBridge.copy(versions[0])
                    HUD.copied()
                }
            }
            await TextBridge.paste(versions[0])
            HUD.show("Replaced", .done, badge: "⌘Z")
        } catch {
            HUD.show(error.localizedDescription, .error)
        }
    }

    // MARK: Running

    func run(_ action: Action) {
        lastAction = action
        (ask, answered, answers) = (Ask(), Ask(), [:])
        generate()
    }

    /// Another length or refinement of the same action: right away when it was made before.
    func show(_ next: Ask) {
        guard next != ask else { return }
        stop()
        error = nil
        ask = next
        if answers[next] == nil { generate() } else { answered = next }
    }

    /// Asks for what `ask` says, again if it's already there.
    func generate() {
        guard let action = lastAction else { return }
        stop()
        busy = true
        error = nil
        let ask = ask, count = Settings.shared.showVersions ? 3 : 1
        let refined = ask.refinements.isEmpty ? action
            : .custom(([action.instruction] + ask.refinements.map { "Also: \($0)" }).joined(separator: " "), title: action.title)
        task = Task {
            do {
                let versions = try await rewrite(refined, source, ask.length, count)
                guard !Task.isCancelled else { return }
                busy = false
                if count == 1 { return replace(with: versions[0]) }
                answers[ask] = Answer(versions: versions)
                answered = ask
            } catch {
                guard !Task.isCancelled else { return }
                busy = false
                self.error = error.localizedDescription
                if answers.isEmpty { return askAgain() }
                // Back to the versions that are there, with the words that didn't work ready to send again.
                if ask.refinements.count > answered.refinements.count, instruction.isEmpty { instruction = ask.refinements.last ?? "" }
                self.ask = answered
            }
        }
    }

    func stop() {
        task?.cancel()
        busy = false
    }

    func retry() { if let lastAction { run(lastAction) } }

    private func refine() {
        let words = request
        instruction = ""
        show(Ask(length: length, refinements: ask.refinements + [words]))
    }

    func removeRefinement(at index: Int) {
        var next = ask
        next.refinements.remove(at: index)
        show(next)
    }

    /// Where it was asked, so Return asks the same thing again.
    private func askAgain() {
        ask = Ask()
        guard let action = lastAction else { return }
        if Action.groups.contains(where: { $0.actions.contains(action) }) { picked = action } else {
            instruction = action.instruction
            row = rows.count - 1
        }
    }

    func replace(with text: String) {
        record(text)
        close()
        Task {
            try? await Task.sleep(for: .milliseconds(80)) // let focus return to the app before pasting
            await TextBridge.paste(text)
            HUD.show(isWriting ? "Inserted" : "Replaced", .done, badge: "⌘Z")
        }
    }

    func copy(_ text: String) {
        record(text)
        TextBridge.copy(text)
        close()
        HUD.copied()
    }

    private func record(_ result: String) {
        History.shared.add(action: lastAction?.title ?? "Rewrite", app: sourceApp, original: source, result: result)
    }

    func back() {
        stop()
        answers = [:]
        error = nil
        instruction = ""
        askAgain()
    }

    func close() { panel?.close() }

    // MARK: Selection and panel

    private static var frontID: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    private static var frontApp: String { Library.appName(NSWorkspace.shared.frontmostApplication?.localizedName) }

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
        let mouse = NSEvent.mouseLocation, height = max(panel.frame.height, 60)
        place(NSRect(x: mouse.x - Self.width / 2, y: mouse.y - height - 20, width: Self.width, height: height), near: mouse)
        panel.makeKeyAndOrderFront(nil)
    }

    /// The panel is as tall as what it shows. It grows downwards, unless that runs off the screen.
    func fit(_ height: CGFloat) {
        guard let panel, height > 0, abs(panel.frame.height - height) > 0.5 else { return }
        place(NSRect(x: panel.frame.minX, y: panel.frame.maxY - height, width: Self.width, height: height), near: NSPoint(x: panel.frame.midX, y: panel.frame.midY))
        panel.invalidateShadow()
    }

    /// Keeps the panel on the display `point` is on. Not `panel.screen`: that's nil while the panel first opens.
    private func place(_ frame: NSRect, near point: NSPoint) {
        var frame = frame
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        if let area = screen?.visibleFrame.insetBy(dx: 12, dy: 12) {
            frame.origin.x = min(max(frame.minX, area.minX), area.maxX - frame.width)
            frame.origin.y = min(max(frame.minY, area.minY), area.maxY - frame.height)
        }
        panel?.setFrame(frame, display: true)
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
        let host = NSHostingView(rootView: PaletteView(palette: self, settings: .shared))
        host.sizingOptions = [] // `fit` sizes the panel
        panel.contentView = host
        return panel
    }
}
