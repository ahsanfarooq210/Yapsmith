import Combine
import Foundation

struct HistoryEntry: Codable, Identifiable {
    var id = UUID()
    let date: Date
    let action: String
    let app: String
    let original: String
    let result: String
    var kind: String? = nil // "voice" for dictation; nil for rewrites (older entries have none)
    var seconds: Double? = nil

    /// Dictation rather than a rewrite.
    var isVoice: Bool { kind == "voice" }

    /// "Slack · Dictation · 9 s · 2 min ago"
    var meta: String {
        let length = seconds.map { " · \(Int($0.rounded())) s" } ?? ""
        return "\(app) · \(action)\(length) · \(date.formatted(.relative(presentation: .named)))"
    }
}

/// Rewrites kept on this Mac only, in Application Support.
@MainActor
final class History: ObservableObject {
    static let shared = History()
    nonisolated static let defaultURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Yapsmith/history.json")
    @Published private(set) var entries: [HistoryEntry] = []
    private let url: URL
    private var canSave = true // false while an unreadable file is still in the way: saving would erase it

    init(url: URL = History.defaultURL) {
        self.url = url
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            entries = try JSONDecoder().decode([HistoryEntry].self, from: Data(contentsOf: url))
        } catch {
            setAside(error)
        }
    }

    private var asidePrefix: String { url.deletingPathExtension().lastPathComponent + "-unreadable-" }

    /// Keeps a history file that can't be read, under another name, so the next save doesn't replace it.
    private func setAside(_ reason: Error) {
        let kept = url.deletingLastPathComponent().appendingPathComponent("\(asidePrefix)\(UUID()).json")
        do {
            try FileManager.default.moveItem(at: url, to: kept)
            Log.add("History couldn't be read, kept as \(kept.lastPathComponent): \(reason)")
        } catch {
            canSave = false
            Log.add("History couldn't be read or moved, so new entries aren't saved: \(reason); \(error)")
        }
    }

    func add(action: String, app: String, original: String, result: String, kind: String? = nil, seconds: Double? = nil) {
        // Loaded first: its first run counts what History has, which mustn't include this entry yet. Tests use their own History.
        let rewards = url == Self.defaultURL ? Rewards.shared : nil
        entries.insert(HistoryEntry(date: .now, action: action, app: app, original: original, result: result, kind: kind, seconds: seconds), at: 0)
        entries = Array(entries.prefix(500))
        save()
        rewards?.record(entries[0])
    }

    /// Everything goes, including files set aside as unreadable: they hold the user's words too.
    func clear() {
        let folder = url.deletingLastPathComponent()
        for file in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where file.hasPrefix(asidePrefix) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(file))
        }
        entries = []
        canSave = true
        save()
    }

    var today: Int { entries.filter { Calendar.current.isDateInToday($0.date) }.count }
    var thisWeek: Int { entries.filter { Calendar.current.isDate($0.date, equalTo: .now, toGranularity: .weekOfYear) }.count }
    var words: Int { entries.reduce(0) { $0 + $1.original.split(whereSeparator: \.isWhitespace).count } }
    private var voice: [HistoryEntry] { entries.filter(\.isVoice) }
    var wordsSpoken: Int { voice.reduce(0) { $0 + $1.original.split(whereSeparator: \.isWhitespace).count } }
    /// Words per minute across all dictations, nil until there is one.
    var wordsPerMinute: Int? {
        let minutes = voice.compactMap(\.seconds).reduce(0, +) / 60
        return minutes > 0 ? Int((Double(wordsSpoken) / minutes).rounded()) : nil
    }
    /// Time dictating saved over typing the same words at 40 a minute, a typical typing speed.
    var timeSaved: TimeInterval { Self.timeSaved(words: wordsSpoken, speaking: voice.compactMap(\.seconds).reduce(0, +)) }
    nonisolated static func timeSaved(words: Int, speaking seconds: TimeInterval) -> TimeInterval {
        max(0, Double(words) / 40 * 60 - seconds)
    }

    /// "12s", "4 min", "1 hr, 5 min": a duration short enough for the pill and notifications.
    nonisolated static func short(_ seconds: TimeInterval) -> String {
        seconds < 60 ? "\(Int(seconds))s" : Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    /// One line about a week: "2 hr, 10 min saved · 4,300 words · mostly in Slack". nil for a week without use.
    nonisolated static func recap(_ entries: [HistoryEntry]) -> String? {
        guard !entries.isEmpty else { return nil }
        let voice = entries.filter(\.isVoice)
        let words = voice.reduce(0) { $0 + $1.original.split(whereSeparator: \.isWhitespace).count }
        let saved = timeSaved(words: words, speaking: voice.compactMap(\.seconds).reduce(0, +))
        let top = Dictionary(grouping: entries, by: \.app).max { $0.value.count < $1.value.count }?.key
        var parts = words > 0 ? ["\(short(saved)) saved", "\(words.formatted()) words"] : ["\(entries.count) rewrites"]
        if let top, top != "Unknown app" { parts.append("mostly in \(top)") }
        return parts.joined(separator: " · ")
    }

    /// Last week's line, Monday to Sunday (or the locale's week).
    var lastWeekRecap: String? {
        let calendar = Calendar.current
        guard let lastWeek = calendar.date(byAdding: .weekOfYear, value: -1, to: .now),
              let week = calendar.dateInterval(of: .weekOfYear, for: lastWeek) else { return nil }
        return Self.recap(entries.filter { week.contains($0.date) })
    }

    /// Days in a row with a dictation or rewrite, counting back from today (or yesterday, so it survives the morning).
    var streak: Int { Self.streak(Set(entries.map { Calendar.current.startOfDay(for: $0.date) }), today: .now) }
    nonisolated static func streak(_ days: Set<Date>, today: Date) -> Int {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: today)
        if !days.contains(day) { day = calendar.date(byAdding: .day, value: -1, to: day)! }
        var count = 0
        while days.contains(day) {
            count += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return count
    }

    var topAction: String? {
        Dictionary(grouping: entries, by: \.action).max { $0.value.count < $1.value.count }?.key
    }
    /// Apps by how often they show up, most used first.
    var apps: [(name: String, count: Int)] {
        Dictionary(grouping: entries) { $0.app.lowercased() }.values
            .map { (name: $0[0].app, count: $0.count) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
    }

    private func save() {
        guard canSave else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: url, options: .atomic)
    }
}

