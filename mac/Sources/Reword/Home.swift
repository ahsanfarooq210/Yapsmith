import AppKit
import SwiftUI

struct HistoryEntry: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let action: String
    let app: String
    let original: String
    let result: String
    var kind: String? = nil // "voice" for dictation; nil for rewrites (older entries have none)
    var seconds: Double? = nil
}

/// Rewrites kept on this Mac only, in Application Support.
@MainActor
final class History: ObservableObject {
    static let shared = History()
    @Published private(set) var entries: [HistoryEntry] = []
    private let url: URL

    init(url: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Reword/history.json")) {
        self.url = url
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode([HistoryEntry].self, from: data) {
            entries = saved
        }
    }

    func add(action: String, app: String, original: String, result: String, kind: String? = nil, seconds: Double? = nil) {
        entries.insert(HistoryEntry(date: .now, action: action, app: app, original: original, result: result, kind: kind, seconds: seconds), at: 0)
        entries = Array(entries.prefix(500))
        save()
    }

    func clear() { entries = []; save() }

    var today: Int { entries.filter { Calendar.current.isDateInToday($0.date) }.count }
    var thisWeek: Int { entries.filter { Calendar.current.isDate($0.date, equalTo: .now, toGranularity: .weekOfYear) }.count }
    var words: Int { entries.reduce(0) { $0 + $1.original.split(whereSeparator: \.isWhitespace).count } }
    private var voice: [HistoryEntry] { entries.filter { $0.kind == "voice" } }
    var wordsSpoken: Int { voice.reduce(0) { $0 + $1.original.split(whereSeparator: \.isWhitespace).count } }
    /// Words per minute across all dictations, nil until there is one.
    var wordsPerMinute: Int? {
        let minutes = voice.compactMap(\.seconds).reduce(0, +) / 60
        return minutes > 0 ? Int((Double(wordsSpoken) / minutes).rounded()) : nil
    }
    var topAction: String? {
        Dictionary(grouping: entries, by: \.action).max { $0.value.count < $1.value.count }?.key
    }

    private func save() {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: url, options: .atomic)
    }
}

enum HomeTab: String, CaseIterable, Identifiable {
    case home = "Home", history = "History", dictionary = "Dictionary", snippets = "Snippets", styles = "App styles", settings = "Settings"
    var id: Self { self }
    var symbol: String { ["house", "clock.arrow.circlepath", "character.book.closed", "text.badge.plus", "app.badge", "gearshape"][Self.allCases.firstIndex(of: self)!] }
}

@MainActor
final class Navigation: ObservableObject {
    static let shared = Navigation()
    @Published var tab: HomeTab? = .home
}

struct HomeView: View {
    @ObservedObject var nav: Navigation
    @ObservedObject var history: History
    @ObservedObject var settings: Settings

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(HomeTab.allCases) { tab in
                    Button { nav.tab = tab } label: {
                        Label(tab.rawValue, systemImage: tab.symbol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 7).fill(nav.tab == tab ? Color.accentColor.opacity(0.28) : .clear))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                planCard
            }
            .padding(10)
            .frame(width: 200)
            .background(Color.primary.opacity(0.04).ignoresSafeArea())
            Divider().ignoresSafeArea()
            Group {
                switch nav.tab ?? .home {
                case .home: dashboard
                case .history: historyList
                case .dictionary: DictionaryView(library: .shared)
                case .snippets: SnippetsView(library: .shared)
                case .styles: StylesView(library: .shared)
                case .settings: SettingsView(settings: settings)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 860, minHeight: 600)
    }

    // MARK: Home

    private var dashboard: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(greeting).font(.system(size: 26, weight: .semibold))
                    Text("Hold fn and talk to type anywhere. Select text and press ⌥2 to rewrite it.")
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    stat("Today", "\(history.today)", "rewrites")
                    stat("This week", "\(history.thisWeek)", "rewrites")
                    stat("Words spoken", history.wordsSpoken.formatted(), history.wordsPerMinute.map { "\($0) words a minute" } ?? "hold fn to start")
                    stat("Top action", history.topAction ?? "–", "\(history.entries.count) total")
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Recent").font(.headline)
                        Spacer()
                        if !history.entries.isEmpty { Button("See all") { nav.tab = .history }.buttonStyle(.link) }
                    }
                    if history.entries.isEmpty {
                        emptyState
                    } else {
                        ForEach(history.entries.prefix(5)) { HistoryRow(entry: $0) }
                    }
                }
                hotkeys
            }
            .padding(28)
            .frame(maxWidth: 900, alignment: .leading)
        }
    }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        default: "Good evening"
        }
    }

    private func stat(_ title: String, _ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(size: 24, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 10).fill(.quaternary.opacity(0.5)))
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Rewrite your first message").font(.system(size: 15, weight: .semibold))
            Text("Select some text in Slack, WhatsApp or Mail and press ⌥2. Your rewrites show up here.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [5])))
    }

    private var hotkeys: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hotkeys").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                GridRow { key("⌥2"); Text("Open the palette: actions, tones, languages, 3 versions") }
                GridRow { key("⌥3"); Text("Rephrase the selection in place") }
                GridRow { key("⌥4"); Text("Shorten the selection in place") }
                GridRow { key("⌥5"); Text("Formalize the selection in place") }
                GridRow { key("hold fn"); Text("Dictate: talk, let go, and the cleaned text is typed for you") }
                GridRow { key("fn fn"); Text("Hands-free: double-tap to start, tap fn again to finish") }
                GridRow { key("fn + ⌃"); Text("Voice command: select text and say what to change, or ask a question") }
                GridRow { key("esc"); Text("Cancel while listening") }
                GridRow { key("⌘Z"); Text("Undo a rewrite, in the app you pasted into") }
            }
        }
    }

    private func key(_ text: String) -> some View {
        Text(text).font(.system(size: 12, design: .monospaced))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 5).fill(.quaternary))
    }

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            if settings.hasKey {
                Text("AI").font(.caption.weight(.semibold))
                Text("\(settings.provider.name) · \(settings.activeModel)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
            } else {
                Text("Dictation only").font(.caption.weight(.semibold))
                Text("Add a free AI key to rewrite text.").font(.caption).foregroundStyle(.secondary)
                Button("Add a free key") { nav.tab = .settings }.buttonStyle(.link).font(.caption)
            }
            Text("Version \(Updates.version)").font(.caption2).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.5)))
    }

    // MARK: History

    private var historyList: some View {
        Group {
            if history.entries.isEmpty {
                ContentUnavailableView("No rewrites yet", systemImage: "clock",
                                       description: Text("Select text anywhere and press ⌥2."))
            } else {
                List(history.entries) { HistoryRow(entry: $0) }
            }
        }
        .toolbar {
            Button("Clear history", role: .destructive) { history.clear() }.disabled(history.entries.isEmpty)
        }
    }
}

private struct HistoryRow: View {
    let entry: HistoryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.original).strikethrough().foregroundStyle(.secondary).lineLimit(1)
            Text(entry.result).lineLimit(3)
            Text("\(entry.app) · \(entry.action) · \(entry.date.formatted(.relative(presentation: .named)))")
                .font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contextMenu {
            Button("Copy result") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(entry.result, forType: .string)
            }
        }
    }
}
