import Testing
@testable import Yapsmith

struct CleanupTests {
    @Test("Quick cleanup without AI") func quickCleanupWithoutAI() {
        #expect(Cleanup.quickClean("um so the deploy is late new line thanks") == "So the deploy is late\nThanks")
        #expect(Cleanup.quickClean("hello comma how are you question mark") == "Hello, how are you?")
        #expect(Cleanup.quickClean("the trial period ends") == "The trial period ends", "\"period\" is a normal word")
    }

    @Test("When speech needs the AI") func whenSpeechNeedsTheAI() {
        #expect(Cleanup.needsAI("the meeting is at 2 actually 3", style: nil, locale: "en-US"))
        #expect(!Cleanup.needsAI("hey can you send me the report", style: nil, locale: "en-US"), "plain speech skips the AI")
        #expect(Cleanup.needsAI("I am looking, sorry, it's still loading", style: nil, locale: "en-US"), "cue followed by a comma")
        #expect(Cleanup.needsAI("kal milte hain. Nahi nahi, parson", style: nil, locale: "ur-IN"))
    }

    @Test("Scripts that need the AI") func scriptsThatNeedTheAI() {
        let whatsapp = AppStyle(app: "WhatsApp", tone: .casual, script: .romanUrdu)
        #expect(!Cleanup.needsAI("kal milte hain", style: whatsapp, locale: "ur-IN"), "already Roman Urdu")
        #expect(Cleanup.needsAI("کل ملتے ہیں", style: whatsapp, locale: "ur-IN"), "Urdu script needs Roman Urdu")
    }

    @Test("Speech written with numerals still counts as a list") func numeralLists() {
        #expect(Cleanup.needsAI("1st update the deck 2nd email Ahmed", style: nil, locale: "en-US"))
    }

    @Test("Longer dictations may wait longer") func longerDictationsMayWaitLonger() {
        #expect(Cleanup.deadline(words: 50) == 2.75 && Cleanup.deadline(words: 200) == 5, "longer dictations may wait longer")
    }

    @Test("Cleanup levels") func cleanupLevels() {
        let light = Cleanup.instructions(app: "Notes", style: nil, words: [], fieldText: nil, level: .light)
        #expect(!light.contains("takes back") && light.contains("Never summarize"), "light keeps every word")
        #expect(Cleanup.instructions(app: "Notes", style: nil, words: [], fieldText: nil).contains("takes back"), "balanced fixes take-backs")
    }

    @Test("The AI lays the text out, except at the light level") func layout() {
        let prompt = { (level: CleanupLevel, continues: Bool) in
            Cleanup.instructions(app: "Notes", style: nil, words: [], fieldText: "Before.", level: level, continues: continues)
        }
        #expect(prompt(.balanced, false).contains("Lay the text out") && prompt(.polished, false).contains("Lay the text out"))
        #expect(!prompt(.light, true).contains("Lay the text out") && !prompt(.light, true).contains("¶"), "light keeps the words as said")
        #expect(prompt(.balanced, true).contains("¶") && !prompt(.balanced, false).contains("¶"), "only later pieces")
    }

    @Test("List numbers aren't invented words") func listNumbers() {
        let raw = "one call Ali two call Sara three call Omar four call Zara five call Hina six call Bilal"
        let list = "1. Call Ali now\n2. Call Sara now\n3. Call Omar now\n4. Call Zara\n5. Call Hina\n6. Call Bilal"
        #expect(Cleanup.tidy(list, raw: raw) == list)
        for bullet in ["•", "*", "1)"] {
            let other = list.replacingOccurrences(of: #"(?m)^\d+\."#, with: bullet, options: .regularExpression)
            #expect(Cleanup.tidy(other, raw: raw) == other)
        }
        #expect(Cleanup.tidy("Call Ali and tell him that we will meet at 5", raw: "call Ali") == nil, "still catches invented text")
    }

    @Test("Prompts for coding and other apps") func promptsForCodingAndOtherApps() {
        #expect(Cleanup.instructions(app: "Cursor", style: nil, words: [], fieldText: nil).contains("\"forward slash\" /"), "coding apps")
        #expect(!Cleanup.instructions(app: "Mail", style: nil, words: [], fieldText: nil).contains("\"forward slash\" /"))
        #expect(Cleanup.instructions(app: "TextEdit", style: nil, words: [], fieldText: nil, level: .polished).contains("release/1.0.7"), "paths kept in every app")
    }

    @Test("Spoken code in coding apps") func spokenCodeInCodingApps() {
        #expect(Cleanup.quickClean("git checkout release forward slash 1 point 0 point 7", coding: true) == "git checkout release/1.0.7")
        #expect(Cleanup.quickClean("open readme dot md and my underscore var", coding: true) == "open readme.md and my_var")
        #expect(Cleanup.quickClean("check out release forward slash one.0.seven", coding: true) == "check out release/1.0.7")
        #expect(Cleanup.quickClean("one.5 apples", coding: false) == "One.5 apples", "only in coding apps")
        #expect(Cleanup.quickClean("go to the forward slash", coding: false) == "Go to the forward slash", "only in coding apps")
    }

    @Test("Spoken slashes in every app") func spokenSlashesInEveryApp() {
        #expect(Cleanup.slashes("about the release forward slash 1.0.7 tomorrow") == "about the release/1.0.7 tomorrow")
        #expect(Cleanup.slashes("about the release forward/1.0.7 tomorrow") == "about the release/1.0.7 tomorrow", "Apple's half-done slash")
        #expect(Cleanup.slashes("move forward slowly, then go to the forward slash") == "move forward slowly, then go to the forward slash", "not a slash")
    }

    @Test("Summaries are refused") func summariesAreRefused() {
        let rambling = "so the plan for tomorrow is that we meet the client at ten and then we review the deck together before lunch"
        #expect(Cleanup.tidy("Meeting at ten.", raw: rambling) == nil, "a summary is refused")
        #expect(Cleanup.tidy("Meet at ten.", raw: rambling + " scratch that meet at ten") != nil, "take-backs may shorten")
    }

    @Test("Only the model's own quotes are removed") func quotes() {
        #expect(Cleanup.tidy("\"See you at five.\"", raw: "see you at five") == "See you at five.")
        #expect(Cleanup.tidy("He said \"hello\"", raw: "he said hello") == "He said \"hello\"")
        #expect(Cleanup.tidy("“Yes” or “no”", raw: "yes or no") == "“Yes” or “no”")
    }
}