enum HistoryFilter: String, CaseIterable {
    case all = "All", voice = "Dictation", rewrites = "Rewrites"

    func apply(_ entries: [HistoryEntry]) -> [HistoryEntry] {
        switch self {
        case .all: entries
        case .voice: entries.filter(\.isVoice)
        case .rewrites: entries.filter { !$0.isVoice }
        }
    }
}

/// Entries split by day: "Today", "Yesterday", then dates.
struct DayGroup: Identifiable {
    let title: String
    var entries: [HistoryEntry]
    var id: String { title }

    static func split(_ entries: [HistoryEntry]) -> [DayGroup] {
        var groups: [DayGroup] = []
        for entry in entries {
            let calendar = Calendar.current
            let title = calendar.isDateInToday(entry.date) ? "Today"
                : calendar.isDateInYesterday(entry.date) ? "Yesterday"
                : entry.date.formatted(.dateTime.weekday(.wide).day().month(.wide))
            if groups.last?.title == title { groups[groups.count - 1].entries.append(entry) } else { groups.append(DayGroup(title: title, entries: [entry])) }
        }
        return groups
    }
}

/// Word-level changes between what was said and what was typed. Case and punctuation don't count as changes.
enum WordDiff {
    enum Change { case same, removed, added }

    /// `exact`: case counts too, so "iphone" → "iPhone" shows as a change (dictionary learning). Punctuation never does.
    static func diff(_ old: String, _ new: String, exact: Bool = false) -> [(word: String, change: Change)] {
        let a = old.split(whereSeparator: \.isWhitespace).map(String.init)
        let b = new.split(whereSeparator: \.isWhitespace).map(String.init)
        let key = { (word: String) in (exact ? word : word.lowercased()).filter { $0.isLetter || $0.isNumber } }
        let ka = a.map(key), kb = b.map(key)
        // Longest common subsequence, filled from the end so the walk below can go forwards.
        var common = Array(repeating: Array(repeating: 0, count: kb.count + 1), count: ka.count + 1)
        for i in ka.indices.reversed() {
            for j in kb.indices.reversed() {
                common[i][j] = ka[i] == kb[j] ? common[i + 1][j + 1] + 1 : max(common[i + 1][j], common[i][j + 1])
            }
        }
        var parts: [(word: String, change: Change)] = []
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, j < b.count, ka[i] == kb[j] {
                parts.append((b[j], .same)); i += 1; j += 1
            } else if i < a.count, j == b.count || common[i + 1][j] >= common[i][j + 1] {
                parts.append((a[i], .removed)); i += 1 // removed before added reads as "~~Ali~~ Sara"
            } else {
                parts.append((b[j], .added)); j += 1
            }
        }
        return parts
    }
}
