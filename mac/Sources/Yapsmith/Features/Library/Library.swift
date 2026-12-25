import AppKit
import Combine

/// Dictionary words, snippets and per-app styles, kept in UserDefaults.
@MainActor
final class Library: ObservableObject {
    static let shared = Library()
    private let defaults = UserDefaults.app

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

    /// How a dictation in `app` will come out: its style, unless "Write in" overrides the language or nothing can restyle it.
    func outcome(in app: String) -> (tone: Tone, script: Script) {
        let settings = Settings.shared, style = style(for: app)
        guard settings.cleanUpVoice, settings.hasKey, !settings.offlineMode else { return (.asSpoken, .auto) }
        return (style?.tone ?? .asSpoken, settings.writeIn ?? style?.script ?? .auto)
    }

    /// macOS puts invisible direction marks in some app names (WhatsApp is "\u{200E}WhatsApp"), which break matching.
    nonisolated static func appName(_ name: String?) -> String {
        (name ?? "Unknown app").trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{200E}\u{200F}\u{202A}\u{202C}")))
    }

    /// Snippet text with its variables filled in: {date}, {time}, {day}, {clipboard} and {name}.
    nonisolated static func fill(_ text: String, now: Date = .now, clipboard: String? = NSPasteboard.general.string(forType: .string),
                                 name: String) -> String {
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
        UserDefaults.app.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
