import Testing
@testable import Yapsmith

struct LibraryTests {
    @Test("Snippets expand") func snippetsExpand() {
        let snippets = [Snippet(trigger: "my calendar", text: "cal.com/me"), Snippet(trigger: "sign off", text: "Best,\nSam")]
        #expect(Library.expand("Book here: My Calendar.", with: snippets) == "Book here: cal.com/me", "case-insensitive, eats trailing period")
        #expect(Library.expand("Thanks. sign off", with: snippets) == "Thanks. Best,\nSam")
        #expect(Library.expand("my calendars are full", with: snippets) == "my calendars are full", "whole words only")
    }

    @Test("Snippet variables") func snippetVariables() {
        #expect(Library.fill("Hi {name}, see {clipboard}", clipboard: "cal.com/me", name: "Sam") == "Hi Sam, see cal.com/me")
        #expect(!Library.fill("{date} {time} {day}", name: "").contains("{"), "every date variable filled")
    }

    @Test("App names") func appNames() {
        #expect(Library.appName("\u{200E}WhatsApp") == "WhatsApp", "invisible marks in app names")
    }

    @Test("Coding apps") func codingApps() {
        #expect(Library.isCodingApp("Terminal") && Library.isCodingApp("Code") && !Library.isCodingApp("WhatsApp"))
    }
}
