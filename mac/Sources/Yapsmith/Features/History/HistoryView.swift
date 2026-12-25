import SwiftUI

struct HistoryView: View {
    @ObservedObject var history: History
    @State private var query = ""
    @State private var filter = HistoryFilter.all
    @State private var app: String?
    @ObservedObject var nav = Navigation.shared
    @State private var confirmClear = false
    @FocusState private var searching: Bool

    var body: some View {
        // Filtered once per render; the list, its rows and the detail pane all read these.
        let shown = filter.apply(history.entries).filter { entry in
            (app == nil || entry.app == app)
                && (query.isEmpty || entry.result.localizedCaseInsensitiveContains(query) || entry.original.localizedCaseInsensitiveContains(query))
        }
        let current = shown.first { $0.id == nav.historyEntry } ?? shown.first
        VStack(alignment: .leading, spacing: 26) {
            PageHeader(title: "History", subtitle: "Your last 500 dictations and rewrites. Kept on this Mac only.") {
                if !history.entries.isEmpty {
                    Button(role: .destructive) { confirmClear = true } label: {
                        Text("Clear history…").font(.app(13, .semibold)).foregroundStyle(UI.secondary).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if history.entries.isEmpty {
                EmptyMeadow(title: "Nothing yet",
                            text: "To dictate, \(Settings.shared.dictationHint). Or select text anywhere and press \(Hotkeys.shortcut("palette").label).")
            } else {
                toolbar
                Columns(sideWidth: 322, minMain: 230) {
                    list(shown, current: current?.id)
                } side: {
                    if let current { ScrollView { detail(current) } } // long dictations scroll instead of cutting off
                }
            }
        }
        .padding(.horizontal, 48).padding(.top, 40).padding(.bottom, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog("Clear all history?", isPresented: $confirmClear) {
            Button("Clear history", role: .destructive) { history.clear() }
        } message: {
            Text("This removes every saved dictation and rewrite from this Mac.")
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(UI.secondary).accessibilityHidden(true)
                TextField("Search what you said or wrote", text: $query, prompt: .placeholder("Search what you said or wrote"))
                    .textFieldStyle(.plain).font(.app(13, for: query)).focused($searching)
            }
            .padding(.horizontal, 12).frame(height: 32)
            .pill(UI.subtle, border: searching ? UI.accent : UI.border)
            .contentShape(Capsule())
            .onTapGesture { searching = true }
            ForEach(HistoryFilter.allCases, id: \.self) { option in
                Chip(title: option.rawValue, selected: filter == option, tab: true) { filter = option }
            }
            Menu {
                Picker("App", selection: $app) {
                    Text("All apps").tag(String?.none)
                    ForEach(history.apps.map(\.name), id: \.self) { Text($0).tag(String?.some($0)) }
                }
                .pickerStyle(.inline).labelsHidden()
            } label: {
                HStack(spacing: 5) {
                    Text(app ?? "All apps").font(.app(13, .semibold)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(UI.ink)
                .padding(.leading, 8).padding(.trailing, 4).frame(height: 32).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("App").accessibilityValue(app ?? "All apps")
        }
    }

    private func list(_ shown: [HistoryEntry], current: HistoryEntry.ID?) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                let groups = DayGroup.split(shown)
                ForEach(groups) { group in
                    Text(group.title).font(.app(12, .semibold)).foregroundStyle(UI.secondary)
                        .padding(.horizontal, 10).padding(.top, group.id == groups.first?.id ? 0 : 16).padding(.bottom, 4)
                    ForEach(group.entries) { entry in row(entry, isSelected: entry.id == current) }
                }
                if shown.isEmpty { Text("No matches.").font(.app(14)).foregroundStyle(UI.secondary).padding(10) }
            }
        }
    }

    private func row(_ entry: HistoryEntry, isSelected: Bool) -> some View {
        Button { nav.historyEntry = entry.id } label: {
            HistoryLine(entry: entry, when: entry.date.formatted(date: .omitted, time: .shortened), selected: isSelected)
                .padding(.horizontal, 10).frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? UI.tint : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func detail(_ entry: HistoryEntry) -> some View {
        let parts = WordDiff.diff(entry.original, entry.result)
        let similar = ChangeText.mostlySame(parts, entry.original)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AppIcon(name: entry.app, size: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(entry.action) in \(entry.app)").font(.app(15, .bold))
                    Text(entry.date.formatted(date: .abbreviated, time: .shortened) + (entry.seconds.map { " · \(Int($0.rounded())) s" } ?? ""))
                        .font(.app(12)).foregroundStyle(UI.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                label(entry.isVoice ? "What you said" : "Before")
                Text(similar ? ChangeText.marked(entry.original, parts, as: .removed) : AttributedString(entry.original))
                    .font(.app(14.5, for: entry.original)).lineSpacing(3)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .bubble(UI.subtle, border: UI.border, radius: 18)
                    .padding(.trailing, 24)
            }
            VStack(alignment: .trailing, spacing: 6) {
                label(entry.isVoice ? "What Yapsmith typed" : "After")
                Text(similar ? ChangeText.marked(entry.result, parts, as: .added) : AttributedString(entry.result))
                    .font(.app(14.5, .semibold, for: entry.result)).lineSpacing(3)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .bubble(UI.tint, radius: 18, tail: .trailing)
                    .padding(.leading, 24)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            HStack(spacing: 8) {
                Button { TextBridge.copy(entry.original) } label: {
                    Text("Copy original").font(.app(13, .semibold)).foregroundStyle(UI.ink)
                        .padding(.horizontal, 12).frame(height: 34).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button { TextBridge.copy(entry.result) } label: { Label("Copy result", systemImage: "doc.on.doc") }
                    .buttonStyle(CapsuleButton(height: 34))
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .textSelection(.enabled)
    }

    private func label(_ title: String) -> some View {
        Text(title).font(.app(12, .semibold)).foregroundStyle(UI.secondary)
    }
}

/// What changed, marked in both bubbles: cut words struck through in the original, new words green in the result.
enum ChangeText {
    static func mostlySame(_ parts: [(word: String, change: WordDiff.Change)], _ original: String) -> Bool {
        parts.filter { $0.change == .same }.count * 2 >= original.split(whereSeparator: \.isWhitespace).count
    }

    /// `text` with its own spacing and line breaks: the original for `.removed`, the result for `.added`.
    static func marked(_ text: String, _ parts: [(word: String, change: WordDiff.Change)], as change: WordDiff.Change) -> AttributedString {
        // The parts that are in this text, one for each of its words.
        let changes = parts.map(\.change).filter { $0 == .same || $0 == change }
        var marked = AttributedString()
        var end = text.startIndex
        for (word, wordChange) in zip(text.split(whereSeparator: \.isWhitespace), changes) {
            marked += AttributedString(text[end..<word.startIndex])
            var piece = AttributedString(word)
            if wordChange == .removed {
                piece.swiftUI.strikethroughStyle = .single
                piece.swiftUI.foregroundColor = UI.secondary
            } else if wordChange == .added {
                piece.swiftUI.foregroundColor = UI.accentText
            }
            marked += piece
            end = word.endIndex
        }
        return marked + AttributedString(text[end...])
    }
}
