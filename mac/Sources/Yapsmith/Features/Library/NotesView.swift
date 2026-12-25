import SwiftUI

/// Dictations that had no text box, plus anything typed here. Think out loud without opening another app.
struct NotesView: View {
    @ObservedObject var library: Library
    @ObservedObject var settings = Settings.shared
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PageHeader(title: "Notes", subtitle: "When no text box is selected, what you say is saved here.")
                RowGroup {
                    HStack(spacing: 8) {
                        TextField("New note", text: $text, prompt: .placeholder("Type a note, or \(settings.dictationHint) anywhere"), axis: .vertical)
                            .font(.app(13.5, for: text)).lineLimit(1...4).onSubmit(add).fieldBox()
                        Button("Add", action: add)
                            .buttonStyle(.filled)
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 13)
                    ForEach(library.notes) { note in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(note.text).font(.app(14, .medium, for: note.text)).foregroundStyle(UI.ink).textSelection(.enabled)
                                Text("\(note.app) · \(note.date.formatted(.relative(presentation: .named)))").font(.app(12)).foregroundStyle(UI.secondary)
                            }
                            Spacer(minLength: 8)
                            IconButton("doc.on.doc", "Copy note") { TextBridge.copy(note.text) }.help("Copy")
                            IconButton("trash", "Delete note") { library.notes.removeAll { $0.id == note.id } }.help("Delete")
                        }
                        .padding(.horizontal, 18).padding(.vertical, 13)
                    }
                }
                if library.notes.isEmpty {
                    EmptyMeadow(title: "No notes yet",
                                text: "\(settings.tapToTalk ? "Tap" : "Hold") \(settings.dictationKey.label) anywhere and say what’s on your mind. It lands here.")
                }
            }
            .columnPage()
        }
    }

    private func add() {
        let new = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !new.isEmpty else { return }
        library.notes.insert(Note(text: new, app: "Yapsmith"), at: 0)
        text = ""
    }
}
