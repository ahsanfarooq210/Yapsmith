import SwiftUI

struct SnippetsView: View {
    @ObservedObject var library: Library
    @State private var trigger = ""
    @State private var text = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Snippets", subtitle: "Say a short phrase while dictating and Yapsmith types the full text. Use {date}, {time}, {day}, {clipboard} or {name} in it.")

                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("When you say").font(.callout.weight(.medium)).foregroundStyle(UI.secondary)
                        TextField("When you say", text: $trigger, prompt: Text("my calendar"))
                            .textFieldStyle(.roundedBorder).font(.system(.body, design: .monospaced)).labelsHidden()
                    }
                    .frame(width: 200)
                    Image(systemName: "arrow.right").foregroundStyle(UI.tertiary).padding(.bottom, 6).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Yapsmith types").font(.callout.weight(.medium)).foregroundStyle(UI.secondary)
                        TextField("Yapsmith types", text: $text, prompt: Text("Here's my calendar to pick a slot: …"), axis: .vertical)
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
            .columnPage()
        }
    }
}
