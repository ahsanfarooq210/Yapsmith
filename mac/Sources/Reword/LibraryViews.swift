import SwiftUI

struct DictionaryView: View {
    @ObservedObject var library: Library
    @State private var word = ""

    var body: some View {
        Form {
            Section {
                HStack {
                    TextField("Add a word", text: $word, prompt: Text("RipeSeed, Kubernetes, InshaAllah"))
                        .onSubmit(add)
                    Button("Add", action: add).disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Dictionary")
            } footer: {
                Text("Names and words Reword should always hear and spell right, in dictation and rewrites.")
            }
            Section("\(library.words.count) words") {
                if library.words.isEmpty { Text("No words yet").foregroundStyle(.secondary) }
                ForEach(library.words, id: \.self) { item in
                    HStack {
                        Text(item)
                        Spacer()
                        Button(role: .destructive) { library.words.removeAll { $0 == item } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).accessibilityLabel("Remove \(item)")
                    }
                }
            }
        }
        .formStyle(.grouped)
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
        Form {
            Section {
                TextField("Say", text: $trigger, prompt: Text("my calendar"))
                TextField("Type", text: $text, prompt: Text("Here's my calendar to pick a slot: …"), axis: .vertical).lineLimit(2...5)
                Button("Add snippet") {
                    library.snippets.insert(Snippet(trigger: trigger, text: text), at: 0)
                    trigger = ""
                    text = ""
                }
                .disabled(trigger.trimmingCharacters(in: .whitespaces).isEmpty || text.isEmpty)
            } header: {
                Text("Snippets")
            } footer: {
                Text("Say the short phrase while dictating and Reword types the full text.")
            }
            Section("\(library.snippets.count) snippets") {
                if library.snippets.isEmpty { Text("No snippets yet").foregroundStyle(.secondary) }
                ForEach($library.snippets) { $snippet in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("Say", text: $snippet.trigger).font(.system(.body, design: .monospaced))
                            TextField("Type", text: $snippet.text, axis: .vertical).foregroundStyle(.secondary)
                        }
                        Button(role: .destructive) { library.snippets.removeAll { $0.id == snippet.id } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).accessibilityLabel("Remove snippet")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct StylesView: View {
    @ObservedObject var library: Library
    @State private var app = ""

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("App").frame(width: 150, alignment: .leading)
                    Text("Tone").frame(width: 170, alignment: .leading)
                    Text("Write in").frame(width: 190, alignment: .leading)
                    Spacer()
                }
                .font(.caption).foregroundStyle(.secondary)
                ForEach($library.styles) { $style in
                    HStack {
                        TextField("App", text: $style.app).frame(width: 150)
                        Picker("Tone", selection: $style.tone) { ForEach(Tone.allCases, id: \.self) { Text($0.rawValue) } }
                            .frame(width: 170, alignment: .leading)
                        Picker("Write in", selection: $style.script) { ForEach(Script.allCases, id: \.self) { Text($0.rawValue) } }
                            .frame(width: 190, alignment: .leading)
                        Spacer()
                        Button(role: .destructive) { library.styles.removeAll { $0.id == style.id } } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).accessibilityLabel("Remove \(style.app)")
                    }
                    .labelsHidden() // the header row names the columns
                }
                HStack {
                    TextField("Add an app", text: $app, prompt: Text("Notes"))
                    Button("Add") {
                        library.styles.append(AppStyle(app: app.trimmingCharacters(in: .whitespaces), tone: .asSpoken, script: .auto))
                        app = ""
                    }
                    .disabled(app.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("App styles")
            } footer: {
                Text("When you dictate, Reword checks which app you're in and uses its tone and language. The name must match the app's name, like Slack or WhatsApp.")
            }
        }
        .formStyle(.grouped)
    }
}
