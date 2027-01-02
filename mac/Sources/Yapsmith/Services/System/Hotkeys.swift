import AppKit
import Carbon

struct Shortcut: Codable, Equatable {
    var keyCode: Int
    var modifiers: Int // Carbon flags
    var label: String

    /// The key as a menu wants it; nil for ones it can't draw, like F5.
    var menuKey: String? {
        let key = label.drop { "⌃⌥⇧⌘".contains($0) }
        return key.count == 1 && key.unicodeScalars.allSatisfy { $0.value > 32 && $0.value < 0xF700 } ? key.lowercased() : nil
    }

    var menuModifiers: NSEvent.ModifierFlags {
        let flags: [(carbon: Int, flag: NSEvent.ModifierFlags)] = [(controlKey, .control), (optionKey, .option), (shiftKey, .shift), (cmdKey, .command)]
        return flags.reduce(into: []) { if modifiers & $1.carbon != 0 { $0.insert($1.flag) } }
    }
}

/// Global hotkeys through Carbon: still the only public API that works system-wide without Input Monitoring.
enum Hotkeys {
    static let actions: [(id: String, title: String, fallback: Shortcut)] = [
        ("pasteLast", "Paste last dictation", Shortcut(keyCode: kVK_ANSI_1, modifiers: optionKey, label: "⌥1")),
        ("palette", "Open the palette", Shortcut(keyCode: kVK_ANSI_2, modifiers: optionKey, label: "⌥2")),
        ("rephrase", "Rephrase", Shortcut(keyCode: kVK_ANSI_3, modifiers: optionKey, label: "⌥3")),
        ("shorten", "Shorten", Shortcut(keyCode: kVK_ANSI_4, modifiers: optionKey, label: "⌥4")),
        ("formalize", "Formalize", Shortcut(keyCode: kVK_ANSI_5, modifiers: optionKey, label: "⌥5")),
        ("prompt", "Turn into a prompt", Shortcut(keyCode: kVK_ANSI_6, modifiers: optionKey, label: "⌥6")),
        ("writeIn", "Switch “Write in”", Shortcut(keyCode: kVK_ANSI_7, modifiers: optionKey, label: "⌥7")),
        ("translate", "Translate", Shortcut(keyCode: kVK_ANSI_8, modifiers: optionKey, label: "⌥8")),
    ]
    static var run: (String) -> Void = { _ in }
    private static var handlers: [UInt32: () -> Void] = [:]
    private static var refs: [EventHotKeyRef] = []
    private static var installed = false

    static func shortcut(_ id: String) -> Shortcut {
        UserDefaults.app.data(forKey: "hotkey.\(id)").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) }
            ?? actions.first { $0.id == id }!.fallback
    }

    /// The other action that already has these keys. macOS gives them to only one, so the second would never work.
    static func owner(of new: Shortcut, besides id: String) -> String? {
        actions.first { $0.id != id && shortcut($0.id).keyCode == new.keyCode && shortcut($0.id).modifiers == new.modifiers }?.title
    }

    /// nil goes back to the default.
    @MainActor static func set(_ id: String, _ shortcut: Shortcut?) {
        let new = shortcut ?? actions.first { $0.id == id }!.fallback
        if let owner = owner(of: new, besides: id) { return HUD.show("\(new.label) is already used for \(owner)", .error) }
        UserDefaults.app.set(shortcut.flatMap { try? JSONEncoder().encode($0) }, forKey: "hotkey.\(id)")
        apply()
    }

    /// Lets go of every hotkey, until `apply`.
    static func pause() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
    }

    /// (Re)registers every hotkey; call again after the user changes one.
    static func apply() {
        if !installed { installHandler(); installed = true }
        pause()
        for (index, action) in actions.enumerated() {
            let shortcut = shortcut(action.id), id = UInt32(index + 1)
            handlers[id] = { run(action.id) }
            var ref: EventHotKeyRef?
            if RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.modifiers), EventHotKeyID(signature: OSType(0x5941_5053), id: id),
                                   GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
            }
        }
    }

    /// Turns a key press from the recorder into a shortcut; bare keys are refused so typing still works.
    static func shortcut(from event: NSEvent) -> Shortcut? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers = 0, label = ""
        if flags.contains(.control) { modifiers |= controlKey; label += "⌃" }
        if flags.contains(.option) { modifiers |= optionKey; label += "⌥" }
        if flags.contains(.shift) { modifiers |= shiftKey; label += "⇧" }
        if flags.contains(.command) { modifiers |= cmdKey; label += "⌘" }
        guard modifiers != 0, let key = event.charactersIgnoringModifiers?.uppercased(), !key.isEmpty else { return nil }
        return Shortcut(keyCode: Int(event.keyCode), modifiers: modifiers, label: label + key)
    }

    private static func installHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            Hotkeys.handlers[key.id]?()
            return noErr
        }, 1, &spec, nil, nil)
    }
}
