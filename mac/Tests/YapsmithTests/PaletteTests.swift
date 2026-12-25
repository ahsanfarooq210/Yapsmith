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
}
