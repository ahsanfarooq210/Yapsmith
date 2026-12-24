import SwiftUI

/// Dictations that had no text box, plus anything typed here. Think out loud without opening another app.
struct NotesView: View {
    @ObservedObject var library: Library
    @ObservedObject var settings = Settings.shared
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Notes", subtitle: "When no text box is selected, what you say is saved here.")
                RowGroup {
                    HStack(spacing: 8) {
                        TextField("New note", text: $text, prompt: Text("Type a note, or \(settings.dictationHint) anywhere"), axis: .vertical)
                            .textFieldStyle(.roundedBorder).lineLimit(1...4).onSubmit(add)
                        Button("Add", action: add)
                            .buttonStyle(.borderedProminent).tint(UI.accent)
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    if library.notes.isEmpty {
                        Text("No notes yet.").foregroundStyle(UI.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18).padding(.vertical, 14)
                    }
                    ForEach(library.notes) { note in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(note.text).foregroundStyle(UI.ink).textSelection(.enabled)
                                Text("\(note.app) · \(note.date.formatted(.relative(presentation: .named)))").font(.caption).foregroundStyle(UI.tertiary)
                            }
                            Spacer(minLength: 8)
                            Button { TextBridge.copy(note.text) } label: { Image(systemName: "doc.on.doc") }
                                .buttonStyle(.borderless).foregroundStyle(UI.tertiary).help("Copy").accessibilityLabel("Copy note")
                            Button { library.notes.removeAll { $0.id == note.id } } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).foregroundStyle(UI.tertiary).help("Delete").accessibilityLabel("Delete note")
                        }
                        .padding(.horizontal, 18).padding(.vertical, 12)
                    }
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
