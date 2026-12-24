import AppKit
import Testing
@testable import Yapsmith

struct DictationKeyTests {
    @Test("Left and right modifiers are told apart") func leftAndRightModifiersAreToldApart() {
        let rightOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x40)
        let leftOption = NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x20)
        #expect(DictationKey.rightOption.isDown(rightOption) && !DictationKey.rightOption.isDown(leftOption), "left ⌥ isn't the dictation key")
        #expect(DictationKey.fn.isDown(.function) && !DictationKey.rightCommand.isDown(.command))
    }
}
