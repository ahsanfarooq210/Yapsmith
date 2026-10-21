import AppKit
import ApplicationServices
import ServiceManagement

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

struct AppStyle: Codable, Identifiable, Hashable {
    var id = UUID()
    var app: String
    var tone: Tone
    var script: Script
}

/// Dictionary words, snippets and per-app styles, kept in UserDefaults.
@MainActor
final class Library: ObservableObject {
    static let shared = Library()
    private let defaults = UserDefaults.standard

    @Published var words: [String] { didSet { save(words, "words") } }
    @Published var snippets: [Snippet] { didSet { save(snippets, "snippets") } }
    @Published var styles: [AppStyle] { didSet { save(styles, "styles") } }

    private init() {
        words = Self.load("words") ?? []
        snippets = Self.load("snippets") ?? []
        styles = Self.load("styles") ?? [
            AppStyle(app: "Slack", tone: .casual, script: .auto),
            AppStyle(app: "WhatsApp", tone: .casual, script: .romanUrdu),
            AppStyle(app: "Mail", tone: .professional, script: .english),
            AppStyle(app: "Cursor", tone: .asSpoken, script: .english),
        ]
    }

    func style(for app: String) -> AppStyle? {
        let app = Self.appName(app)
        return styles.first { Self.appName($0.app).caseInsensitiveCompare(app) == .orderedSame }
    }

    /// macOS puts invisible direction marks in some app names (WhatsApp is "\u{200E}WhatsApp"), which break matching.
    nonisolated static func appName(_ name: String?) -> String {
        (name ?? "Unknown app").trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{200E}\u{200F}\u{202A}\u{202C}")))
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
    static func textBeforeCursor(limit: Int = 400) -> String? {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused, CFGetTypeID(element) == AXUIElementGetTypeID() else { return nil }
        let field = element as! AXUIElement
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, kAXValueAttribute as CFString, &value) == .success,
              let text = value as? String, !text.isEmpty else { return nil }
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

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}

/// New versions are published as GitHub releases (the DMG is attached there); no server of ours involved.
enum Updates {
    static let repo = "noorxhk/reword"

    /// The latest release if it's newer than this build; nil when up to date or offline.
    static func newer() async -> (version: String, page: URL)? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let page = (json["html_url"] as? String).flatMap(URL.init(string:)) else { return nil }
        let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
        let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        return latest.compare(current, options: .numeric) == .orderedDescending ? (latest, page) : nil
    }
}
