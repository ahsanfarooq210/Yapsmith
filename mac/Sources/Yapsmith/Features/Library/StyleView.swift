import SwiftUI

/// How each app gets your words: tone, language and how much to change, next to an example. Everywhere holds the rest.
struct StyleView: View {
    @ObservedObject var library: Library
    @ObservedObject var history: History
    @ObservedObject var settings: Settings
    @ObservedObject var nav: Navigation
    @State private var adding = false
    @State private var newApp = ""

    var body: some View {
        SplitPage {
            ScrollView { list.padding(.horizontal, 14).padding(.vertical, 16) }
        } main: {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let index = library.styles.firstIndex(where: { $0.id == nav.styledApp }) { app(index) } else { everywhere }
                }
                .pageColumn()
            }
            .id(nav.styledApp) // each app's page starts at its top
        }
    }

    // MARK: Apps

    private var list: some View {
        VStack(alignment: .leading, spacing: 2) {
            row("Everywhere", settings.cleanUpVoice ? settings.cleanupLevel.rawValue : "Cleanup off", id: nil) { Logo(size: 26) }
            HStack {
                Text("Apps").font(.app(12.5, .medium)).foregroundStyle(UI.secondary).accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton("plus", "Add an app", size: 26) { adding = true }
                    .popover(isPresented: $adding, arrowEdge: .trailing) { addCard }
            }
            .padding(.leading, 8).padding(.top, 10)
            ForEach(library.styles) { style in
                let outcome = library.outcome(in: style.app)
                row(style.app, AppStyle.summary(outcome.tone, outcome.script), id: style.id) { AppIcon(name: style.app, size: 26) }
            }
        }
    }

    private func row(_ name: String, _ detail: String, id: AppStyle.ID?, @ViewBuilder icon: () -> some View) -> some View {
        let selected = nav.styledApp == id || id == nil && !library.styles.contains { $0.id == nav.styledApp }
        return Button { nav.styledApp = id } label: {
            HStack(spacing: 10) {
                icon()
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(.app(13.5, .medium, for: name))
                    Text(detail).font(.app(12)).foregroundStyle(UI.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 46)
            .background(RoundedRectangle(cornerRadius: 8).fill(selected ? UI.select : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var addCard: some View {
        let used = history.apps.filter { library.style(for: $0.name) == nil && !["Unknown app", "Yapsmith", "Finder"].contains($0.name) }.prefix(6)
        return VStack(alignment: .leading, spacing: 2) {
            if !used.isEmpty {
                Text("Apps you’ve talked in").font(.app(12.5)).foregroundStyle(UI.secondary).padding(.horizontal, 8).padding(.bottom, 4)
                ForEach(used, id: \.name) { app in
                    Button { add(app.name) } label: {
                        HStack(spacing: 10) {
                            AppIcon(name: app.name, size: 20)
                            Text(app.name).font(.app(13.5, .medium, for: app.name)).lineLimit(1)
                            Spacer()
                            Text(times(app.count)).font(.app(12)).foregroundStyle(UI.secondary)
                        }
                        .padding(.horizontal, 8).frame(height: 34).contentShape(Rectangle())
                    }
                    .buttonStyle(MenuRowStyle())
                    .accessibilityLabel("Add \(app.name)")
                }
                Spacer().frame(height: 6)
            }
            HStack(spacing: 6) {
                TextField("App name", text: $newApp, prompt: .placeholder(used.isEmpty ? "Type an app’s name" : "Or type an app’s name"))
                    .font(.app(13.5, for: newApp)).onSubmit { add(newApp) }.fieldBox()
                Button("Add") { add(newApp) }.buttonStyle(.outlined).disabled(newApp.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(10).frame(width: 280)
        .foregroundStyle(UI.ink).presentationBackground(UI.surface)
    }

    private func add(_ name: String) {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let style = library.style(for: name) ?? AppStyle(app: name, tone: .asSpoken, script: .auto)
        if library.style(for: name) == nil { library.styles.append(style) }
        nav.styledApp = style.id
        newApp = ""
        adding = false
    }

    private func times(_ count: Int) -> String { count == 1 ? "once" : "\(count) times" }

    // MARK: One app

    @ViewBuilder private func app(_ index: Int) -> some View {
        let style = library.styles[index], uses = history.apps.first { $0.name.caseInsensitiveCompare(Library.appName(style.app)) == .orderedSame }?.count ?? 0
        PageHeader(title: style.app) {
            Text(uses == 0 ? "Not used yet" : "Used \(times(uses))")
        } trailing: {
            Button { library.styles.removeAll { $0.id == style.id }; nav.styledApp = nil } label: { Label("Remove", systemImage: "trash") }
                .buttonStyle(.quiet).accessibilityLabel("Remove \(style.app)")
        }
        notice
        example("\(style.app) gets", library.outcome(in: style.app))
        VStack(alignment: .leading, spacing: 20) {
            setting("Tone") { Segments(title: "Tone", options: Tone.allCases.map { ($0, $0.rawValue) }, selection: $library.styles[index].tone, fill: true) }
            setting("Write in") {
                Segments(title: "Write in", options: Script.allCases.map { ($0, $0.rawValue) }, selection: $library.styles[index].script, fill: true)
                    .opacity(settings.writeIn == nil ? 1 : 0.5)
            }
            setting("How much to change", (style.level ?? settings.cleanupLevel).detail) {
                Segments(title: "How much to change", options: [(CleanupLevel?.none, "Same as everywhere")] + CleanupLevel.allCases.map { ($0, $0.rawValue) },
                         selection: $library.styles[index].level, fill: true)
            }
        }
        .padding(.top, 4)
    }

    /// Why this app's own tone or language isn't what it gets right now.
    @ViewBuilder private var notice: some View {
        if !settings.cleanUpVoice {
            Notice(symbol: "sparkles", text: "AI cleanup is off, so every app gets your words as spoken.", button: "Turn it on") { settings.cleanUpVoice = true }
        } else if settings.offlineMode {
            Notice(symbol: "wifi.slash", text: "You’re working offline. Apple’s model restyles some English dictations; the rest are typed as spoken.", button: "AI settings") { Navigation.openSettings(.ai) }
        } else if !settings.hasKey {
            Notice(symbol: "sparkles", text: "Tone and language need a free AI key. Until then, apps mostly get your words as spoken.", button: "Add a key") { Navigation.openSettings(.ai) }
        } else if let script = settings.writeIn {
            Notice(symbol: "globe", text: script == .auto ? "Every app is writing in the language you speak right now." : "Every app is writing in \(script.rawValue) right now.",
                   button: "Use each app’s own") { settings.writeIn = nil }
        }
    }

    // MARK: Everywhere

    @ViewBuilder private var everywhere: some View {
        let outcome = library.outcome(in: "") // no app is called that, so this is what an app without a style gets
        PageHeader(title: "Everywhere") {
            Text("These apply in every app. Apps not in the list get your words as spoken.")
        } trailing: {}
        if settings.cleanUpVoice, settings.offlineMode || !settings.hasKey { notice }
        example("Any app gets", outcome)
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Clean up with AI").font(.app(13, .medium))
                    Text("Removes “um”s, fixes take-backs, adds punctuation.").font(.app(12.5)).foregroundStyle(UI.secondary)
                }
                Spacer()
                Toggle("Clean up with AI", isOn: $settings.cleanUpVoice).toggleStyle(.app).labelsHidden()
            }
            setting("How much to change", settings.cleanupLevel.detail) {
                Segments(title: "How much to change", options: CleanupLevel.allCases.map { ($0, $0.rawValue) }, selection: $settings.cleanupLevel, fill: true)
            }
            .opacity(settings.cleanUpVoice ? 1 : 0.5)
            setting("Write in", "Press \(Hotkeys.shortcut("writeIn").label) anywhere to switch. It wins over the language set for each app.") {
                Segments(title: "Write in", options: Settings.writeInChoices.map { ($0, Settings.writeInTitle($0)) }, selection: $settings.writeIn, fill: true)
            }
            setting("Notes on your style", "Followed in every rewrite.") {
                TextField("Notes on your style", text: $settings.toneNotes,
                          prompt: .placeholder("Warm but to the point. Short sentences. Keep my emojis."), axis: .vertical)
                    .font(.app(13.5, for: settings.toneNotes)).lineLimit(2...6).fieldBox()
            }
        }
        .padding(.top, 4)
    }

    // MARK: Pieces

    private func setting(_ title: String, _ help: String? = nil, @ViewBuilder control: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.app(13, .medium))
            control()
            if let help { Text(help).font(.app(12.5)).foregroundStyle(UI.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func example(_ title: String, _ outcome: (tone: Tone, script: Script)) -> some View {
        let result = StyleExample.text(outcome.tone, outcome.script)
        return HStack(spacing: 0) {
            half("You say", "um so tell them the meeting is moved to 3 tomorrow", .regular, UI.secondary)
            half(title, result, .medium, UI.ink).background(UI.tint)
        }
        .fixedSize(horizontal: false, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(UI.border))
        .accessibilityElement(children: .combine)
    }

    private func half(_ title: String, _ text: String, _ weight: AppFont.Weight, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.app(12, .medium)).foregroundStyle(UI.secondary)
            Text(text).font(.app(15, weight, for: text)).lineSpacing(3).foregroundStyle(color).reading(text)
                .frame(minHeight: 46, alignment: .top)
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// Highlights a row under the pointer, like a menu.
struct MenuRowStyle: ButtonStyle {
    var selected = false

    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration, selected: selected) }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        let selected: Bool
        @State private var hovering = false

        var body: some View {
            configuration.label
                .background(RoundedRectangle(cornerRadius: 7).fill(selected || configuration.isPressed ? UI.select : hovering ? UI.control : .clear))
                .onHover { hovering = $0 }
        }
    }
}

/// What Style shows for its example sentence under each tone and script. Illustrations, not AI output.
enum StyleExample {
    static func text(_ tone: Tone, _ script: Script) -> String {
        switch (script, tone) {
        case (.auto, .asSpoken), (.english, .asSpoken): "Tell them the meeting is moved to 3 tomorrow."
        case (.auto, .casual), (.english, .casual): "Heads up, the meeting’s moved to 3 tomorrow."
        case (.auto, .professional), (.english, .professional): "Please let them know the meeting has moved to 3 p.m. tomorrow."
        case (.auto, .formal), (.english, .formal): "Kindly inform them that tomorrow’s meeting has been rescheduled to 3 p.m."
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
