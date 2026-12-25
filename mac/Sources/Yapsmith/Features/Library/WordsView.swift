import SwiftUI

/// Words to spell right and short phrases that type something longer, taught in one place.
struct WordsView: View {
    @ObservedObject var library: Library
    @State private var say = ""
    @State private var type = ""
    @State private var editing: Snippet?
    @FocusState private var focus: Field?

    private enum Field { case say, type }

    var body: some View {
        SplitPage {
            ScrollView { spelledRight.padding(.horizontal, 14).padding(.vertical, 16) }
        } main: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: "Words") {
                        Text("Teach Yapsmith a spelling, or a short phrase that types something longer.")
                    } trailing: {}
                    composer
                    phrases.padding(.top, 8)
                }
                .pageColumn()
            }
        }
        .onDisappear(perform: save)
    }

    // MARK: Teaching

    private var composer: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                box("When I say") {
                    TextField("When I say", text: $say, prompt: .placeholder("A word or phrase"))
                        .textFieldStyle(.plain).font(.app(15, for: say)).focused($focus, equals: .say).onSubmit(teach)
                }
                .frame(width: 250)
                .contentShape(Rectangle()).onTapGesture { focus = .say }
                Line(vertical: true).padding(.vertical, 8)
                box("Type") {
                    LinesEditor(title: "Type", text: $type, placeholder: "The same, spelled right", size: 15).focused($focus, equals: .type)
                }
                .contentShape(Rectangle()).onTapGesture { focus = .type }
                Button("Teach", action: teach).buttonStyle(.filled).padding(.top, 16).padding(.trailing, 8)
                    .disabled(trigger.isEmpty)
                    .keyboardShortcut(editing == nil ? KeyboardShortcut(.return, modifiers: .command) : nil)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Text("Fill in when typing").padding(.trailing, 2)
                slots { type += $0; focus = .type }
                Spacer()
                Text("↵ new line, ⌘↵ teach")
            }
            .font(.app(12.5)).foregroundStyle(UI.secondary).lineLimit(1)
            .padding(.horizontal, 16).frame(height: 39)
            .background(UI.canvas)
            .overlay(alignment: .top) { Line() }
        }
        .background(UI.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(focus == nil ? UI.field : UI.accent))
    }

    /// Buttons for what Yapsmith can fill in.
    private func slots(insert: @escaping (String) -> Void) -> some View {
        ForEach(Snippet.slots, id: \.self) { slot in
            Button { insert("{\(slot)}") } label: {
                Text(slot).font(.app(12.5, .medium)).foregroundStyle(UI.ink)
                    .padding(.horizontal, 8).frame(height: 24)
                    .background(RoundedRectangle(cornerRadius: 6).fill(UI.control)).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("Insert \(slot)")
        }
    }

    private func box(_ title: String, @ViewBuilder field: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.app(12, .medium)).foregroundStyle(UI.secondary).accessibilityHidden(true)
            field()
        }
        .padding(.horizontal, 16).padding(.top, 11).padding(.bottom, 13)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var trigger: String { say.trimmingCharacters(in: .whitespaces) }

    /// With nothing to type instead, it's a word to spell right.
    private func teach() {
        guard !trigger.isEmpty else { return }
        if !type.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // The same phrase again replaces the old text: only one of the two would ever be typed.
            library.snippets.removeAll { $0.trigger.caseInsensitiveCompare(trigger) == .orderedSame }
            library.snippets.insert(Snippet(trigger: trigger, text: type), at: 0)
        } else if !library.words.contains(trigger) {
            library.words.insert(trigger, at: 0)
        }
        say = ""
        type = ""
        focus = .say
    }

    // MARK: Spelled right

    private var spelledRight: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                heading("Spelled right", library.words.count)
                Text(library.words.isEmpty ? "None yet. Type a name it gets wrong, like Kubernetes, and leave the second box empty."
                     : "Names you fix by hand after dictating are added here too.")
                    .font(.app(12.5)).lineSpacing(1).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 7)
            LazyVStack(spacing: 0) {
                ForEach(library.words.sorted { $0.localizedStandardCompare($1) == .orderedAscending }, id: \.self) { word in
                    HStack {
                        Text(word).font(.app(14, for: word)).lineLimit(1).help(word)
                        Spacer(minLength: 4)
                        IconButton("xmark", "Remove \(word)", size: 24) { library.words.removeAll { $0 == word } }
                    }
                    .padding(.leading, 7).frame(height: 32)
                }
            }
        }
    }

    private func heading(_ title: String, _ count: Int) -> some View {
        HStack(spacing: 7) {
            Text(title).font(.app(13.5, .semibold)).accessibilityAddTraits(.isHeader)
            if count > 0 { Text("\(count)").font(.app(13.5)).foregroundStyle(UI.secondary) }
        }
    }

    // MARK: Said short, typed long

    private var phrases: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("Said short, typed long", library.snippets.count)
            Text("Say the phrase while you dictate. Click one to edit it.").font(.app(12.5)).foregroundStyle(UI.secondary)
                .padding(.top, 2).padding(.bottom, 12)
            if library.snippets.isEmpty {
                Line()
                Text("None yet. Say “my calendar” and have your whole booking message typed for you.")
                    .font(.app(14)).foregroundStyle(UI.secondary).padding(.top, 14)
            }
            ForEach(library.snippets) { snippet in
                Line()
                if editing?.id == snippet.id { editor } else { row(snippet) }
            }
        }
    }

    private func row(_ snippet: Snippet) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Button { save(); editing = snippet } label: {
                HStack(alignment: .top, spacing: 18) {
                    Text("“\(snippet.trigger)”").font(.app(14, .medium, for: snippet.trigger)).frame(width: 150, alignment: .leading)
                    Text(snippet.shown).font(.app(14, for: snippet.text)).lineSpacing(4).reading(snippet.text)
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 12).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityHint("Edit")
            IconButton("trash", "Remove \(snippet.trigger)") { library.snippets.removeAll { $0.id == snippet.id } }.padding(.top, 7)
        }
    }

    private var editor: some View {
        let draft = Binding(get: { editing ?? Snippet(trigger: "", text: "") }, set: { editing = $0 })
        return VStack(alignment: .leading, spacing: 10) {
            TextField("When I say", text: draft.trigger).textFieldStyle(.plain).font(.app(14, .semibold, for: draft.wrappedValue.trigger))
            LinesEditor(title: "Type", text: draft.text, placeholder: "What to type", size: 14)
            HStack(spacing: 6) {
                Button("Save", action: save).buttonStyle(AppButton(height: 30)).keyboardShortcut(.return, modifiers: .command)
                    .disabled(draft.wrappedValue.isBlank)
                Button("Cancel") { editing = nil }.buttonStyle(AppButton(look: .quiet, height: 30)).keyboardShortcut(.cancelAction)
                Spacer()
                slots { draft.wrappedValue.text += $0 }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(UI.accent, lineWidth: 1.5))
        .padding(.vertical, 10)
    }

    /// Also when another phrase or tab is opened, so only Cancel drops an edit.
    private func save() {
        guard var draft = editing, !draft.isBlank, let index = library.snippets.firstIndex(where: { $0.id == draft.id }) else { return }
        draft.trigger = draft.trigger.trimmingCharacters(in: .whitespaces)
        library.snippets[index] = draft
        editing = nil
    }
}

