import Testing
@testable import Yapsmith

struct VoiceKeysTests {
    @Test func onlyFnIsKeptFromMacOS() {
        #expect(DictationKey.fn.swallows(63))
        #expect(DictationKey.fn.swallows(179)) // the 🌐 press that opens the emoji picker
        #expect(!DictationKey.fn.swallows(59)) // ⌃
        #expect(!DictationKey.fn.swallows(123)) // fn+arrow
        #expect(!DictationKey.rightOption.swallows(63)) // fn keeps its own job when another key dictates
        #expect(!DictationKey.rightCommand.swallows(179))
    }
}
