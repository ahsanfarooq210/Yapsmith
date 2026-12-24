import Foundation
import Testing
@testable import Yapsmith

struct HistoryTests {
    @Test("A week's recap in one line") func aWeeksRecapInOneLine() {
        let sample = [HistoryEntry(date: .now, action: "Dictation", app: "Slack", original: Array(repeating: "word", count: 400).joined(separator: " "),
                                   result: "", kind: "voice", seconds: 120)]
        #expect(History.recap(sample) == "8 min saved · 400 words · mostly in Slack")
        #expect(History.recap([]) == nil && History.short(12.4) == "12s")
    }

    @Test("Time saved over typing") func timeSavedOverTyping() {
        #expect(History.timeSaved(words: 400, speaking: 120) == 480, "400 words: 10 min to type, 2 spoken")
        #expect(History.timeSaved(words: 10, speaking: 60) == 0, "never negative")
    }

    @Test("Days in a row") func daysInARow() {
        let day = { (back: Int) in Calendar.current.date(byAdding: .day, value: -back, to: Calendar.current.startOfDay(for: .now))! }
        #expect(History.streak([day(0), day(1), day(2), day(4)], today: .now) == 3)
        #expect(History.streak([day(1), day(2)], today: .now) == 2, "not yet today still counts")
        #expect(History.streak([day(3)], today: .now) == 0)
    }
}
