import Foundation
import Testing
@testable import Yapsmith

struct DictationTests {
    @Test("Languages to fall back to") func languagesToFallBackTo() {
        #expect(Dictation.fallbacks(for: "hi-IN") == ["hi-IN", "ur-IN", "mul-IN", "en-IN", "en-US"], "Hindi falls back to Urdu first")
        #expect(Dictation.fallbacks(for: "en-US") == ["en-US", "en-IN"])
    }

    @Test("Names from the text box help the recognizer") func namesFromTheTextBoxHelpTheRecognizer() {
        #expect(Dictation.contextWords(name: "Noor Muhammad", fieldText: "ping Osama about Osama's v2.1 and the deploy") == ["Noor", "Muhammad", "Osama"],
                "names from the field, once each; everyday words skipped")
    }

    @Test("Offline mode never searches the web") func offlineModeNeverSearchesTheWeb() {
        #expect(Dictation.webSearch("my secret plan", offline: true) == nil, "Offline mode: nothing leaves the Mac")
    }

    @Test("A spoken question becomes a search") func aSpokenQuestionBecomesASearch() {
        #expect(Dictation.webSearch("a & b", offline: false)?.absoluteString == "https://www.perplexity.ai/search?q=a%20%26%20b")
    }

    /// What the older engine reports, in order; true marks the end of an utterance.
    private func joined(_ results: [(String, Bool)]) -> String {
        var text = SpokenText()
        for (words, ended) in results { text.hear(words, ended: ended) }
        return text.all
    }

    @Test("Older engine: a pause doesn't lose the words before it") func aPauseDoesNotLoseTheWordsBeforeIt() {
        #expect(joined([("The first", false), ("The first part is done", false), ("The first part is done.", true),
                        ("Now", false), ("Now the second", false), ("Now the second.", true)]) == "The first part is done. Now the second.")
        #expect(joined([("The first part is done", false), ("Now", false), ("Now the second", true)]) == "The first part is done Now the second",
                "even when it doesn't say the first part ended")
        #expect(joined([("I think so.", true), ("I", false), ("I think", false), ("I think we should do so.", true)]) == "I think so. I think we should do so.",
                "two parts that begin alike")
        #expect(joined([("Okay.", true), ("Send the report to Ahmed.", true), ("Okay", false), ("Okay then", false), ("Okay then call me.", true)])
                == "Okay. Send the report to Ahmed. Okay then call me.", "a later part that begins like the first")
    }

    @Test("Older engine: nothing is typed twice") func nothingIsTypedTwice() {
        #expect(joined([("The first part is done.", true), ("The first part is done. Now", false), ("The first part is done. Now the second.", true)])
                == "The first part is done. Now the second.", "results that repeat everything so far")
        #expect(joined([("The first part is done.", true), ("Now", false), ("Now the second", true), ("Now the second.", true), ("", true)])
                == "The first part is done. Now the second.", "the last part, sent again as final")
        #expect(joined([("The first part is done.", true), ("Now the second", true), ("The first part is done, now the second.", true)])
                == "The first part is done, now the second.", "a final result with everything in it")
        #expect(joined([("Refers", false), ("The first", false), ("The first part", true)]) == "The first part", "a corrected guess")
    }
}
