import Testing
@testable import Yapsmith

struct WordDiffTests {
    @Test("Words kept, removed and added") func wordsKeptRemovedAndAdded() {
        #expect(WordDiff.diff("hello there", "Hello there.").allSatisfy { $0.change == .same }, "case and punctuation aren't changes")
        #expect(WordDiff.diff("kal 5 baje", "Kal 6 baje.").map(\.change) == [.same, .removed, .added, .same])
        #expect(WordDiff.diff("", "hi").map(\.change) == [.added] && WordDiff.diff("hi", "").map(\.change) == [.removed])
    }
}
