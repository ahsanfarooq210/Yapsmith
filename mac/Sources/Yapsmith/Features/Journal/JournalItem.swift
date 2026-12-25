import Foundation

/// One line of the Journal: a dictation, a rewrite or a note.
struct JournalItem: Identifiable {
    let id: UUID
    let date: Date
    let app: String
    let text: String
    var entry: HistoryEntry? // nil for a note that was typed, or whose history was cleared
    var note: Note?

    /// "WhatsApp", "Formalize in Mail", "Note in Slack"
    var label: String {
        guard note == nil else { return typed ? "Note you typed" : "Note in \(app)" }
        return entry?.isVoice == false ? "\(entry?.action ?? "Rewrite") in \(app)" : app
    }

    /// The label once it's open, with room to say more.
    var detail: String {
        guard let entry, entry.isVoice else { return label }
        return (note == nil ? "Said in \(app)" : label) + (entry.seconds.map { ", \(Int($0.rounded())) seconds" } ?? "")
    }

    private var typed: Bool { app == "Yapsmith" && entry == nil }

    /// History and notes together, newest first. A dictation with no text box is saved as both: it shows once, as the
    /// note, with what was said from History. They're saved in the same moment, so app, text and time tell a pair.
    static func merge(_ entries: [HistoryEntry], _ notes: [Note]) -> [JournalItem] {
        var spoken = Dictionary(grouping: entries.filter(\.isVoice)) { [$0.app, $0.result] }
        var paired: Set<UUID> = []
        let kept = notes.map { note in
            let pair = spoken[[note.app, note.text]]?.firstIndex { abs($0.date.timeIntervalSince(note.date)) < 5 }
                .flatMap { spoken[[note.app, note.text]]?.remove(at: $0) }
            if let pair { paired.insert(pair.id) }
            return JournalItem(id: note.id, date: note.date, app: note.app, text: note.text, entry: pair, note: note)
        }
        let rest = entries.filter { !paired.contains($0.id) }
            .map { JournalItem(id: $0.id, date: $0.date, app: $0.app, text: $0.result, entry: $0) }
        return (kept + rest).sorted { $0.date > $1.date }
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || text.localizedCaseInsensitiveContains(query) || entry?.original.localizedCaseInsensitiveContains(query) == true
    }
}

enum JournalFilter: String, CaseIterable {
    case all = "All", dictations = "Dictations", rewrites = "Rewrites", notes = "Notes"

    /// A spoken note is a dictation too.
    func shows(_ item: JournalItem) -> Bool {
        switch self {
        case .all: true
        case .dictations: item.entry?.isVoice == true
        case .rewrites: item.entry?.isVoice == false
        case .notes: item.note != nil
        }
    }
}

/// A month laid out in weeks, starting on the weekday this Mac's calendar starts on.
struct Month {
    let first: Date
    /// One per cell: nil before the 1st, then each day.
    let cells: [Date?]

    init(_ date: Date, calendar: Calendar = .current) {
        let first = calendar.dateInterval(of: .month, for: date)?.start ?? date
        let blanks = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let days = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        self.first = first
        cells = Array(repeating: nil, count: blanks) + (0..<days).map { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    /// "M", "T", "W"…, from the first day of the week.
    static func weekdays(_ calendar: Calendar = .current) -> [String] {
        let names = calendar.veryShortStandaloneWeekdaySymbols, start = calendar.firstWeekday - 1
        return Array(names[start...] + names[..<start])
    }
}
