import SwiftUI

struct DictionaryView: View {
    @ObservedObject var library: Library
    @State private var word = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "Dictionary", subtitle: "Names and words Yapsmith should always hear and spell right.")
                RowGroup {
                    HStack(spacing: 8) {
                        TextField("Add a word", text: $word, prompt: Text("Add a word, like Kubernetes"))
                            .textFieldStyle(.roundedBorder).onSubmit(add)
                        Button("Add", action: add)
                            .buttonStyle(.borderedProminent).tint(UI.accent)
                            .disabled(word.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    if library.words.isEmpty {
                        Text("No words yet.").foregroundStyle(UI.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 18).padding(.vertical, 14)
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
                        .padding(.horizontal, 18).padding(.vertical, 14)
                    }
                }
                Text("Like “cuber nettys” → Kubernetes. Yapsmith also adds names you fix by hand after dictating.")
                    .font(.callout).foregroundStyle(UI.secondary)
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
