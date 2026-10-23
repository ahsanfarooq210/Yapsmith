import SwiftUI

struct HistoryView: View {
    @ObservedObject var history: History
    @State private var query = ""
    @State private var filter = HistoryFilter.all
    @State private var app: String?
    @State private var selected: HistoryEntry.ID?
    @State private var confirmClear = false

    var body: some View {
        // Filtered once per render; the list, its rows and the detail pane all read these.
        let shown = filter.apply(history.entries).filter { entry in
            (app == nil || entry.app == app)
                && (query.isEmpty || entry.result.localizedCaseInsensitiveContains(query) || entry.original.localizedCaseInsensitiveContains(query))
        }
        let current = shown.first { $0.id == selected } ?? shown.first
        VStack(alignment: .leading, spacing: 18) {
            PageHeader(title: "History", subtitle: "Your last 500 dictations and rewrites. Kept on this Mac only.") {
                Button("Clear history…", role: .destructive) { confirmClear = true }.disabled(history.entries.isEmpty)
            }
            if history.entries.isEmpty {
                ContentUnavailableView("Nothing yet", systemImage: "clock",
                                       description: Text("Hold fn to dictate, or select text anywhere and press ⌥2."))
                    .frame(maxHeight: .infinity)
            } else {
                toolbar
                Columns(sideWidth: 320, minMain: 280) {
                    list(shown, current: current?.id)
                } side: {
                    if let current { detail(current) }
                }
            }
        }
        .pagePadding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog("Clear all history?", isPresented: $confirmClear) {
            Button("Clear history", role: .destructive) { history.clear() }
        } message: {
            Text("This removes every saved dictation and rewrite from this Mac.")
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(UI.tertiary)
                TextField("Search what you said or wrote", text: $query).textFieldStyle(.plain)
            }
            .padding(.horizontal, 10).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8).strokeBorder(UI.field))
            Picker("Show", selection: $filter) {
                ForEach(HistoryFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Picker("App", selection: $app) {
                Text("All apps").tag(String?.none)
                ForEach(history.apps.map(\.name), id: \.self) { Text($0).tag(String?.some($0)) }
            }
            .labelsHidden().fixedSize()
        }
    }

    private func list(_ shown: [HistoryEntry], current: HistoryEntry.ID?) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(DayGroup.split(shown)) { group in
                    Text(group.title).font(.caption.weight(.medium)).foregroundStyle(UI.tertiary)
                        .padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 2)
                    ForEach(group.entries) { entry in row(entry, isSelected: entry.id == current) }
                }
                if shown.isEmpty { Text("No matches.").foregroundStyle(UI.tertiary).padding(10) }
            }
        }
    }

    private func row(_ entry: HistoryEntry, isSelected: Bool) -> some View {
        Button { selected = entry.id } label: {
            HStack(alignment: .top, spacing: 12) {
                AppIcon(name: entry.app, size: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.result).lineLimit(1).fontWeight(isSelected ? .medium : .regular)
                    Text("\(entry.app) · \(entry.action) · \(entry.date.formatted(date: .omitted, time: .shortened))")
                        .font(.caption).foregroundStyle(UI.tertiary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9).fill(isSelected ? UI.tint : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func detail(_ entry: HistoryEntry) -> some View {
        let parts = WordDiff.diff(entry.original, entry.result)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AppIcon(name: entry.app, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(entry.action) in \(entry.app)").font(.headline)
                    Text(entry.date.formatted(date: .abbreviated, time: .shortened) + (entry.seconds.map { " · \(Int($0.rounded())) s" } ?? ""))
                        .font(.caption).foregroundStyle(UI.tertiary)
                }
            }
            labeled(entry.isVoice ? "What you said" : "Before") {
                Text(entry.original).foregroundStyle(UI.secondary)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(UI.subtle))
            }
            labeled(entry.isVoice ? "What Reword typed" : "After") {
                Group {
                    if ChangeText.mostlySame(parts, entry.original) {
                        Text(ChangeText.marked(parts.filter { $0.change != .removed }))
                    } else {
                        Text(entry.result)
                    }
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(UI.border))
            }
            HStack(spacing: 8) {
                Button { TextBridge.copy(entry.result) } label: { Label("Copy result", systemImage: "doc.on.doc") }
                    .buttonStyle(.borderedProminent).tint(UI.accent)
                Button("Copy original") { TextBridge.copy(entry.original) }
            }
        }
        .textSelection(.enabled)
        .card(padding: 18)
    }

    private func labeled(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(UI.tertiary)
            content()
        }
    }
}

/// The result with what changed marked: cut words struck through, added words highlighted.
struct ChangeText: View {
    let original: String
    let result: String

    var body: some View {
        let parts = WordDiff.diff(original, result)
        if parts.allSatisfy({ $0.change == .same }) {
            Text(result).lineLimit(3) // typed as said: nothing to mark
        } else if Self.mostlySame(parts, original) {
            Text(Self.marked(parts)).lineLimit(4)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(original).strikethrough().foregroundStyle(UI.tertiary).lineLimit(1)
                Text(result).lineLimit(3)
            }
        }
    }

    static func mostlySame(_ parts: [(word: String, change: WordDiff.Change)], _ original: String) -> Bool {
        parts.filter { $0.change == .same }.count * 2 >= original.split(whereSeparator: \.isWhitespace).count
    }

    static func marked(_ parts: [(word: String, change: WordDiff.Change)]) -> AttributedString {
        var text = AttributedString()
        for (index, part) in parts.enumerated() {
            if index > 0 { text += AttributedString(" ") }
            var word = AttributedString(part.word)
            switch part.change {
            case .same: break
            case .removed:
                word.swiftUI.strikethroughStyle = .single
                word.swiftUI.foregroundColor = UI.tertiary
            case .added:
                word.swiftUI.foregroundColor = UI.accentText
                word.swiftUI.backgroundColor = UI.tint
            }
            text += word
        }
        return text
    }
}
