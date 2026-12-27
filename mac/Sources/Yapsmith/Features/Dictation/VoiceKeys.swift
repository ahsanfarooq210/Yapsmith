import AppKit

/// The key that starts dictation. The right-hand modifiers are for keyboards without fn.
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

    /// Whether to keep this key from macOS, which would open the emoji picker: fn itself (63), and the separate
    /// 🌐 key press (179) macOS can send for a tap on it.
    func swallows(_ keyCode: Int64) -> Bool { self == .fn && (keyCode == 63 || keyCode == 179) }
}

/// Watches the dictation key everywhere. Needs Accessibility, which Yapsmith already asks for.
@MainActor
enum VoiceKeys {
    private static var fnDown = false
    private static var used = false // another key went down while the dictation key was held: a shortcut, not a tap
    private static var downAt = Date.distantPast
    private static var lastTap = Date.distantPast
    private static var handsFree: Bool { Dictation.shared.isHandsFree }
    private static var pending: Task<Void, Never>?

    nonisolated(unsafe) private static var tap: CFMachPort?
    /// fn reaches only Yapsmith, whatever System Settings has it do.
    static var ownsFn: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    static func install() {
        captureFn()
        NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { event in
            MainActor.assumeIsolated { handle(event) }
        }
        NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { event in
            MainActor.assumeIsolated { handle(event) }
            return event
        }
    }

    /// Takes fn before macOS sees it; the monitors above can only watch. Fails until Accessibility is on, so call it again then.
    static func captureFn() {
        guard !ownsFn else { return }
        if let tap { CFMachPortInvalidate(tap) } // turned off along with Accessibility
        let events: [CGEventType] = [.flagsChanged, .keyDown, .keyUp]
        tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: events.reduce(0) { $0 | 1 << $1.rawValue }, callback: { @Sendable _, type, event, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = VoiceKeys.tap, TextBridge.isTrusted(prompt: false) { CGEvent.tapEnable(tap: tap, enable: true) }
                return nil
            }
            let key = event.getIntegerValueField(.keyboardEventKeycode)
            guard key == 63 || key == 179, // before the settings, which needn't be read for every letter typed
                  (DictationKey(rawValue: UserDefaults.app.string(forKey: "dictationKey") ?? "") ?? .fn).swallows(key)
            else { return Unmanaged.passUnretained(event) }
            if type == .flagsChanged { // the monitors won't get it now
                DispatchQueue.main.async { if let event = NSEvent(cgEvent: event) { VoiceKeys.handle(event) } }
            }
            return nil
        }, userInfo: nil)
        guard tap != nil else { return }
        // Every key typed on the Mac waits for the tap, so it gets a thread that's never busy.
        let thread = Thread {
            guard let tap = VoiceKeys.tap, let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return }
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    private static func handle(_ event: NSEvent) {
        let dictation = Dictation.shared
        if event.type == .keyDown {
            if fnDown { used = true }
            if event.keyCode == 53, dictation.isActive { // Esc
                dictation.cancel()
            } else if fnDown, !handsFree {
                // fn used as a modifier (fn+arrow, fn+F-key): not dictation.
                pending?.cancel()
                if dictation.isActive { dictation.cancel(quietly: true) }
            }
            return
        }
        let key = Settings.shared.dictationKey
        if key == .fn {
            guard event.keyCode == 63 else { return } // another modifier, pressed while fn is held
            // Accessibility came on after launch. On release, so macOS doesn't see a press that never ends.
            if !key.isDown(event.modifierFlags) { captureFn() }
        }
        let fn = key.isDown(event.modifierFlags)
        guard fn != fnDown else { return }
        fnDown = fn
        if Settings.shared.tapToTalk { return tap(fn, command: event.modifierFlags.contains(.control)) }
        if fn {
            if handsFree { return dictation.stop() }
            let command = event.modifierFlags.contains(.control)
            if !command, Date().timeIntervalSince(lastTap) < 0.4 {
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
            dictation.stop()
        } else {
            dictation.start(command ? .command : .handsFree)
        }
    }
}
