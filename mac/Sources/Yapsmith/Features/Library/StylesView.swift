import SwiftUI

struct StylesView: View {
    @ObservedObject var library: Library
    @ObservedObject var history: History
    @State private var app = ""

    private let columns = [GridItem(.adaptive(minimum: 380), spacing: 16, alignment: .top)]

    var body: some View {
        let apps = history.apps
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PageHeader(title: "App styles", subtitle: "When you dictate, Yapsmith checks which app you're in and writes in that app's tone and language.")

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
            .columnPage()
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
                    Text("You've used Yapsmith in").font(.callout).foregroundStyle(UI.secondary).frame(height: 28)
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
