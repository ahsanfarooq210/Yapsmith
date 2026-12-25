import SwiftUI

struct SnippetsView: View {
    @ObservedObject var library: Library
    @State private var trigger = ""
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PageHeader(title: "Snippets", subtitle: "Say a short phrase while dictating and Yapsmith types the full text. Use {date}, {time}, {day}, {clipboard} or {name} in it.")

                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("When you say").font(.app(13, .semibold)).foregroundStyle(UI.secondary)
                        TextField("When you say", text: $trigger, prompt: .placeholder("my calendar"))
                            .font(.keys(13, .regular)).labelsHidden().fieldBox()
                    }
                    .frame(width: 170)
                    Image(systemName: "arrow.right").font(.system(size: 14, weight: .medium)).foregroundStyle(UI.secondary)
                        .frame(height: 34).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Yapsmith types").font(.app(13, .semibold)).foregroundStyle(UI.secondary)
                        TextField("Yapsmith types", text: $text, prompt: .placeholder("Here's my calendar to pick a slot: …"), axis: .vertical)
                            .font(.app(13.5, for: text)).lineLimit(1...4).labelsHidden().fieldBox()
                    }
                    Button("Add snippet") {
                        library.snippets.insert(Snippet(trigger: trigger.trimmingCharacters(in: .whitespaces), text: text), at: 0)
                        trigger = ""
                        text = ""
                    }
                    .buttonStyle(.filled).fixedSize().padding(.bottom, 1)
                    .disabled(trigger.trimmingCharacters(in: .whitespaces).isEmpty || text.isEmpty)
                }
                .padding(.horizontal, 18).padding(.vertical, 16)
                .card()

                if library.snippets.isEmpty {
                    EmptyMeadow(title: "No snippets yet", text: "Add a phrase above, then say it while you dictate.")
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            SectionTitle(library.snippets.count == 1 ? "1 snippet" : "\(library.snippets.count) snippets")
                            Spacer()
                            Text("Click a phrase or text to edit it").font(.app(13)).foregroundStyle(UI.secondary)
                        }
                        RowGroup {
                            ForEach($library.snippets) { $snippet in
                                HStack(spacing: 20) {
                                    TextField("Say", text: $snippet.trigger)
                                        .textFieldStyle(.plain).font(.keys(13)).foregroundStyle(UI.accentStrong)
                                        .padding(.horizontal, 11).padding(.vertical, 6)
                                        .bubble(UI.tint, radius: 10)
                                        .frame(width: 168)
                                    TextField("Type", text: $snippet.text, axis: .vertical)
                                        .textFieldStyle(.plain).font(.app(14, for: snippet.text))
                                    IconButton("trash", "Remove snippet \(snippet.trigger)", role: .destructive) {
                                        library.snippets.removeAll { $0.id == snippet.id }
                                    }
                                }
                                .padding(.horizontal, 18).padding(.vertical, 13)
                            }
                        }
                    }
                }
            }
            .columnPage()
        }
    }
}
