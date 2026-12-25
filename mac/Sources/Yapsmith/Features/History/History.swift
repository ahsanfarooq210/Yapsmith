import Combine
import Foundation

/// Rewrites kept on this Mac only, in Application Support.
@MainActor
final class History: ObservableObject {
    static let shared = Demo.isOn ? History(sample: Demo.entries) : History()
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

    /// Made-up entries, saved to a throwaway file.
    private convenience init(sample: [HistoryEntry]) {
        self.init(url: FileManager.default.temporaryDirectory.appendingPathComponent("yapsmith-sample-\(UUID())/history.json"))
        entries = sample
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
        entries.insert(HistoryEntry(date: .now, action: action, app: app, original: original, result: result, kind: kind, seconds: seconds), at: 0)
        entries = Array(entries.prefix(500))
        save()
    }

    func remove(_ id: HistoryEntry.ID) {
        entries.removeAll { $0.id == id }
        save()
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
