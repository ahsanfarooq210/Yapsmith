import AppKit
import SwiftUI

enum Theme {
    static let panel = Color(red: 0.118, green: 0.122, blue: 0.141)
    static let raised = Color(red: 0.165, green: 0.173, blue: 0.2)
    static let border = Color(red: 0.204, green: 0.212, blue: 0.239)
    static let selected = Color(red: 0.173, green: 0.208, blue: 0.314)
    static let accent = Color(red: 0.431, green: 0.549, blue: 1)
    static let text = Color(red: 0.949, green: 0.953, blue: 0.961)
    static let secondary = Color(red: 0.639, green: 0.655, blue: 0.69)
    static let danger = Color(red: 1, green: 0.541, blue: 0.478)
}

/// Borderless panels refuse key status by default; the palette needs it for typing.
final class PalettePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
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
    private var sourceApp = ""

    func open() async {
        guard KeyGate.allow("Rewriting") else { return }
        sourceApp = Self.frontApp
        guard let text = await Self.grabSelection() else { return }
        source = text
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
            HUD.show("Replaced · ⌘Z to undo", .done)
        }
    }

    func copy(_ text: String) {
        record(text)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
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

    private static func grabSelection() async -> String? {
        guard TextBridge.isTrusted(prompt: true) else {
            HUD.show("Allow Reword in Privacy & Security › Accessibility", .error)
            return nil
        }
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
        let size = NSSize(width: 600, height: 560)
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

struct PaletteView: View {
    @ObservedObject var palette: Palette
    @ObservedObject var settings: Settings
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if palette.versions.isEmpty { actions } else { results }
            footer
        }
        .frame(width: 600, height: 560, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.border))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .foregroundStyle(Theme.text)
        .onAppear { focused = true }
    }

    // MARK: Actions screen

    private var actions: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                label("Selected · \(palette.source.split(whereSeparator: \.isWhitespace).count) words")
                Text("“\(palette.source)”").font(.system(size: 13)).foregroundStyle(Theme.secondary).lineLimit(2)
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            Divider().overlay(Theme.border)
            instructionField(placeholder: "Tell it what to do… “sound confident but polite”")
            Divider().overlay(Theme.border)
            if palette.busy {
                Spacer()
                HStack { Spacer(); ProgressView().tint(.white); Text("Rewriting…").foregroundStyle(Theme.secondary); Spacer() }
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        if let error = palette.error { errorRow(error) }
                        label("Rewrite").padding(.horizontal, 10).padding(.top, 8)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 2), GridItem(.flexible())], spacing: 2) {
                            ForEach(Array(Action.rewrite.enumerated()), id: \.element) { index, action in
                                actionRow(action, shortcut: index + 1)
                            }
                        }
                        label("Tone").padding(.horizontal, 10).padding(.top, 10)
                        FlowRow(items: Action.tones) { tone in
                            Button(tone.title) { palette.run(tone) }
                                .buttonStyle(.plain).font(.system(size: 13))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Capsule().fill(Theme.raised))
                                .overlay(Capsule().stroke(Theme.border))
                        }
                        .padding(.horizontal, 10)
                        label("Language").padding(.horizontal, 10).padding(.top, 10)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 2), GridItem(.flexible())], spacing: 2) {
                            ForEach(Action.languages) { actionRow($0, shortcut: nil) }
                        }
                    }
                    .padding(10)
                }
            }
        }
    }

    // MARK: Results screen

    private var results: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { palette.back() } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain).frame(width: 28, height: 28).background(RoundedRectangle(cornerRadius: 7).fill(Theme.raised))
                    .accessibilityLabel("Back to actions")
                Text(palette.lastAction?.title ?? "Result").font(.system(size: 15, weight: .semibold))
                Spacer()
                Picker("Length", selection: $palette.length) {
                    ForEach(Length.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 210)
                .onChange(of: palette.length) { palette.retry() }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            Divider().overlay(Theme.border)
            ScrollView {
                VStack(spacing: 10) {
                    if let error = palette.error { errorRow(error) }
                    ForEach(Array(palette.versions.enumerated()), id: \.offset) { index, version in
                        versionCard(version, index: index)
                    }
                }
                .padding(14)
                .opacity(palette.busy ? 0.4 : 1)
            }
            instructionField(placeholder: "Refine… “mention I'll send the deck first”")
            HStack {
                Button("↻ Try again") { palette.retry() }.buttonStyle(.plain).foregroundStyle(Theme.secondary)
                Spacer()
                Button("Copy") { palette.copy(palette.versions[palette.selected]) }
                    .keyboardShortcut("c", modifiers: .command)
                Button("Replace text") { palette.replace(with: palette.versions[palette.selected]) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
            }
            .disabled(palette.busy)
            .padding(.horizontal, 18).padding(.vertical, 12)
        }
    }

    private func versionCard(_ text: String, index: Int) -> some View {
        let isSelected = index == palette.selected
        return Button { palette.selected = index } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    label(index == 0 ? "Version 1 · Recommended" : "Version \(index + 1)")
                    Spacer()
                    Text("⌘\(index + 1)").font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.secondary)
                }
                Text(text).font(.system(size: 15)).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? Theme.selected : .clear))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSelected ? Theme.accent : Theme.border, lineWidth: isSelected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
        .simultaneousGesture(TapGesture(count: 2).onEnded { palette.replace(with: text) })
    }

    // MARK: Pieces

    private func instructionField(placeholder: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundStyle(Theme.accent)
            TextField(placeholder, text: $palette.instruction)
                .textFieldStyle(.plain).font(.system(size: 15))
                .focused($focused)
                .onSubmit { palette.refine() }
            Text("↵").font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.secondary)
                .padding(.horizontal, 7).padding(.vertical, 3).background(RoundedRectangle(cornerRadius: 5).fill(Theme.raised))
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }

    private func actionRow(_ action: Action, shortcut: Int?) -> some View {
        Button { palette.run(action) } label: {
            HStack(spacing: 12) {
                Image(systemName: action.symbol).frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7).fill(Theme.raised))
                Text(action.title).font(.system(size: 14))
                Spacer()
                if let shortcut { Text("⌘\(shortcut)").font(.system(size: 11, design: .monospaced)).foregroundStyle(Theme.secondary) }
            }
            .padding(10)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowStyle())
        .modifier(OptionalShortcut(number: shortcut))
    }

    private func errorRow(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle")
            Text(message).font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Theme.danger)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.danger.opacity(0.12)))
    }

    private var footer: some View {
        HStack {
            Text(settings.hasKey ? "\(settings.provider.name) · \(settings.activeModel)" : "No AI key")
            Spacer()
            Text("↵ run · esc close")
        }
        .font(.system(size: 12)).foregroundStyle(Theme.secondary)
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(Color.black.opacity(0.18))
    }

    private func label(_ text: String) -> some View {
        Text(text.uppercased()).font(.system(size: 11)).tracking(0.6).foregroundStyle(Theme.secondary)
    }
}

private struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 8).fill(configuration.isPressed ? Theme.selected : .clear))
    }
}

private struct OptionalShortcut: ViewModifier {
    let number: Int?
    func body(content: Content) -> some View {
        if let number { content.keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command) } else { content }
    }
}

/// Wrapping row of chips.
private struct FlowRow<Item: Identifiable, Content: View>: View {
    let items: [Item]
    let content: (Item) -> Content
    var body: some View {
        FlowLayout(spacing: 8) { ForEach(items) { content($0) } }
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width == .infinity ? x : width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
