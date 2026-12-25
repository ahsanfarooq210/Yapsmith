import SwiftUI

struct DictionaryView: View {
    @ObservedObject var library: Library
    @State private var word = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PageHeader(title: "Dictionary", subtitle: "Names and words Yapsmith should always hear and spell right.")
                RowGroup {
                    HStack(spacing: 8) {
                        TextField("Add a word", text: $word, prompt: .placeholder("Add a word, like Kubernetes"))
                            .font(.app(13.5, for: word)).onSubmit(add).fieldBox()
                        Button("Add", action: add)
                            .buttonStyle(.filled)
                            .disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 13)
                    if !library.words.isEmpty {
                        FlowLayout(spacing: 8) {
                            ForEach(library.words, id: \.self) { item in
                                HStack(spacing: 0) {
                                    Text(item).font(.app(14, .medium, for: item))
                                    Button { library.words.removeAll { $0 == item } } label: {
                                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 24, height: 24).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain).accessibilityLabel("Remove \(item)")
                                }
                                .foregroundStyle(UI.ink)
                                .padding(.leading, 14).padding(.trailing, 5).frame(height: 32)
                                .background(Capsule().fill(UI.tint))
                            }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 13)
                    }
                }
                let example = "Like “cuber nettys” → Kubernetes. Yapsmith also adds names you fix by hand after dictating."
                if library.words.isEmpty {
                    EmptyMeadow(title: "No words yet", text: example)
                } else {
                    Text(example).font(.app(13)).foregroundStyle(UI.secondary)
                }
            }
            .columnPage()
        }
    }

    private func add() {
        let new = word.trimmingCharacters(in: .whitespaces)
        guard !new.isEmpty, !library.words.contains(new) else { return }
        library.words.insert(new, at: 0)
        word = ""
    }
}
