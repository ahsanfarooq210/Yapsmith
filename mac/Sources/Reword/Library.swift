import AppKit
import ApplicationServices
import ServiceManagement

/// A dictation with no text box to type into, kept so it isn't lost.
struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date.now
    var text: String
    var app: String
}

struct Snippet: Codable, Identifiable, Hashable {
    var id = UUID()
    var trigger: String
    var text: String
}

enum Tone: String, Codable, CaseIterable {
    case asSpoken = "As spoken", casual = "Casual", professional = "Professional", formal = "Formal"
}

enum Script: String, Codable, CaseIterable {
    case auto = "Same as spoken", english = "English", romanUrdu = "Roman Urdu", urdu = "Urdu script"

    var instruction: String {
        switch self {
        case .auto: "Keep the language the user spoke."
        case .english: "Write it in English, translating if needed."
        case .romanUrdu: "Write it in Roman Urdu: Urdu in Latin letters, the way people type in chats."
        case .urdu: "Write it in Urdu script."
        }
    }
}

/// How much the AI may change a dictation. No level summarizes: every point the speaker made stays.
enum CleanupLevel: String, Codable, CaseIterable {
    case light = "Light", balanced = "Balanced", polished = "Polished"

    var detail: String {
        switch self {
        case .light: "Your words as you said them, minus fillers and stutters"
        case .balanced: "Also fixes take-backs like “scratch that” and spoken lists"
        case .polished: "Also smooths the grammar so it reads well"
        }
    }
}

struct AppStyle: Codable, Identifiable, Hashable {
    var id = UUID()
    var app: String
    var tone: Tone
    var script: Script
    var level: CleanupLevel? = nil // nil: the level chosen in Settings; styles saved before levels decode to nil
}

/// Dictionary words, snippets and per-app styles, kept in UserDefaults.
@MainActor
final class Library: ObservableObject {
    static let shared = Library()
    private let defaults = UserDefaults.standard

    @Published var words: [String] { didSet { save(words, "words") } }
    @Published var snippets: [Snippet] { didSet { save(snippets, "snippets") } }
    @Published var styles: [AppStyle] { didSet { save(styles, "styles") } }
    @Published var notes: [Note] { didSet { save(notes, "notes") } }

    private init() {
        words = Self.load("words") ?? []
        snippets = Self.load("snippets") ?? []
        notes = Self.load("notes") ?? []
        styles = Self.load("styles") ?? [
            AppStyle(app: "Slack", tone: .casual, script: .auto),
            AppStyle(app: "WhatsApp", tone: .casual, script: .romanUrdu),
            AppStyle(app: "Mail", tone: .professional, script: .english),
            AppStyle(app: "Cursor", tone: .asSpoken, script: .english),
        ]
    }

    /// Coding and AI tools, where "forward slash" means "/" and a branch name must stay a branch name.
    nonisolated static let codingApps: Set<String> = [
        "terminal", "iterm", "iterm2", "warp", "ghostty", "alacritty", "kitty", "wezterm", "hyper", "tabby",
        "code", "visual studio code", "cursor", "windsurf", "zed", "xcode", "nova", "sublime text", "bbedit", "textmate",
        "intellij idea", "pycharm", "webstorm", "goland", "rider", "clion", "phpstorm", "rubymine", "android studio", "fleet",
        "claude", "chatgpt", "codex", "github desktop", "tower", "fork", "sourcetree", "postman", "insomnia", "tableplus",
    ]

    nonisolated static func isCodingApp(_ app: String) -> Bool { codingApps.contains(appName(app).lowercased()) }

    func style(for app: String) -> AppStyle? {
        let app = Self.appName(app)
        return styles.first { Self.appName($0.app).caseInsensitiveCompare(app) == .orderedSame }
    }

    /// macOS puts invisible direction marks in some app names (WhatsApp is "\u{200E}WhatsApp"), which break matching.
    nonisolated static func appName(_ name: String?) -> String {
        (name ?? "Unknown app").trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{200E}\u{200F}\u{202A}\u{202C}")))
    }

    /// Snippet text with its variables filled in: {date}, {time}, {day}, {clipboard} and {name}.
    nonisolated static func fill(_ text: String, now: Date = .now, clipboard: String? = NSPasteboard.general.string(forType: .string),
                                 name: String = NSFullUserName()) -> String {
        [("{date}", now.formatted(date: .long, time: .omitted)), ("{time}", now.formatted(date: .omitted, time: .shortened)),
         ("{day}", now.formatted(.dateTime.weekday(.wide))), ("{clipboard}", clipboard ?? ""), ("{name}", name)]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// Replaces each trigger phrase (whole words, any case) with its snippet text.
    nonisolated static func expand(_ text: String, with snippets: [Snippet]) -> String {
        snippets.reduce(text) { result, snippet in
            let trigger = snippet.trigger.trimmingCharacters(in: .whitespaces)
            guard !trigger.isEmpty else { return result }
            let pattern = "\\b\(NSRegularExpression.escapedPattern(for: trigger))\\b[.!]?"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return result }
            return regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result),
                                                  withTemplate: NSRegularExpression.escapedTemplate(for: snippet.text))
        }
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}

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
        let cursor = String.Index(utf16Offset: min(range.location, text.utf16.count), in: text)
        return String(text[..<cursor].suffix(limit))
    }
}

/// Learns names the user fixes by hand: dictate "Ahmed", retype it as "Ahmad", and "Ahmad" joins the Dictionary.
@MainActor
enum DictionaryLearning {
    /// Watches the field for 30 seconds after a dictation is pasted. `before` is the field's text just before the paste.
    static func watch(pasted: String, before: String) async {
        let pastedState = FocusedField.current()?.text
        var previous = pastedState
        for _ in 0..<15 {
            try? await Task.sleep(for: .seconds(2))
            let now = FocusedField.current()?.text
            // Only judge an edit once it has stopped changing, so a half-typed word isn't learned.
            if let now, now == previous, now != pastedState, let word = correction(pasted: pasted, before: before, after: now) {
                if !Library.shared.words.contains(word) {
                    Library.shared.words.append(word)
                    Log.add("Learned \"\(word)\" into the Dictionary")
                    HUD.show("Added “\(word)” to Dictionary", .done)
                }
                return
            }
            previous = now
        }
    }

    /// The word typed over a dictated one, when exactly one word changed and it's spelled much the same.
    nonisolated static func correction(pasted: String, before: String, after: String) -> String? {
        func words(_ text: String) -> Set<String> {
            Set(text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty })
        }
        let removed = words(pasted).subtracting(words(after))
        let added = words(after).subtracting(words(before + " " + pasted))
        guard removed.count == 1, added.count == 1, let old = removed.first, let new = added.first,
              new.count >= 3, !old.hasPrefix(new) else { return nil } // a prefix is a word still being typed or deleted
        return distance(old.lowercased(), new.lowercased()) <= max(2, old.count / 3) ? new : nil
    }

    /// Edit distance between two words.
    nonisolated static func distance(_ a: String, _ b: String) -> Int {
        let b = Array(b)
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var next = [i + 1]
            for (j, y) in b.enumerated() { next.append(min(row[j + 1] + 1, next[j] + 1, row[j] + (x == y ? 0 : 1))) }
            row = next
        }
        return row[b.count]
    }
}

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
