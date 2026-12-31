import SwiftUI

/// Pick an action or say what to do, then pick a version. Every state is only as tall as it needs to be.
struct PaletteView: View {
    @ObservedObject var palette: Palette
    @ObservedObject var settings: Settings
    @State private var hovered: Action?
    @State private var showsAll = false // of the original text
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if palette.needsKey {
                needsKey
            } else if palette.showsResults {
                results
            } else if palette.busy {
                working
            } else {
                request
            }
        }
        .frame(width: Palette.width)
        .fixedSize(horizontal: false, vertical: true)
        .font(.app(13.5)).foregroundStyle(UI.ink).tint(UI.accent)
        .background(UI.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(UI.border))
        .onChange(of: palette.source) { showsAll = false }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { palette.fit($0) }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: Asking

    private var request: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "sparkle").font(.system(size: 15, weight: .medium)).foregroundStyle(UI.accentText).accessibilityHidden(true)
                field(palette.isWriting ? "What should I write?" : "Tell it what to do, or pick", size: 15.5)
            }
            .padding(.horizontal, 18).frame(height: 50)
            source
            if let error = palette.error { problem(error, retry: true) }
            if palette.rows.isEmpty { columns } else { list }
            footer(palette.isWriting ? "↵ write at your cursor · esc close"
                   : palette.rows.count == 1 ? "↵ run · esc close" : "arrows to move · ↵ run · esc close")
        }
    }

    /// What it works on, or where new text will go. Stays on screen with the results, to compare; a click shows all of it.
    private var source: some View {
        let isLong = !palette.isWriting && (palette.source.count > 48 || palette.source.contains("\n"))
        return HStack(alignment: showsAll ? .top : .center, spacing: 8) {
            if !palette.sourceApp.isEmpty { AppIcon(name: palette.sourceApp, size: 18) }
            if palette.isWriting {
                Text("Nothing selected. This goes where your cursor is\(palette.sourceApp.isEmpty ? "" : " in \(palette.sourceApp)").")
            } else {
                let words = palette.source.split(whereSeparator: \.isWhitespace).count
                Text("\(words) \(words == 1 ? "word" : "words")\(palette.sourceApp.isEmpty ? "" : " from \(palette.sourceApp)")").fixedSize()
                Text("“\(showsAll ? palette.source : palette.source.replacingOccurrences(of: "\n", with: " "))”")
                    .font(.app(12.5, for: palette.source)).truncationMode(.tail).lineLimit(showsAll ? 8 : 1)
            }
            Spacer(minLength: 0)
            if isLong { Image(systemName: showsAll ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .semibold)).padding(.top, showsAll ? 4 : 0) }
        }
        .font(.app(12.5)).lineLimit(1).foregroundStyle(UI.secondary)
        .contentShape(Rectangle())
        .onTapGesture { if isLong { showsAll.toggle() } }
        .accessibilityElement(children: .combine).accessibilityAddTraits(isLong ? .isButton : [])
        .padding(.horizontal, 18).padding(.bottom, 10)
    }

    private var columns: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(Array(zip(Action.groups, [174, 142, 212] as [CGFloat])), id: \.0.title) { group, width in
                VStack(alignment: .leading, spacing: 0) {
                    Text(group.title).font(.app(12, .medium)).foregroundStyle(UI.secondary).padding(.horizontal, 10).padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(group.actions.enumerated()), id: \.element) { index, action in
                        let shortcut = group.title == "Rewrite" ? index + 1 : nil
                        Button { palette.run(action) } label: { rowLabel(action.title, shortcut.map { "⌘\($0)" }) }
                            .buttonStyle(MenuRowStyle(selected: action == palette.picked))
                            .keyboardShortcut(shortcut.map { KeyboardShortcut(KeyEquivalent(Character("\($0)")), modifiers: .command) })
                            .accessibilityHint(action.detail ?? "")
                            .onHover { inside in if inside { hovered = action } else if hovered == action { hovered = nil } }
                    }
                }
                .frame(width: width)
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottomTrailing) {
            let shown = hovered ?? palette.picked
            VStack(alignment: .leading, spacing: 0) {
                Text(shown.title).font(.app(12.5, .semibold)).foregroundStyle(UI.ink)
                Text(shown.detail ?? "").font(.app(12.5)).foregroundStyle(UI.secondary)
            }
            .lineLimit(1).frame(width: 202, alignment: .leading).padding(.bottom, 4)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 10).padding(.bottom, 10)
    }

    private var list: some View {
        VStack(spacing: 0) {
            if !palette.isWriting { // ⌘1–7 keep working while the columns they're shown in are away
                ForEach(Array(Action.rewrite.enumerated()), id: \.element) { index, action in
                    Button("") { palette.run(action) }.buttonStyle(.plain).frame(width: 0, height: 0)
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
                .accessibilityHidden(true)
            }
            ForEach(Array(palette.rows.enumerated()), id: \.offset) { index, row in
                Button { palette.run(row) } label: {
                    switch row {
                    case .action(let action): rowLabel(action.title, action.detail)
                    case .say(let words):
                        rowLabel(palette.isWriting && palette.instruction.isEmpty ? "“\(words)”" : "\(palette.isWriting ? "Write" : "Do this"): “\(words)”",
                                 palette.instruction.isEmpty ? nil : "↵")
                    }
                }
                .buttonStyle(MenuRowStyle(selected: index == palette.row))
            }
        }
        .padding(.horizontal, 10).padding(.bottom, 10)
    }

    private func rowLabel(_ title: String, _ detail: String?) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.app(13.5, for: title))
            Spacer(minLength: 0)
            if let detail { Text(detail).font(.app(12)).foregroundStyle(UI.secondary) }
        }
        .lineLimit(1)
        .padding(.horizontal, 10).frame(height: 30).contentShape(Rectangle())
    }

    // MARK: Waiting, no key

    private var working: some View {
        HStack(spacing: 14) {
            WaveBars(animated: true)
            Text(progress).font(.app(15, .medium))
            Spacer()
            Text("esc cancel").font(.app(12)).foregroundStyle(UI.secondary)
            if !palette.sourceApp.isEmpty { AppIcon(name: palette.sourceApp, size: 20) }
        }
        .padding(.horizontal, 18).frame(height: 60)
    }

    private func problem(_ message: String, retry: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.circle").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
            Text(message).font(.app(13, .medium)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if retry { Button("Try again") { palette.retry() }.buttonStyle(AppButton(look: .outlined, height: 28)) }
        }
        .foregroundStyle(UI.warnText)
        .padding(.leading, 12).padding(.trailing, retry ? 6 : 12).padding(.vertical, retry ? 6 : 8)
        .background(RoundedRectangle(cornerRadius: 8).fill(UI.warnBackground))
        .padding(.horizontal, 14).padding(.bottom, 10)
    }

    private var needsKey: some View {
        HStack(alignment: .top, spacing: 18) {
            Logo(size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text("Rewriting needs a free AI key").font(.app(16, .semibold))
                Text("It takes about a minute, and the key stays on this Mac. Dictation keeps working without one.")
                    .font(.app(14)).lineSpacing(2).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Button("Add a free key") { palette.close(); Navigation.openSettings(.ai) }.buttonStyle(.filled).keyboardShortcut(.defaultAction)
                    Button("Not now") { palette.close() }.buttonStyle(.quiet)
                }
                .padding(.top, 12)
            }
            Spacer(minLength: 0)
        }
        .padding(22)
    }

    // MARK: Results

    private var results: some View {
        let refining = !palette.instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let waiting = palette.busy || palette.versions.isEmpty
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                IconButton("chevron.left", "Back to actions (⌘[)") { palette.back() }.keyboardShortcut("[", modifiers: .command)
                Text(heading).font(.app(15, .semibold, for: heading)).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer()
                Segments(title: "Length", options: Length.allCases.map { ($0, $0.label) }, selection: $palette.length)
            }
            .padding(.leading, 10).padding(.trailing, 14).frame(height: 50)
            source
            if let error = palette.error { problem(error) }
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(palette.outline.enumerated()), id: \.offset) { index, version in versionRow(version, index) }
                }
                .padding(.horizontal, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: 320)
            .disabled(waiting).accessibilityHidden(waiting)
            .overlay { if palette.busy { waitingLabel } }
            if !palette.ask.refinements.isEmpty { refinements }
            HStack(spacing: 6) {
                field("Refine: “mention the deck”", size: 13.5).padding(.horizontal, 12).frame(height: 34)
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(UI.field))
                IconButton("arrow.clockwise", "Write new versions (⌘R)", size: 34) { palette.generate() }
                    .keyboardShortcut("r", modifiers: .command).disabled(waiting)
                Button("Copy") { palette.copy(palette.versions[palette.selected]) }
                    .buttonStyle(AppButton(look: .outlined, height: 34)).keyboardShortcut("c", modifiers: .command).disabled(waiting)
                Button("\(refining ? "Refine" : palette.isWriting ? "Insert" : "Replace") ↵") { palette.submit() }
                    .buttonStyle(AppButton(height: 34)).disabled(waiting)
            }
            .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 12)
            footer(waiting ? "esc cancel" : refining ? "↵ refine · esc close"
                   : "↑↓ pick · ←→ length · ↵ \(palette.isWriting ? "insert" : "replace") · esc close")
        }
    }

    private var waitingLabel: some View {
        HStack(spacing: 10) {
            WaveBars(animated: true)
            Text(progress).font(.app(13.5, .medium))
        }
        .padding(.horizontal, 16).frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 10).fill(UI.surface).strokeBorder(UI.border))
    }

    /// What was typed to refine the results; taking one away goes back to how they were.
    private var refinements: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(palette.ask.refinements.enumerated()), id: \.offset) { index, words in
                    HStack(spacing: 2) {
                        Text(words).font(.app(12.5, .medium, for: words)).lineLimit(1).frame(maxWidth: 300).fixedSize()
                        IconButton("xmark", "Remove “\(words)”", size: 20) { palette.removeRefinement(at: index) }
                    }
                    .foregroundStyle(UI.accentStrong)
                    .padding(.leading, 10).padding(.trailing, 3).frame(height: 26)
                    .background(Capsule().fill(UI.tint))
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.top, 8)
    }

    /// What was asked: the action's name, or the words themselves.
    private var heading: String {
        guard let action = palette.lastAction else { return "Result" }
        return ["voice", "custom"].contains(action.id) ? "“\(action.instruction)”" : action.title
    }

    private var progress: String {
        if palette.isWriting { return "Writing…" }
        if !palette.answers.isEmpty, palette.versions.isEmpty, palette.length != .same { return "Making it \(palette.length.label.lowercased())…" }
        return palette.lastAction?.progress ?? "Rewriting…"
    }

    private func versionRow(_ text: String, _ index: Int) -> some View {
        let selected = index == palette.selected && !palette.busy
        let words = text.split(whereSeparator: \.isWhitespace).count
        return Button { palette.selected = index } label: {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    if index == 0, palette.outline.count > 1 {
                        Text("Recommended").font(.app(12, .medium)).foregroundStyle(selected ? UI.accentStrong : UI.secondary)
                    }
                    Text(text).font(.app(14.5, for: text)).lineSpacing(3).multilineTextAlignment(.leading).reading(text)
                }
                VStack(alignment: .trailing, spacing: 1) {
                    Text("⌘\(index + 1)")
                    Text("\(words) \(words == 1 ? "word" : "words")")
                }
                .font(.app(12)).foregroundStyle(selected ? UI.accentStrong : UI.secondary).fixedSize()
            }
            .redacted(reason: palette.busy ? .placeholder : [])
            .opacity(palette.busy ? 0.5 : 1)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(selected ? UI.tint : .clear).strokeBorder(selected ? UI.heat[2] : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
        .simultaneousGesture(TapGesture(count: 2).onEnded { palette.replace(with: text) })
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Pieces

    private func field(_ prompt: String, size: CGFloat) -> some View {
        TextField(prompt, text: $palette.instruction, prompt: .placeholder(prompt))
            .textFieldStyle(.plain).font(.app(size, for: palette.instruction))
            .focused($focused)
            .onSubmit { palette.submit() }
            .onAppear { focused = true }
    }

    private func footer(_ keys: String) -> some View {
        HStack(spacing: 7) {
            Circle().fill(settings.canRewrite ? UI.accent : UI.warnText).frame(width: 6, height: 6)
            Text(settings.aiLabel)
            Spacer()
            Text(keys)
        }
        .font(.app(12)).foregroundStyle(UI.secondary).lineLimit(1)
        .padding(.horizontal, 18).frame(height: 32)
        .background(UI.canvas)
        .overlay(alignment: .top) { Line() }
    }
}
