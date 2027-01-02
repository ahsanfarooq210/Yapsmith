import Testing
@testable import Yapsmith

struct DictionaryLearningTests {
    private let common: Set = ["meeting", "with", "tomorrow", "about", "call", "support", "let's", "skip", "the", "and", "hi", "team",
                              "their", "there", "is", "a", "plan"]
    private let said = "Hi team. Meeting with Ahmed tomorrow"

    private func fixes(_ from: String, _ to: String, _ known: [String]) -> [String] {
        DictionaryLearning.corrections(from: from, to: to, known: known, isWord: { common.contains($0.lowercased()) })
    }

    @Test("Corrected names and terms are learned") func correctedNamesAndTermsAreLearned() {
        #expect(fixes(said, "Hi team. Meeting with Ahmad tomorrow", []) == ["Ahmad"])
        #expect(fixes("call iphone support", "call iPhone support", []) == ["iPhone"], "case fix")
        #expect(fixes("Meeting Ahmed about cuber nettys and you tube", "Meeting Ahmad about Kubernetes and YouTube", ["ahmad"])
                == ["Kubernetes", "YouTube"], "several fixes at once, known words skipped")
    }

    @Test("Other edits aren't learned") func otherEditsArentLearned() {
        #expect(fixes(said, "Hi team. Meeting with Ahm tomorrow", []).isEmpty, "still typing")
        #expect(fixes(said, "Let's skip the meeting", []).isEmpty, "a rewrite, not a fix")
        #expect(fixes(said, "Hi team. Meeting with Bilal tomorrow", []).isEmpty, "a different name")
        #expect(fixes("their is a plan", "there is a plan", []).isEmpty, "a grammar fix, not a term")
        #expect(fixes("about the release form.", "about the release form.Ke Barah", []).isEmpty, "the next dictation glued on")
    }

    @Test("Typing more and punctuation don't count") func typingMoreAndPunctuationDontCount() {
        #expect(fixes(said, "Hi team. Meeting with Ahmad tomorrow and Sara", []) == ["Ahmad"], "typing more doesn't count")
        #expect(fixes(said, "Hi team. Meeting with Ahmad tomorrow.", []) == ["Ahmad"], "punctuation isn't a fix")
    }

    @Test("Edit distance") func editDistance() {
        #expect(DictionaryLearning.distance("kitten", "sitting") == 3 && DictionaryLearning.distance("", "abc") == 3)
    }

    @Test("A replaced passage isn't learned from") func replacedPassage() {
        let passage = (0..<40).map { _ in "blah" }.joined(separator: " ")
        #expect(fixes("call \(passage) support", "call Kubernetes support", []).isEmpty)
    }

    @Test("The text before the cursor") func textBeforeTheCursor() {
        #expect(FocusedField.before(5, in: "Hello there", limit: 400) == "Hello")
        #expect(FocusedField.before(-1, in: "Hello", limit: 400) == "Hello", "unknown: the end, and no crash")
        #expect(FocusedField.before(99, in: "Hello", limit: 3) == "llo")
    }
}
