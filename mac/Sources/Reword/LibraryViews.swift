import SwiftUI

struct DictionaryView: View {
    @ObservedObject var library: Library
    @State private var word = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Dictionary", subtitle: "Names and words Reword should always hear and spell right, in dictation and rewrites.")
                Columns(sideWidth: 260) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 8) {
                            TextField("Add a word", text: $word, prompt: Text("Add a word, like RipeSeed"))
                                .textFieldStyle(.roundedBorder).controlSize(.large).onSubmit(add)
                            Button("Add", action: add)
                                .buttonStyle(.borderedProminent).tint(UI.accent).controlSize(.large)
                                .disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        Text(library.words.count == 1 ? "1 word" : "\(library.words.count) words").font(.headline)
                        if library.words.isEmpty {
                            Text("No words yet. Reword also adds names you correct by hand after dictating.")
                                .foregroundStyle(UI.secondary)
                        } else {
                            FlowLayout(spacing: 8) {
                                ForEach(library.words, id: \.self) { item in
                                    HStack(spacing: 2) {
                                        Text(item)
                                        Button { library.words.removeAll { $0 == item } } label: {
                                            Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 22, height: 22).contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain).foregroundStyle(UI.tertiary).accessibilityLabel("Remove \(item)")
                                    }
                                    .padding(.leading, 12).padding(.trailing, 4).frame(height: 30)
                                    .pill(UI.surface, border: UI.border)
                                }
                            }
                        }
                    }
                } side: {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("What changes").font(.headline)
                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                            GridRow {
                                Text("Without it").font(.caption.weight(.medium)).foregroundStyle(UI.secondary)
                                Text("With it").font(.caption.weight(.medium)).foregroundStyle(UI.secondary)
                            }
                            GridRow { Text("ripe seed").foregroundStyle(UI.secondary); Text("RipeSeed").fontWeight(.medium) }
                            GridRow { Text("cuber nettys").foregroundStyle(UI.secondary); Text("Kubernetes").fontWeight(.medium) }
                            GridRow { Text("insha allah").foregroundStyle(UI.secondary); Text("InshaAllah").fontWeight(.medium) }
                        }
                        Text("Add people's names, product names and the Urdu words you type often. The spelling here is what Reword writes.")
                            .font(.callout).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 12).fill(UI.subtle))
                }
            }
            .pagePadding()
        }
    }

    private func add() {
        let new = word.trimmingCharacters(in: .whitespaces)
        guard !new.isEmpty, !library.words.contains(new) else { return }
        library.words.insert(new, at: 0)
        word = ""
    }
}

struct SnippetsView: View {
    @ObservedObject var library: Library
    @State private var trigger = ""
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Snippets", subtitle: "Say a short phrase while dictating and Reword types the full text.")

                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("When you say").font(.callout.weight(.medium)).foregroundStyle(UI.secondary)
                        TextField("When you say", text: $trigger, prompt: Text("my calendar"))
                            .textFieldStyle(.roundedBorder).font(.system(.body, design: .monospaced)).labelsHidden()
                    }
                    .frame(width: 200)
                    Image(systemName: "arrow.right").foregroundStyle(UI.tertiary).padding(.bottom, 6).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Reword types").font(.callout.weight(.medium)).foregroundStyle(UI.secondary)
                        TextField("Reword types", text: $text, prompt: Text("Here's my calendar to pick a slot: …"), axis: .vertical)
                            .textFieldStyle(.roundedBorder).lineLimit(1...4).labelsHidden()
                    }
                    Button("Add snippet") {
                        library.snippets.insert(Snippet(trigger: trigger.trimmingCharacters(in: .whitespaces), text: text), at: 0)
                        trigger = ""
                        text = ""
                    }
                    .buttonStyle(.borderedProminent).tint(UI.accent)
                    .disabled(trigger.trimmingCharacters(in: .whitespaces).isEmpty || text.isEmpty)
                }
                .card(padding: 16)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(library.snippets.count == 1 ? "1 snippet" : "\(library.snippets.count) snippets").font(.headline)
                        Spacer()
                        if !library.snippets.isEmpty { Text("Click a phrase or text to edit it").font(.callout).foregroundStyle(UI.secondary) }
                    }
                    if library.snippets.isEmpty {
                        Text("No snippets yet.").foregroundStyle(UI.secondary)
                    } else {
                        RowGroup {
                            ForEach($library.snippets) { $snippet in
                                HStack(alignment: .firstTextBaseline, spacing: 20) {
                                    TextField("Say", text: $snippet.trigger)
                                        .textFieldStyle(.plain).font(.system(size: 13, design: .monospaced)).foregroundStyle(UI.accentStrong)
                                        .padding(.horizontal, 8).padding(.vertical, 4)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(UI.tint))
                                        .frame(width: 170)
                                    TextField("Type", text: $snippet.text, axis: .vertical).textFieldStyle(.plain)
                                    Button(role: .destructive) { library.snippets.removeAll { $0.id == snippet.id } } label: { Image(systemName: "trash") }
                                        .buttonStyle(.borderless).foregroundStyle(UI.tertiary).accessibilityLabel("Remove snippet \(snippet.trigger)")
                                }
                                .padding(.horizontal, 18).padding(.vertical, 12)
                            }
                        }
                    }
                }
            }
            .pagePadding()
        }
    }
}

struct StylesView: View {
    @ObservedObject var library: Library
    @ObservedObject var history: History
    @State private var app = ""

