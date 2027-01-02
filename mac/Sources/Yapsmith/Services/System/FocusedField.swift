import AppKit
import ApplicationServices

/// Reads the focused text field through Accessibility, so voice cleanup knows what's already typed.
enum FocusedField {
    /// The focused text field and its whole text.
    static func current() -> (field: AXUIElement, text: String)? {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused, CFGetTypeID(element) == AXUIElementGetTypeID() else { return nil }
        let field = element as! AXUIElement
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, kAXValueAttribute as CFString, &value) == .success,
              let text = value as? String else { return nil }
        return (field, text)
    }

    /// Chromium and Electron apps (Claude, Slack, VS Code, Discord…) keep their accessibility tree off until a client
    /// asks for it, and until then their text boxes look like nothing. Wispr Flow asks the same way; other apps ignore it.
    static func wakeAccessibility() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(app.processIdentifier), "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    /// Whether a paste would land somewhere. Only a focused element that is clearly not text says no: when macOS reports
    /// no focus at all (some apps don't support accessibility), the paste goes ahead as it always did.
    static var canType: Bool {
        wakeAccessibility()
        let app = NSWorkspace.shared.frontmostApplication
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused, CFGetTypeID(element) == AXUIElementGetTypeID() else {
            let finder = app?.bundleIdentifier == "com.apple.finder" // the desktop: truly nowhere to type
            Log.add("Focus unknown in \(app?.localizedName ?? "?"): \(finder ? "offer to copy" : "paste anyway")")
            return !finder
        }
        let field = element as! AXUIElement
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(field, kAXRoleAttribute as CFString, &role)
        if let role = role as? String, [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"].contains(role) { return true }
        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue { return true }
        var ancestor: CFTypeRef? // set on editable web content, whose role is often just a group
        if AXUIElementCopyAttributeValue(field, "AXEditableAncestor" as CFString, &ancestor) == .success { return true }
        Log.add("Not a text box in \(app?.localizedName ?? "?"): \(role as? String ?? "no role")")
        return false
    }

    static func textBeforeCursor(limit: Int = 400) -> String? {
        guard let (field, text) = current(), !text.isEmpty else { return nil }
        var rangeValue: CFTypeRef?
        var range = CFRange(location: text.utf16.count, length: 0)
        if AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
           let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID() {
            AXValueGetValue(rangeValue as! AXValue, .cfRange, &range)
        }
        return before(range.location, in: text, limit: limit)
    }

    /// Apps report -1 when they don't know where the cursor is; then it counts as the end.
    static func before(_ location: Int, in text: String, limit: Int) -> String {
        let end = text.utf16.count
        let cursor = String.Index(utf16Offset: location < 0 ? end : min(location, end), in: text)
        return String(text[..<cursor].suffix(limit))
    }
}
