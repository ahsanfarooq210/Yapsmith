import SwiftUI

struct PaletteView: View {
    @ObservedObject var palette: Palette
    @ObservedObject var settings: Settings
    @FocusState private var focused: Bool

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible())]

    var body: some View {
        VStack(spacing: 0) {
            if palette.versions.isEmpty { actions } else { results }
            footer
        }
        .frame(width: 600, height: 620, alignment: .top)
        .font(.app(13)).foregroundStyle(UI.ink).tint(UI.accent)
        .background(RoundedRectangle(cornerRadius: 14).fill(UI.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(UI.border))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .onAppear { focused = true }
    }

    // MARK: Actions screen

    private var actions: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                WaveBars()
                instructionField(placeholder: palette.isWriting
                    ? "What should I write? “a polite reply saying I'll be late”"
                    : "Tell it what to do… “reply saying yes”", size: 16)
                KeyCap("esc", bordered: false)
            }
            .padding(.horizontal, 18).frame(height: 60)
            source
            if palette.busy {
                VStack(spacing: 16) {
                    WaveBars(heights: WaveBars.long, height: 56, width: 6, spacing: 6, animated: true)
                    Text(palette.isWriting ? "Writing…" : "Rewriting…").font(.app(16, .semibold))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if let error = palette.error { errorRow(error).padding(.horizontal, 14).padding(.top, 12) }
                if palette.isWriting { examples } else { actionList }
            }
        }
    }

    /// The selected text as a speech bubble, or where new text will go.
    private var source: some View {
        HStack(spacing: 10) {
            if !palette.sourceApp.isEmpty { AppIcon(name: palette.sourceApp, size: 24) }
            VStack(alignment: .leading, spacing: 1) {
                if palette.isWriting {
                    Text(palette.sourceApp.isEmpty ? "Write · nothing selected" : "Write in \(palette.sourceApp) · nothing selected").font(.app(12))
                    Text("Say what you want and Yapsmith writes it where your cursor is.").font(.app(13, .semibold)).lineLimit(1)
                } else {
                    let words = palette.source.split(whereSeparator: \.isWhitespace).count
                    Text(palette.sourceApp.isEmpty ? "Selected · \(words) words" : "From \(palette.sourceApp) · \(words) words").font(.app(12))
                    Text("“\(palette.source)”").font(.app(13, .semibold, for: palette.source)).lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bubble(UI.tint)
        .padding(.horizontal, 14)
    }

    /// The rewrite actions need text to work on; with none, the request box is the whole palette.
    private var examples: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                label("Try")
                ForEach(["Reply to Ali that the meeting moved to Friday", "Write a short thank-you note to the team",
                         "Client ko email likho ke invoice kal tak bhej dunga"], id: \.self) { example in
                    Button { palette.instruction = example; palette.refine() } label: {
                        Text("“\(example)”").font(.app(14, .medium))
                            .padding(.horizontal, 15).padding(.vertical, 10)
                            .bubble(UI.subtle, border: UI.border)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 20)
            Spacer(minLength: 0)
            Hills().frame(height: 150)
        }
    }

    private var actionList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                label("Rewrite").padding(.horizontal, 8)
                LazyVGrid(columns: columns, spacing: 3) {
                    ForEach(Array(Action.rewrite.enumerated()), id: \.element) { index, action in
                        actionRow(action, shortcut: index + 1)
                    }
                }
                label("Tone").padding(.horizontal, 8).padding(.top, 8)
                FlowLayout(spacing: 6) {
                    ForEach(Action.tones) { tone in
                        Button { palette.run(tone) } label: {
                            Text(tone.title).font(.app(13, .semibold))
                                .padding(.horizontal, 12).frame(height: 30)
                                .pill(UI.subtle, border: UI.border)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                // One grid so every action shows without scrolling.
                label("Translate and more").padding(.horizontal, 8).padding(.top, 8)
                LazyVGrid(columns: columns, spacing: 0) {
                    ForEach(Action.languages + Action.extras) { smallActionRow($0) }
                }
            }
            .padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 10)
        }
    }

    // MARK: Results screen

    private var results: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button { palette.back() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold))
                        .frame(width: 32, height: 32).background(Circle().fill(UI.canvas)).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to actions")
                Text(palette.lastAction?.title ?? "Result").font(.app(17, .bold)).lineLimit(1)
                Spacer()
                Segments(title: "Length", options: Length.allCases.map { ($0, $0.label) }, selection: $palette.length)
                    .onChange(of: palette.length) { palette.retry() }
            }
            .padding(.horizontal, 16).frame(height: 60)
            ScrollView {
                VStack(spacing: 10) {
                    if let error = palette.error { errorRow(error) }
                    ForEach(Array(palette.versions.enumerated()), id: \.offset) { index, version in
                        versionCard(version, index: index)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 12)
                .opacity(palette.busy ? 0.4 : 1)
            }
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    WaveBars(height: 16, width: 2.5, spacing: 2.5)
                    instructionField(placeholder: "Refine… “mention I'll send the deck first”", size: 14)
                    KeyCap("↵", bordered: false)
                }
                .padding(.horizontal, 14).frame(height: 42)
                .pill(UI.subtle, border: UI.border)
                HStack(spacing: 8) {
                    Button { palette.retry() } label: {
                        Text("Try again").font(.app(13, .semibold)).foregroundStyle(UI.secondary)
                            .padding(.horizontal, 4).frame(height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button("Copy") { palette.copy(palette.versions[palette.selected]) }
                        .keyboardShortcut("c", modifiers: .command)
                        .buttonStyle(.outlined)
                    Button(palette.isWriting ? "Insert" : "Replace text") { palette.replace(with: palette.versions[palette.selected]) }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.filled)
                }
                .disabled(palette.busy)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
    }

    private func versionCard(_ text: String, index: Int) -> some View {
        let isSelected = index == palette.selected
        return Button { palette.selected = index } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    label(index == 0 ? "Version 1 · Recommended" : "Version \(index + 1)", isSelected ? UI.accentStrong : UI.secondary)
                    Spacer()
                    KeyCap("⌘\(index + 1)", bordered: false)
                }
                Text(text).font(.app(15, for: text)).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
            .bubble(isSelected ? UI.tint : .clear, border: isSelected ? UI.accent : UI.border, lineWidth: 1.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
        .simultaneousGesture(TapGesture(count: 2).onEnded { palette.replace(with: text) })
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Pieces

    private func instructionField(placeholder: String, size: CGFloat) -> some View {
        TextField(placeholder, text: $palette.instruction, prompt: .placeholder(placeholder))
            .textFieldStyle(.plain).font(.app(size, for: palette.instruction))
            .focused($focused)
            .onSubmit { palette.refine() }
    }

    private func actionRow(_ action: Action, shortcut: Int) -> some View {
        Button { palette.run(action) } label: { ActionLabel(action: action, shortcut: "⌘\(shortcut)") }
            .buttonStyle(RowStyle())
            .keyboardShortcut(KeyEquivalent(Character("\(shortcut)")), modifiers: .command)
    }

    private func smallActionRow(_ action: Action) -> some View {
        Button { palette.run(action) } label: { ActionLabel(action: action, shortcut: nil) }
            .buttonStyle(RowStyle())
            .help(action.detail ?? "")
    }

    private func errorRow(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle").font(.system(size: 14, weight: .semibold))
            Text(message).font(.app(13, .semibold)).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(UI.warnText)
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 12).fill(UI.warnBackground))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Circle().fill(settings.canRewrite ? UI.accent : UI.warnText).frame(width: 7, height: 7)
            Text(settings.aiLabel).lineLimit(1)
            Spacer()
            Text(palette.versions.isEmpty ? "↵ run · ⌘1–7 quick · esc close" : "⌘1–3 pick · ↵ replace · esc close")
        }
        .font(.app(12)).foregroundStyle(UI.secondary)
        .padding(.horizontal, 18).frame(height: 40)
        .background(UI.canvas)
    }

    private func label(_ text: String, _ color: Color = UI.secondary) -> some View {
        Text(text).font(.app(12, .semibold)).foregroundStyle(color)
    }
}

