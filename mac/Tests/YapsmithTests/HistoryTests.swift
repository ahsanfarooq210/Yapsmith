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
}
