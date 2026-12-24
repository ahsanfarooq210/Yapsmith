import AppKit
import SwiftUI

/// A one-time badge, like Apple Fitness's milestones: earned once, kept for good.
struct Badge: Identifiable {
    enum Kind { case milestone, time, streak }
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let kind: Kind
    let goal: Double

    var tint: Color {
        switch kind {
        case .milestone: UI.medalWords
        case .time: UI.medalTime
        case .streak: UI.medalStreak
        }
    }
}

/// A repeatable award, earned again each week, month or quarter.
enum Award: String, CaseIterable {
    case perfectWeek, bestWeek, monthChallenge, quarter

    var title: String {
        switch self {
        case .perfectWeek: "Perfect week"
        case .bestWeek: "Best week ever"
        case .monthChallenge: "Monthly challenge"
        case .quarter: "Quarter regular"
        }
    }
    var symbol: String {
        switch self {
        case .perfectWeek: "calendar.badge.checkmark"
        case .bestWeek: "chart.line.uptrend.xyaxis"
        case .monthChallenge: "target"
        case .quarter: "star.fill"
        }
    }
    var period: String {
        switch self {
        case .perfectWeek, .bestWeek: "Weekly"
        case .monthChallenge: "Monthly"
        case .quarter: "Quarterly"
        }
    }
}

/// Lifetime totals and earned awards, kept apart from History, which only keeps the last 500 entries.
@MainActor
final class Rewards: ObservableObject {
    static let shared = Rewards()

    struct State: Codable {
        var words = 0
        var saved: TimeInterval = 0
        var uses = 0
        var days: Set<Date> = [] // start of each day with a dictation or rewrite
        var weekWords: [String: Int] = [:]
        var monthWords: [String: Int] = [:]
        var earned: [String: Date] = [:] // badge id, or "award:period" for repeatable ones
    }

    @Published private(set) var state: State { didSet { UserDefaults.standard.set(try? JSONEncoder().encode(state), forKey: "rewards") } }

    static let badges: [Badge] = [
        Badge(id: "first", title: "First words", detail: "Your first dictation or rewrite", symbol: "mic.fill", kind: .milestone, goal: 1),
        Badge(id: "words1k", title: "1,000 words", detail: "Say 1,000 words", symbol: "text.bubble.fill", kind: .milestone, goal: 1_000),
        Badge(id: "words10k", title: "10,000 words", detail: "Say 10,000 words", symbol: "quote.bubble.fill", kind: .milestone, goal: 10_000),
        Badge(id: "words50k", title: "50,000 words", detail: "Say 50,000 words, about a novel", symbol: "books.vertical.fill", kind: .milestone, goal: 50_000),
        Badge(id: "words100k", title: "100,000 words", detail: "Say 100,000 words", symbol: "crown.fill", kind: .milestone, goal: 100_000),
        Badge(id: "saved1h", title: "An hour back", detail: "Save an hour of typing", symbol: "clock.fill", kind: .time, goal: 3_600),
        Badge(id: "saved10h", title: "Ten hours back", detail: "Save ten hours of typing", symbol: "hourglass", kind: .time, goal: 36_000),
        Badge(id: "saved40h", title: "A work week back", detail: "Save 40 hours of typing", symbol: "briefcase.fill", kind: .time, goal: 144_000),
        Badge(id: "streak3", title: "3-day streak", detail: "Use Yapsmith 3 days in a row", symbol: "flame.fill", kind: .streak, goal: 3),
        Badge(id: "streak7", title: "Week streak", detail: "Use Yapsmith 7 days in a row", symbol: "flame.fill", kind: .streak, goal: 7),
        Badge(id: "streak30", title: "Month streak", detail: "Use Yapsmith 30 days in a row", symbol: "flame.circle.fill", kind: .streak, goal: 30),
        Badge(id: "streak100", title: "100-day streak", detail: "Use Yapsmith 100 days in a row", symbol: "bolt.fill", kind: .streak, goal: 100),
    ]

    private init() {
        if let data = UserDefaults.standard.data(forKey: "rewards"), let saved = try? JSONDecoder().decode(State.self, from: data) {
            state = saved
            return
        }
        // First run: count what History still has, without celebrating it all at once.
        var seeded = State()
        for entry in History.shared.entries.reversed() { Self.add(entry, to: &seeded) }
        state = seeded
        _ = check(at: .now)
    }

    /// Called for each new dictation or rewrite.
    func record(_ entry: HistoryEntry) {
        Self.add(entry, to: &state) // one write: every change to `state` saves it
        let new = check(at: entry.date)
        if Settings.shared.celebrate, let first = new.first { Celebration.show(first, more: new.count - 1) }
    }

    private static func add(_ entry: HistoryEntry, to state: inout State) {
        let words = entry.isVoice ? entry.original.split(whereSeparator: \.isWhitespace).count : 0
        state.words += words
        state.saved += entry.isVoice ? History.timeSaved(words: words, speaking: entry.seconds ?? 0) : 0
        state.uses += 1
        state.days.insert(Calendar.current.startOfDay(for: entry.date))
        state.weekWords[key(.weekOfYear, entry.date), default: 0] += words
        state.monthWords[key(.month, entry.date), default: 0] += words
    }

    // MARK: Progress

    var streak: Int { History.streak(state.days, today: .now) }
    var longestStreak: Int { Self.longest(state.days) }

    func value(_ badge: Badge) -> Double {
        switch badge.kind {
        case .milestone: badge.id == "first" ? Double(state.uses) : Double(state.words)
        case .time: state.saved
        case .streak: Double(streak)
        }
    }