extension Snippet {
    /// What Yapsmith fills in while typing: {date} and the rest, see `Library.fill`.
    static let slots = ["date", "time", "day", "clipboard", "name"]

    /// Nothing to say, or nothing to type.
    var isBlank: Bool { trigger.allSatisfy(\.isWhitespace) || text.allSatisfy(\.isWhitespace) }

    /// The text with its {slots} drawn as small labels.
    var shown: AttributedString {
        var shown = AttributedString(text)
        for slot in Self.slots {
            while let range = shown.range(of: "{\(slot)}") {
                var label = AttributedString("\u{2009}\(slot)\u{2009}")
                label.swiftUI.backgroundColor = UI.control
                label.swiftUI.font = .app(13, .medium)
                shown.replaceSubrange(range, with: label)
            }
        }
        return shown
    }
}

/// A text box that grows with its lines, where Return starts a new one. A vertical `TextField` would submit instead.
struct LinesEditor: View {
    let title: String
    @Binding var text: String
    let placeholder: String
    let size: CGFloat

    var body: some View {
        Text(text.isEmpty ? placeholder : text + (text.hasSuffix("\n") ? " " : "")).lineLimit(1...8)
            .foregroundStyle(UI.secondary).opacity(text.isEmpty ? 1 : 0)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .accessibilityHidden(true)
            .overlay {
                TextEditor(text: $text).foregroundStyle(UI.ink).tint(UI.accent)
                    .scrollContentBackground(.hidden).scrollIndicators(.never)
                    .padding(.horizontal, -5) // TextEditor's own inset, so its text sits on the placeholder
                    .accessibilityLabel(title)
            }
            .font(.app(size, for: text))
    }
}
