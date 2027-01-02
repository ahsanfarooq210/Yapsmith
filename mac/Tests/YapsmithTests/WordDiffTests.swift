import Testing
@testable import Yapsmith

struct WordDiffTests {
    @Test("Words kept, removed and added") func wordsKeptRemovedAndAdded() {
        #expect(WordDiff.diff("hello there", "Hello there.").allSatisfy { $0.change == .same }, "case and punctuation aren't changes")
        #expect(WordDiff.diff("kal 5 baje", "Kal 6 baje.").map(\.change) == [.same, .removed, .added, .same])
        #expect(WordDiff.diff("", "hi").map(\.change) == [.added] && WordDiff.diff("hi", "").map(\.change) == [.removed])
    }

    @Test("A small edit in a huge document is found at once") func hugeDocument() {
        let words = (0..<50_000).map { "word\($0)" }
        var edited = words
        edited[25_000] = "fixed"
        let parts = WordDiff.diff(words.joined(separator: " "), edited.joined(separator: " "))
        #expect(parts.count == 50_001)
        #expect(parts.filter { $0.change != .same }.map(\.word) == ["word25000", "fixed"])
    }

    @Test("A huge rewrite counts as replaced, and loses no words") func hugeRewrite() {
        let text = { (name: String) in "same " + (0..<3_000).map { "\(name)\($0)" }.joined(separator: " ") + " end" }
        let parts = WordDiff.diff(text("a"), text("b"))
        #expect(parts.filter { $0.change == .removed }.count == 3_000 && parts.filter { $0.change == .added }.count == 3_000)
        #expect(parts.first?.word == "same" && parts.last?.word == "end")
    }
}
