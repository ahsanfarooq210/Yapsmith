import Testing
@testable import Yapsmith

struct SettingsTests {
    @Test("Write in cycles through the scripts") func writeInCyclesThroughTheScripts() {
        #expect(Settings.nextWriteIn(after: nil) == .romanUrdu && Settings.nextWriteIn(after: .english) == nil, "⌥7 cycles")
        #expect(Settings.nextWriteIn(after: .auto) == .romanUrdu, "from As spoken, ⌥7 starts the cycle")
    }
}
