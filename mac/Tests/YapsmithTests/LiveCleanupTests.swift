import Foundation
import Testing
@testable import Yapsmith

struct LiveCleanupTests {
    /// 45 words in three sentences: enough for a piece once a safe sentence follows.
    private let start = "The report for the client is almost ready and I will send it over to you this evening. "
        + "We still need the numbers from the sales team before we can finish the part about the budget. "
        + "Ahmed said that he will bring them to the office tomorrow morning. "

    @Test("Finished sentences are cut off, keeping the last") func finishedSentences() {
        #expect(LiveCleanup.nextPiece(in: start + "Then we can go over it together.") == start)
        #expect(LiveCleanup.nextPiece(in: start) == nil, "what comes next could still change it")
        #expect(LiveCleanup.nextPiece(in: start + "Then we can") == nil, "the next sentence isn't complete")
        #expect(LiveCleanup.nextPiece(in: "It is ready. Send it.") == nil, "too short to be worth it")
    }

    @Test("Smaller pieces on paid keys") func smallerPiecesOnPaidKeys() {
        #expect(LiveCleanup.pieceWords(.openAI) == 25 && LiveCleanup.pieceWords(.anthropic) == 25 && LiveCleanup.pieceWords(.groq) == 40, "free tiers have tight limits")
        let two = start.components(separatedBy: "Ahmed")[0] // 35 words
        #expect(LiveCleanup.nextPiece(in: two + "It is long.", words: 25) == two)
        #expect(LiveCleanup.nextPiece(in: two + "It is long.") == nil)
    }

    @Test("Never cut before a take-back") func takeBacks() {
        #expect(LiveCleanup.nextPiece(in: start + "No wait, he said Friday.") == nil)
        #expect(LiveCleanup.nextPiece(in: start + "Scratch that.") == nil)
        let later = start + "No wait, he said Friday. "
        #expect(LiveCleanup.nextPiece(in: later + "Then we can go over it.") == later, "taken back within the piece")
    }

    @Test("Never cut inside a list or at a line break") func listsAndBreaks() {
        #expect(LiveCleanup.nextPiece(in: start + "First, update the deck.") == nil)
        #expect(LiveCleanup.nextPiece(in: start + "1st, update the deck. It is old. Second, email Sara.") == nil)
        let list = ["First", "Second", "Third", "Fourth", "Fifth"].map { "\($0), we have to write to everyone on the team about it. " }.joined()
        #expect(LiveCleanup.nextPiece(in: list) == nil, "a long list stays whole")
        let points = start + "There are three things to fix. "
        #expect(LiveCleanup.nextPiece(in: points) == start, "right before a list is a good place")
        #expect(LiveCleanup.nextPiece(in: points.dropFirst(start.count) + "The login page takes much too long to open on a slow connection. "
            + "The search does not find anything when you type more than one word into it. The logo looks blurry on every screen we have tried.",
            words: 25) == nil, "points without a cue word stay together")
        #expect(LiveCleanup.nextPiece(in: start + "New paragraph. Thanks for your help.") == nil)
    }

    @Test("Urdu full stops end a sentence") func urdu() {
        let urdu = String(repeating: "کل ہم سب دفتر میں ملیں گے اور رپورٹ دیکھیں گے۔ ", count: 4)
        #expect(LiveCleanup.nextPiece(in: urdu + "پھر کھانا کھائیں گے۔") == urdu)
    }

    @Test("Pieces join into one text") func joining() {
        #expect(LiveCleanup.join(["One.", "", "Two."]) == "One. Two.")
        #expect(LiveCleanup.join(["To do:", "- a\n- b", "Thanks."]) == "To do:\n- a\n- b\nThanks.")
        #expect(LiveCleanup.join(["To do:\n1. a", "2. b"]) == "To do:\n1. a\n2. b")
        #expect(LiveCleanup.join(["It shipped.", "¶ About hiring.", "Sara is good."]) == "It shipped.\n\nAbout hiring. Sara is good.")
        #expect(LiveCleanup.join(["One.¶ Two."]) == "One.\n\nTwo.")
    }

    @Test("A numbered list goes on across pieces") func numbering() {
        #expect(LiveCleanup.join(["To do:\n1. a\n2. b", "1. c\n2. d\nThen rest."]) == "To do:\n1. a\n2. b\n3. c\n4. d\nThen rest.")
        #expect(LiveCleanup.join(["1. a\n2. b", "3. c"]) == "1. a\n2. b\n3. c")
        #expect(LiveCleanup.join(["1. a\n2. b", "¶ Later:\n1. c"]) == "1. a\n2. b\n\nLater:\n1. c", "a new list starts over")
    }
}
