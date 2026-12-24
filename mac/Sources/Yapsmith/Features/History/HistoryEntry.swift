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