/// One action. With a shortcut: icon tile, a line of detail and the keys. Without: a small icon and the name.
private struct ActionLabel: View {
    let action: Action
    let shortcut: String?
    @Environment(\.isRowLit) private var isLit

    var body: some View {
        HStack(spacing: 11) {
            if let shortcut {
                Image(systemName: action.symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(UI.accent)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 9).fill(UI.canvas))
                VStack(alignment: .leading, spacing: 0) {
                    Text(action.title).font(.app(14, .semibold))
                    if let detail = action.detail {
                        Text(detail).font(.app(12)).foregroundStyle(quiet).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Text(shortcut).font(.keys()).foregroundStyle(quiet)
            } else {
                Image(systemName: action.symbol).font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isLit ? UI.onAccent : UI.accentText).frame(width: 18)
                Text(action.title).font(.app(14, .semibold))
                Spacer(minLength: 0)
            }
        }
        .foregroundStyle(isLit ? UI.onAccent : UI.ink)
        .padding(.horizontal, 9).frame(height: shortcut == nil ? 34 : 47)
        .contentShape(Rectangle())
    }

    private var quiet: Color { isLit ? UI.onAccent : UI.secondary }
}

/// Highlights a row on hover and press, like a menu.
private struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            let isLit = configuration.isPressed || hovering
            configuration.label
                .environment(\.isRowLit, isLit)
                .background(RoundedRectangle(cornerRadius: 10).fill(isLit ? UI.accent : .clear))
                .onHover { hovering = $0 }
        }
    }
}

private struct RowLitKey: EnvironmentKey { static let defaultValue = false }

private extension EnvironmentValues {
    /// Set by RowStyle, so the row's text can turn to the color that reads on the accent.
    var isRowLit: Bool {
        get { self[RowLitKey.self] }
        set { self[RowLitKey.self] = newValue }
    }
}
