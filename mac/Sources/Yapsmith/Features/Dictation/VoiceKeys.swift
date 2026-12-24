import AppKit

/// The key that starts dictation. The right-hand modifiers are for keyboards without fn, or when fn opens emoji.
enum DictationKey: String, CaseIterable {
    case fn = "fn (🌐)", rightOption = "Right ⌥ Option", rightCommand = "Right ⌘ Command"

    var label: String {
        switch self {
        case .fn: "fn"
        case .rightOption: "right ⌥"
        case .rightCommand: "right ⌘"
        }
    }

    /// Down or up in this modifier event. The right-hand keys use their device bits so the left ones don't count.
    func isDown(_ flags: NSEvent.ModifierFlags) -> Bool {
        switch self {
        case .fn: flags.contains(.function)
        case .rightOption: flags.rawValue & 0x40 != 0 // NX_DEVICERALTKEYMASK
        case .rightCommand: flags.rawValue & 0x10 != 0 // NX_DEVICERCMDKEYMASK
        }
    }
}

/// Watches the dictation key everywhere. Needs Accessibility, which Yapsmith already asks for.
@MainActor
enum VoiceKeys {
    private static var fnDown = false
    private static var used = false // another key went down while the dictation key was held: a shortcut, not a tap
    private static var downAt = Date.distantPast
    private static var lastTap = Date.distantPast
    private static var handsFree = false
    private static var pending: Task<Void, Never>?

    static func install() {
        NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { event in
            MainActor.assumeIsolated { handle(event) }
        }
        NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { event in
            MainActor.assumeIsolated { handle(event) }
            return event
        }
    }

    private static func handle(_ event: NSEvent) {
        let dictation = Dictation.shared
        if event.type == .keyDown {
            if fnDown { used = true }
            if event.keyCode == 53, dictation.isActive { // Esc
                handsFree = false
                dictation.cancel()
            } else if fnDown, !handsFree {
                // fn used as a modifier (fn+arrow, fn+F-key): not dictation.
                pending?.cancel()
                if dictation.isActive { dictation.cancel(quietly: true) }
            }
            return
        }
        let fn = Settings.shared.dictationKey.isDown(event.modifierFlags)
        guard fn != fnDown else { return }
        fnDown = fn
        if Settings.shared.tapToTalk { return tap(fn, command: event.modifierFlags.contains(.control)) }
        if fn {
            if handsFree {
                handsFree = false
                return dictation.stop()
            }
            let command = event.modifierFlags.contains(.control)
            if !command, Date().timeIntervalSince(lastTap) < 0.4 {
                handsFree = true
                lastTap = .distantPast
                return dictation.start(.handsFree)
            }
            downAt = Date()
            // A short wait so quick taps (and the first tap of a double-tap) don't start recording.
            pending = Task {
                try? await Task.sleep(for: .milliseconds(180))
                if !Task.isCancelled { dictation.start(command ? .command : .dictate) }
            }
        } else if !handsFree {
            pending?.cancel()
            if Date().timeIntervalSince(downAt) < 0.3 {
                lastTap = Date()
                if dictation.isActive { dictation.cancel(quietly: true) }
            } else {
                dictation.stop()
            }
        }
    }

    /// Tap mode: a quick tap starts, the next one stops. Holding the key for a shortcut (right ⌘C) does nothing.
    private static func tap(_ down: Bool, command: Bool) {
        if down {
            downAt = Date()
            used = false
            return
        }
        guard !used, Date().timeIntervalSince(downAt) < 0.4 else { return }
        let dictation = Dictation.shared
        if dictation.isActive {
            handsFree = false
            dictation.stop()
        } else {
            handsFree = true
            dictation.start(command ? .command : .handsFree)
        }
    }
}