    private let columns = [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)]

    var body: some View {
        let apps = history.apps
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "App styles", subtitle: "When you dictate, Reword checks which app you're in and writes in that app's tone and language.")

                HStack(spacing: 10) {
                    Image(systemName: "mic").foregroundStyle(UI.secondary).accessibilityHidden(true)
                    Text("Examples use one sentence:").foregroundStyle(UI.secondary)
                    Text("“um so tell them the meeting is moved to 3 tomorrow”").fontWeight(.medium)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(UI.subtle))

                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    ForEach($library.styles) { $style in
                        card($style, uses: apps.first { $0.name.caseInsensitiveCompare(Library.appName(style.app)) == .orderedSame }?.count ?? 0)
                    }
                }

                LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Everywhere else").font(.headline)
                        Text("Apps without a style get your words as spoken, cleaned of “um”s and take-backs, in the language you spoke.")
                            .foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.field, style: StrokeStyle(lineWidth: 1, dash: [5])))

                    addCard(apps)
                }
            }
            .pagePadding()
        }
    }

    private func card(_ style: Binding<AppStyle>, uses: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AppIcon(name: style.wrappedValue.app, size: 32)
                VStack(alignment: .leading, spacing: 0) {
                    Text(style.wrappedValue.app).font(.headline)
                    Text(uses == 0 ? "Not used yet" : uses == 1 ? "Used once" : "Used \(uses) times").font(.caption).foregroundStyle(UI.tertiary)
                }
                Spacer()
                Button { library.styles.removeAll { $0.id == style.wrappedValue.id } } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).foregroundStyle(UI.tertiary).accessibilityLabel("Remove \(style.wrappedValue.app)")
            }
            chooser("Tone", Tone.allCases, style.tone)
            chooser("Write in", Script.allCases, style.script)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Changes").font(.callout).foregroundStyle(UI.secondary).frame(width: 60, alignment: .leading)
                FlowLayout(spacing: 6) {
                    Chip(title: "As in Settings", selected: style.wrappedValue.level == nil) { style.wrappedValue.level = nil }
                    ForEach(CleanupLevel.allCases, id: \.self) { level in
                        Chip(title: level.rawValue, selected: style.wrappedValue.level == level) { style.wrappedValue.level = level }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Example").font(.caption).foregroundStyle(UI.tertiary)
                Text(StyleExample.text(style.wrappedValue.tone, style.wrappedValue.script))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(UI.subtle))
        }
        .card(padding: 16)
    }

    private func chooser<Option: RawRepresentable & Hashable>(_ title: String, _ options: [Option], _ value: Binding<Option>) -> some View
        where Option.RawValue == String {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.callout).foregroundStyle(UI.secondary).frame(width: 60, alignment: .leading)
            FlowLayout(spacing: 6) {
                ForEach(options, id: \.self) { option in
                    Chip(title: option.rawValue, selected: value.wrappedValue == option) { value.wrappedValue = option }
                }
            }
        }
    }

    private func addCard(_ apps: [(name: String, count: Int)]) -> some View {
        let styled = Set(library.styles.map { Library.appName($0.app).lowercased() })
        let suggestions = apps.map(\.name).filter { !styled.contains($0.lowercased()) && $0 != "Unknown app" }.prefix(3)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Add an app").font(.headline)
            HStack(spacing: 8) {
                TextField("App name", text: $app, prompt: Text("App name, like Notes")).textFieldStyle(.roundedBorder).onSubmit { add(app) }
                Button("Add") { add(app) }.buttonStyle(.borderedProminent).tint(UI.accent)
                    .disabled(app.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !suggestions.isEmpty {
                FlowLayout(spacing: 6) {
                    Text("You've used Reword in").font(.callout).foregroundStyle(UI.secondary).frame(height: 28)
                    ForEach(suggestions, id: \.self) { name in
                        Button { add(name) } label: {
                            HStack(spacing: 6) {
                                AppIcon(name: name, size: 16)
                                Text(name).font(.system(size: 13))
                            }
                            .padding(.horizontal, 10).frame(height: 28)
                            .pill(UI.surface, border: UI.border)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add \(name)")
                    }
                }
            }
        }
        .card(padding: 16)
    }

    private func add(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        library.styles.append(AppStyle(app: name, tone: .asSpoken, script: .auto))
        app = ""
    }
}

/// What App styles shows for its example sentence under each tone and script. Illustrations, not AI output.
enum StyleExample {
    static func text(_ tone: Tone, _ script: Script) -> String {
        switch (script, tone) {
        case (.auto, .asSpoken), (.english, .asSpoken): "Tell them the meeting is moved to 3 tomorrow."
        case (.auto, .casual), (.english, .casual): "Heads up, the meeting's moved to 3 tomorrow."
        case (.auto, .professional), (.english, .professional): "Please let them know the meeting has moved to 3 p.m. tomorrow."
        case (.auto, .formal), (.english, .formal): "Kindly inform them that tomorrow's meeting has been rescheduled to 3 p.m."
        case (.romanUrdu, .asSpoken): "Unko bata do meeting kal 3 baje ho gayi hai."
        case (.romanUrdu, .casual): "Unko bata do meeting kal 3 baje shift ho gayi hai."
        case (.romanUrdu, .professional): "Unhein bata dein ke meeting kal 3 baje shift ho gayi hai."
        case (.romanUrdu, .formal): "Barah-e-karam unhein ittila dein ke kal ki meeting 3 baje muntaqil kar di gayi hai."
        case (.urdu, .asSpoken): "انہیں بتا دو میٹنگ کل 3 بجے ہو گئی ہے۔"
        case (.urdu, .casual): "انہیں بتا دو میٹنگ کل 3 بجے شفٹ ہو گئی ہے۔"
        case (.urdu, .professional): "انہیں بتا دیں کہ میٹنگ کل 3 بجے منتقل ہو گئی ہے۔"
        case (.urdu, .formal): "براہِ کرم انہیں مطلع کریں کہ کل کی میٹنگ 3 بجے منتقل کر دی گئی ہے۔"
        }
    }
}
