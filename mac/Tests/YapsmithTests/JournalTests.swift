import Foundation
import Testing
@testable import Yapsmith

struct JournalTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func spoken(_ text: String, app: String, at date: Date) -> HistoryEntry {
        HistoryEntry(date: date, action: "Dictation", app: app, original: "um " + text, result: text, kind: "voice", seconds: 3)
    }

    @Test func aSpokenNoteShowsOnceWithWhatWasSaid() {
        let entry = spoken("Buy milk", app: "Finder", at: now)
        let items = JournalItem.merge([entry], [Note(date: now.addingTimeInterval(1), text: "Buy milk", app: "Finder")])
        #expect(items.count == 1)
        #expect(items[0].note != nil)
        #expect(items[0].entry?.id == entry.id)
    }

    @Test func onlyTheSameMomentAppAndTextPair() {
        let notes = [Note(date: now, text: "Buy milk", app: "Finder")]
        #expect(JournalItem.merge([spoken("Buy milk", app: "Finder", at: now.addingTimeInterval(-60))], notes).count == 2)
        #expect(JournalItem.merge([spoken("Buy milk", app: "Slack", at: now)], notes).count == 2)
        #expect(JournalItem.merge([spoken("Buy eggs", app: "Finder", at: now)], notes).count == 2)
        // Said twice, noted once: the other dictation stays.
        #expect(JournalItem.merge([spoken("Buy milk", app: "Finder", at: now), spoken("Buy milk", app: "Finder", at: now)], notes).count == 2)
    }

    @Test func theMonthStartsOnTheMacsFirstWeekday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: "en_US")
        let december = calendar.date(from: DateComponents(year: 2026, month: 12, day: 25))! // the 1st is a Tuesday
        calendar.firstWeekday = 1
        #expect(Month(december, calendar: calendar).cells.prefix { $0 == nil }.count == 2)
        #expect(Month.weekdays(calendar) == ["S", "M", "T", "W", "T", "F", "S"])
        calendar.firstWeekday = 2
        #expect(Month(december, calendar: calendar).cells.prefix { $0 == nil }.count == 1)
        #expect(Month(december, calendar: calendar).cells.count == 32)
        #expect(Month.weekdays(calendar).first == "M")
    }

    @Test func typedLettersFindActions() {
        let titles = { (query: String) in Action.matching(query).map(\.title) }
        #expect(titles("") == [])
        #expect(titles("sh") == ["Shorten"])
        #expect(titles("fri") == ["Friendly"])
        #expect(titles("urdu") == ["English → Urdu", "Roman Urdu → English"]) // the one that ends in Urdu first
        #expect(titles("transl") == ["Roman Urdu → English", "English → Urdu"])
        #expect(titles("fix gr") == ["Fix grammar"])
        #expect(titles("reply saying yes") == []) // an instruction, not a name
    }

    @Test func shortcutsInTheMenu() {
        #expect(Hotkeys.actions.allSatisfy { $0.fallback.menuKey?.count == 1 })
        #expect(Shortcut(keyCode: 96, modifiers: 0, label: "⌘\u{F708}").menuKey == nil) // F5
        #expect(Hotkeys.actions[0].fallback.menuModifiers == .option)
    }
}
