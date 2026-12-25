import SwiftUI

struct StylesView: View {
    @ObservedObject var library: Library
    @ObservedObject var history: History
    @State private var app = ""

    var body: some View {
        let apps = history.apps
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                PageHeader(title: "App styles", subtitle: "When you dictate, Yapsmith checks which app you're in and writes in that app's tone and language.")

                HStack(spacing: 10) {
                    Image(systemName: "mic").font(.system(size: 14, weight: .semibold)).foregroundStyle(UI.accentText).accessibilityHidden(true)
                    Text("Examples use one sentence: \(Text("“um so tell them the meeting is moved to 3 tomorrow”").font(.app(14, .semibold)).foregroundStyle(UI.ink))")
                        .font(.app(14)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 14) {
                    ForEach($library.styles) { $style in
                        card($style, uses: apps.first { $0.name.caseInsensitiveCompare(Library.appName(style.app)) == .orderedSame }?.count ?? 0)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Everywhere else").font(.app(15, .bold))
                        Text("Apps without a style get your words as spoken, cleaned of “um”s and take-backs, in the language you spoke.")
                            .font(.app(13)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    .dashedCard()

                    addCard(apps)
                }
            }
            .columnPage()
        }
    }

    private func card(_ style: Binding<AppStyle>, uses: Int) -> some View {
        let example = StyleExample.text(style.wrappedValue.tone, style.wrappedValue.script)
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                AppIcon(name: style.wrappedValue.app, size: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(style.wrappedValue.app).font(.app(15, .bold, for: style.wrappedValue.app))
                    Text(uses == 0 ? "Not used yet" : uses == 1 ? "Used once" : "Used \(uses) times").font(.app(12)).foregroundStyle(UI.secondary)
                }
                Spacer()
                IconButton("trash", "Remove \(style.wrappedValue.app)") { library.styles.removeAll { $0.id == style.wrappedValue.id } }
            }
            chooser("Tone", Tone.allCases, style.tone)
            chooser("Write in", Script.allCases, style.script)
            choices("Changes") {
                Chip(title: "As in Settings", selected: style.wrappedValue.level == nil) { style.wrappedValue.level = nil }
                ForEach(CleanupLevel.allCases, id: \.self) { level in
                    Chip(title: level.rawValue, selected: style.wrappedValue.level == level) { style.wrappedValue.level = level }
                }
            }
            Text(example).font(.app(14, .medium, for: example)).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 15).padding(.vertical, 9)
                .bubble(UI.tint)
                .accessibilityLabel("Example: \(example)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 16)
        .card()
    }

    private func chooser<Option: RawRepresentable & Hashable>(_ title: String, _ options: [Option], _ value: Binding<Option>) -> some View
        where Option.RawValue == String {
        choices(title) {
            ForEach(options, id: \.self) { option in
                Chip(title: option.rawValue, selected: value.wrappedValue == option) { value.wrappedValue = option }
            }
        }
    }

    /// A row of chips after its name.
    private func choices(_ title: String, @ViewBuilder _ chips: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.app(13)).foregroundStyle(UI.secondary).frame(width: 62, alignment: .leading)
            FlowLayout(spacing: 6) { chips() }
        }
    }

    private func addCard(_ apps: [(name: String, count: Int)]) -> some View {
        let styled = Set(library.styles.map { Library.appName($0.app).lowercased() })
        let suggestions = apps.map(\.name).filter { !styled.contains($0.lowercased()) && $0 != "Unknown app" }.prefix(3)
        return VStack(alignment: .leading, spacing: 11) {
            Text("Add an app").font(.app(15, .bold))
            HStack(spacing: 8) {
                TextField("App name", text: $app, prompt: .placeholder("App name, like Notes"))
                    .font(.app(13.5, for: app)).onSubmit { add(app) }.fieldBox()
                Button("Add") { add(app) }.buttonStyle(.filled)
                    .disabled(app.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !suggestions.isEmpty {
                FlowLayout(spacing: 6) {
                    Text("You've used Yapsmith in").font(.app(13)).foregroundStyle(UI.secondary).frame(height: 30)
                    ForEach(suggestions, id: \.self) { name in
                        Button { add(name) } label: {
                            HStack(spacing: 6) {
                                AppIcon(name: name, size: 16)
                                Text(name).font(.app(13, .medium, for: name)).foregroundStyle(UI.ink)
                            }
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(Capsule().strokeBorder(UI.border))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add \(name)")
                    }
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .card()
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
