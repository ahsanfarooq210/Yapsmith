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
}
