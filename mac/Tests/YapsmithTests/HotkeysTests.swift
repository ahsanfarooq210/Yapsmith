import AppKit
import Carbon
import Testing
@testable import Yapsmith

struct HotkeysTests {
    @Test("Recording a shortcut") func recordingAShortcut() {
        let optionR = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.option], timestamp: 0, windowNumber: 0,
                                       context: nil, characters: "®", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!
        #expect(Hotkeys.shortcut(from: optionR) == Shortcut(keyCode: 15, modifiers: optionKey, label: "⌥R"), "hotkey recorder")
    }

    @Test("A key without modifiers is refused") func aKeyWithoutModifiersIsRefused() {
        let bare = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                    context: nil, characters: "r", charactersIgnoringModifiers: "r", isARepeat: false, keyCode: 15)!
        #expect(Hotkeys.shortcut(from: bare) == nil, "a key without modifiers would hijack typing")
    }
}
