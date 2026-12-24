import SwiftUI

struct PaletteView: View {
    @ObservedObject var palette: Palette
    @ObservedObject var settings: Settings
    @FocusState private var focused: Bool

    private let columns = [GridItem(.flexible(), spacing: 2), GridItem(.flexible())]

    var body: some View {
        VStack(spacing: 0) {
            if palette.versions.isEmpty { actions } else { results }
            footer
        }
        .frame(width: 600, height: 620, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 14).fill(UI.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(UI.border))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .foregroundStyle(UI.ink)
        .environment(\.colorScheme, .dark) // dark in both appearances, like the pill
        .onAppear { focused = true }
    }

    // MARK: Actions screen

    private var actions: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                instructionField(placeholder: palette.isWriting
                    ? "What should I write? “a polite reply saying I'll be 10 minutes late”"
                    : "Tell it what to do… “reply saying yes”, “sound confident but polite”", size: 16)
                KeyCap("esc")
            }
            .padding(.leading, 18).padding(.trailing, 16).frame(height: 56)
            divider
            HStack(alignment: .top, spacing: 10) {
                if !palette.sourceApp.isEmpty { AppIcon(name: palette.sourceApp, size: 22) }
                VStack(alignment: .leading, spacing: 2) {
                    if palette.isWriting {
                        Text(palette.sourceApp.isEmpty ? "Write · nothing selected" : "Write in \(palette.sourceApp) · nothing selected")
                            .font(.system(size: 12)).foregroundStyle(UI.secondary)
                        Text("Say what you want and Yapsmith writes it where your cursor is.")
                            .font(.system(size: 13)).foregroundStyle(UI.ink.opacity(0.85)).lineLimit(1)
                    } else {
                        let words = palette.source.split(whereSeparator: \.isWhitespace).count
                        Text(palette.sourceApp.isEmpty ? "Selected · \(words) words" : "From \(palette.sourceApp) · \(words) words")
                            .font(.system(size: 12)).foregroundStyle(UI.secondary)
                        Text("“\(palette.source)”").font(.system(size: 13)).foregroundStyle(UI.ink.opacity(0.85)).lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(UI.subtle)
            divider
            if palette.busy {
                Spacer()
                HStack { Spacer(); ProgressView().tint(.white); Text(palette.isWriting ? "Writing…" : "Rewriting…").foregroundStyle(UI.secondary); Spacer() }
                Spacer()
            } else if palette.isWriting {
                // The rewrite actions need text to work on; with none, the request box is the whole palette.
                VStack(alignment: .leading, spacing: 8) {
                    if let error = palette.error { errorRow(error) }
                    label("Try")
                    ForEach(["Reply to Ali that the meeting moved to Friday", "Write a short thank-you note to the team",
                             "Client ko email likho ke invoice kal tak bhej dunga"], id: \.self) { example in
                        Button("“\(example)”") { palette.instruction = example; palette.refine() }
                            .buttonStyle(.plain).font(.system(size: 13)).foregroundStyle(UI.secondary)
                    }
                }
                .padding(18)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        if let error = palette.error { errorRow(error) }
                        label("Rewrite").padding(.horizontal, 8).padding(.top, 6)
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(Array(Action.rewrite.enumerated()), id: \.element) { index, action in
                                actionRow(action, shortcut: index + 1)
                            }
                        }
                        label("Tone").padding(.horizontal, 8).padding(.top, 12)
                        FlowLayout(spacing: 6) {
                            ForEach(Action.tones) { tone in
                                Button(tone.title) { palette.run(tone) }
                                    .buttonStyle(.plain).font(.system(size: 13))
                                    .padding(.horizontal, 12).frame(height: 30)
                                    .pill(UI.subtle, border: UI.border)
                            }
                        }
                        .padding(.horizontal, 8)
                        // One grid so every action shows without scrolling.
                        label("Translate and more").padding(.horizontal, 8).padding(.top, 12)
                        LazyVGrid(columns: columns, spacing: 2) {
                            ForEach(Action.languages + Action.extras) { actionRow($0, shortcut: nil) }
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
                Button { palette.back() } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32).contentShape(Rectangle()) }
                    .buttonStyle(.plain).background(RoundedRectangle(cornerRadius: 8).fill(UI.subtle))
                    .accessibilityLabel("Back to actions")
                Text(palette.lastAction?.title ?? "Result").font(.system(size: 15, weight: .semibold))
                Spacer()
                Picker("Length", selection: $palette.length) {
                    ForEach(Length.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 210)
                .onChange(of: palette.length) { palette.retry() }
            }
            .padding(.horizontal, 14).frame(height: 56)
            divider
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
            divider
            HStack(spacing: 12) {
                instructionField(placeholder: "Refine… “mention I'll send the deck first”", size: 14)
                KeyCap("↵")
            }
            .padding(.horizontal, 18).frame(height: 48)
            divider
            HStack(spacing: 8) {
                Button("Try again") { palette.retry() }.buttonStyle(.plain).foregroundStyle(UI.secondary)
                Spacer()
                Button("Copy") { palette.copy(palette.versions[palette.selected]) }
                    .keyboardShortcut("c", modifiers: .command)
                Button(palette.isWriting ? "Insert" : "Replace text") { palette.replace(with: palette.versions[palette.selected]) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent).tint(UI.accent)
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
                    KeyCap("⌘\(index + 1)")
                }
                Text(text).font(.system(size: 15)).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 11).fill(isSelected ? UI.tint : .clear))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(isSelected ? UI.accentText : UI.border, lineWidth: isSelected ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
        .simultaneousGesture(TapGesture(count: 2).onEnded { palette.replace(with: text) })
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Pieces

    private var divider: some View { Rectangle().fill(UI.border).frame(height: 1) }

    private func instructionField(placeholder: String, size: CGFloat) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundStyle(UI.accentText).accessibilityHidden(true)
            TextField(placeholder, text: $palette.instruction)
                .textFieldStyle(.plain).font(.system(size: size))
                .focused($focused)
                .onSubmit { palette.refine() }
        }
    }

    private func actionRow(_ action: Action, shortcut: Int?) -> some View {
        Button { palette.run(action) } label: {
            HStack(spacing: 12) {
                Image(systemName: action.symbol).font(.system(size: 13)).frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 8).fill(UI.subtle))
                VStack(alignment: .leading, spacing: 1) {
                    Text(action.title).font(.system(size: 14, weight: .medium))
                    if let detail = action.detail {
                        Text(detail).font(.system(size: 12)).foregroundStyle(UI.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if let shortcut { KeyCap("⌘\(shortcut)") }
            }
            .padding(.horizontal, 10).frame(minHeight: 50)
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
        .foregroundStyle(UI.dangerText)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(UI.dangerText.opacity(0.12)))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Circle().fill(settings.canRewrite ? UI.ok : UI.warnText).frame(width: 7, height: 7)
            Text(settings.aiLabel).lineLimit(1)
            Spacer()
            Text(palette.versions.isEmpty ? "↵ run · ⌘1–7 quick · esc close" : "⌘1–3 pick · ↵ replace · esc close")
        }
        .font(.system(size: 12)).foregroundStyle(UI.secondary)
        .padding(.horizontal, 18).frame(height: 38)
        .background(UI.canvas)
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(UI.secondary)
    }
}

/// Highlights a row on hover and press, like a menu.
private struct RowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(RoundedRectangle(cornerRadius: 9).fill(configuration.isPressed || hovering ? UI.tint : .clear))
                .onHover { hovering = $0 }
        }
    }
}

private struct OptionalShortcut: ViewModifier {
    let number: Int?
    func body(content: Content) -> some View {
        if let number { content.keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command) } else { content }
    }
}
