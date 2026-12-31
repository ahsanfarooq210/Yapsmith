import Testing
@testable import Yapsmith

@MainActor
struct PaletteTests {
    private func palette(_ source: String) -> Palette {
        let palette = Palette()
        palette.source = source
        return palette
    }

    @Test func arrowsWalkTheColumnsAndStopAtTheEdges() {
        let palette = palette("some text"), columns = Action.groups.map(\.actions)
        #expect(palette.picked == columns[0][0])
        #expect(palette.move(0, 1) && palette.picked == columns[0][1])
        #expect(palette.move(1, 0) && palette.picked == columns[1][1])
        #expect(palette.move(0, 20) && palette.picked == columns[1].last)
        #expect(palette.move(-20, 0) && palette.move(0, -20) && palette.picked == columns[0][0])
    }

    @Test func typingTurnsTheColumnsIntoAList() {
        let palette = palette("some text")
        #expect(palette.rows.isEmpty)
        palette.instruction = "short"
        #expect(palette.rows.last == .say("short")) // whatever is typed can always be asked for
        #expect(palette.move(0, 20) && palette.row == palette.rows.count - 1)
        #expect(!palette.move(1, 0)) // left and right move the text cursor
        palette.instruction = "shorte"
        #expect(palette.row == 0)
    }

    @Test func withNothingSelectedItWrites() {
        let palette = palette("")
        palette.instruction = "x"
        palette.instruction = ""
        #expect(palette.row == -1) // Return in an empty palette writes nothing
        palette.submit()
        #expect(!palette.busy)
        #expect(palette.rows == Palette.examples.map(Palette.Row.say))
        palette.instruction = "Thank the team"
        #expect(palette.rows == [.say("Thank the team")])
    }

    @Test func arrowsPickAVersion() {
        let palette = palette("some text")
        palette.versions = ["a", "b", "c"]
        #expect(palette.move(0, 1) && palette.selected == 1)
        #expect(palette.move(0, 9) && palette.selected == 2)
        palette.busy = true
        #expect(!palette.move(0, -1))
    }

    /// Asks it was sent, and a palette with "Rephrase" done. Replies count up, so a repeated request shows.
    private func rephrased(_ source: String) async -> (Palette, () -> [String]) {
        final class Sent { var texts: [String] = [] }
        let palette = palette(source), sent = Sent()
        palette.rewrite = { action, text, length, _ in
            if action.instruction.contains("fail") { throw YapsmithError(message: "no") }
            sent.texts.append(text)
            return ["\(length) \(sent.texts.count)", "b", "c"]
        }
        palette.run(Action.rewrite[0])
        await settle(palette)
        return (palette, { sent.texts })
    }

    private func settle(_ palette: Palette) async { while palette.busy { await Task.yield() } }

    @Test func everyLengthComesFromTheOriginalAndIsKept() async {
        let (palette, sent) = await rephrased("my own words")
        palette.selected = 1
        palette.length = .longer
        #expect(palette.versions.isEmpty) // never another length's text under this tab
        await settle(palette)
        #expect(palette.versions[0] == "longer 2")
        palette.length = .same
        #expect(!palette.busy && palette.versions[0] == "same 1" && palette.selected == 1)
        #expect(palette.move(1, 0) && palette.versions[0] == "longer 2")
        #expect(sent() == ["my own words", "my own words"])
        palette.run(Action.rewrite[1])
        #expect(palette.length == .same && palette.versions.isEmpty)
        palette.stop()
    }

    @Test func refiningCanBeTakenBack() async {
        let (palette, sent) = await rephrased("my own words")
        palette.instruction = "warmer"
        palette.submit()
        await settle(palette)
        #expect(palette.ask.refinements == ["warmer"] && palette.versions[0] == "same 2")
        palette.removeRefinement(at: 0)
        #expect(palette.versions[0] == "same 1" && sent() == ["my own words", "my own words"])
    }

    @Test func aFailureKeepsWhatWasThere() async {
        let (palette, _) = await rephrased("my own words")
        palette.instruction = "fail"
        palette.submit()
        await settle(palette)
        #expect(palette.error == "no" && palette.versions[0] == "same 1")
        #expect(palette.instruction == "fail" && palette.ask.refinements.isEmpty)
    }

    @Test func nothingArrivesAfterItStops() async {
        let (palette, _) = await rephrased("my own words")
        palette.length = .longer
        palette.stop()
        for _ in 0..<20 { await Task.yield() }
        #expect(palette.versions.isEmpty)
    }
}