    func earnedDate(_ badge: Badge) -> Date? { state.earned[badge.id] }
    func count(_ award: Award) -> Int { state.earned.keys.filter { $0.hasPrefix(award.rawValue + ":") }.count }

    /// Days with use in this week, Monday first in most locales.
    var weekDays: [(date: Date, used: Bool)] {
        let calendar = Calendar.current
        guard let week = calendar.dateInterval(of: .weekOfYear, for: .now) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }.map { ($0, state.days.contains($0)) }
    }

    var monthTarget: Int {
        let lastMonth = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
        return Self.target(previous: state.monthWords[Self.key(.month, lastMonth)] ?? 0)
    }
    var monthWords: Int { state.monthWords[Self.key(.month, .now)] ?? 0 }

    /// How far along this period's award is, from 0 to 1, and a line saying so.
    func progress(_ award: Award) -> (Double, String) {
        switch award {
        case .perfectWeek:
            let used = weekDays.filter(\.used).count
            return (min(1, Double(used) / 5), "\(used) of 5 days this week")
        case .bestWeek:
            let best = state.weekWords.filter { $0.key != Self.key(.weekOfYear, .now) }.values.max() ?? 0
            let now = state.weekWords[Self.key(.weekOfYear, .now)] ?? 0
            return best == 0 ? (0, "Starts after your first week") : (min(1, Double(now) / Double(best + 1)), "\(now.formatted()) of \((best + 1).formatted()) words")
        case .monthChallenge:
            let line = monthWords >= monthTarget ? "\(monthWords.formatted()) words, past the \(monthTarget.formatted()) goal"
                : "\(monthWords.formatted()) of \(monthTarget.formatted()) words this month"
            return (min(1, Double(monthWords) / Double(monthTarget)), line)
        case .quarter:
            let quarter = Self.key(.quarter, .now)
            let used = state.days.filter { Self.key(.quarter, $0) == quarter }.count
            return (min(1, Double(used) / 30), "\(used) of 30 days this quarter")
        }
    }

    // MARK: Earning

    /// Marks what's newly earned and returns it, biggest news first.
    private func check(at date: Date) -> [Celebration.Item] {
        var new: [Celebration.Item] = []
        var earned = state.earned // assigned once at the end, so one save
        let firstEver = earned.isEmpty
        for badge in Self.badges where earned[badge.id] == nil && value(badge) >= badge.goal {
            earned[badge.id] = date
            new.append(.init(heading: firstEver && new.isEmpty ? "Your first milestone!" : badge.kind == .streak ? "Streak award!" : "New milestone!",
                             title: badge.title, detail: badge.detail, symbol: badge.symbol, tint: badge.tint))
        }
        for award in Award.allCases {
            let period = Self.key(award == .quarter ? .quarter : award == .monthChallenge ? .month : .weekOfYear, date)
            let id = "\(award.rawValue):\(period)"
            guard earned[id] == nil, progress(award).0 >= 1 else { continue }
            earned[id] = date
            new.append(.init(heading: "\(award.period) award!", title: award.title, detail: progress(award).1,
                             symbol: award.symbol, tint: UI.medalAward))
        }
        if !new.isEmpty { state.earned = earned }
        return new
    }

    // MARK: Helpers

    /// "2026-W43", "2026-10" or "2026-Q4": which week, month or quarter a date falls in.
    nonisolated static func key(_ unit: Calendar.Component, _ date: Date) -> String {
        let calendar = Calendar.current
        switch unit {
        case .weekOfYear: return "\(calendar.component(.yearForWeekOfYear, from: date))-W\(calendar.component(.weekOfYear, from: date))"
        case .quarter: return "\(calendar.component(.year, from: date))-Q\((calendar.component(.month, from: date) - 1) / 3 + 1)"
        default: return "\(calendar.component(.year, from: date))-\(calendar.component(.month, from: date))"
        }
    }

    /// This month's challenge: 10% more than last month, in steps of 500, never under 2,000 words.
    nonisolated static func target(previous: Int) -> Int {
        max(2_000, Int((Double(previous) * 1.1 / 500).rounded(.up)) * 500)
    }

    nonisolated static func longest(_ days: Set<Date>) -> Int {
        let calendar = Calendar.current
        var best = 0
        for day in days where !days.contains(calendar.date(byAdding: .day, value: -1, to: day)!) {
            var length = 1, next = day
            while let following = calendar.date(byAdding: .day, value: 1, to: next), days.contains(following) { length += 1; next = following }
            best = max(best, length)
        }
        return best
    }
}

/// Apple Watch–style moment when an award is earned: the medal spins in over a burst of confetti, then fades away.
@MainActor
enum Celebration {
    struct Item {
        let heading: String
        let title: String
        let detail: String
        let symbol: String
        let tint: Color
    }

    private static let panel: NSPanel = {
        let panel = HUD.floatingPanel()
        panel.hasShadow = false
        return panel
    }()
    private static var hideTask: Task<Void, Never>?

    static func show(_ item: Item, more: Int) {
        let view = CelebrationView(item: item, more: more) {
            panel.orderOut(nil)
            (NSApp.delegate as? AppDelegate)?.showHome(.rewards)
        }
        let host = NSHostingView(rootView: view)
        let size = NSSize(width: 360, height: 380)
        panel.contentView = host
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrame(NSRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height), display: true)
        }
        panel.orderFrontRegardless()
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { panel.orderOut(nil) }
        }
    }
}
