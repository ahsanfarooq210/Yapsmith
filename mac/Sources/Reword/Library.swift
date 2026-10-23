import AppKit
import ApplicationServices
import Security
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

    /// Whether the focused element takes typing. When it doesn't, a paste would go nowhere.
    static var canType: Bool {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let element = focused, CFGetTypeID(element) == AXUIElementGetTypeID() else { return false }
        let field = element as! AXUIElement
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(field, kAXRoleAttribute as CFString, &role)
        if let role = role as? String, [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"].contains(role) { return true }
        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue { return true }
        var ancestor: CFTypeRef? // set on editable web content, whose role is often just a group
        return AXUIElementCopyAttributeValue(field, "AXEditableAncestor" as CFString, &ancestor) == .success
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

struct Release {
    let version: String
    let page: URL
    let dmg: URL?
}

/// New versions are GitHub releases with the DMG attached; no server of ours involved.
enum Updates {
    static let repo = "noorxhk/reword-releases" // public: releases only; the code repo is private
    static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"

    /// The latest release if it's newer than this build; nil when up to date or offline.
    static func newer() async -> Release? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let page = (json["html_url"] as? String).flatMap(URL.init(string:)) else { return nil }
        let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
        guard latest.compare(version, options: .numeric) == .orderedDescending else { return nil }
        let dmg = (json["assets"] as? [[String: Any]])?
            .compactMap { $0["browser_download_url"] as? String }.first { $0.hasSuffix(".dmg") }.flatMap(URL.init(string:))
        return Release(version: latest, page: page, dmg: dmg)
    }

    /// One click: download, swap the app in place, relaunch. Downloads made by the app aren't quarantined,
    /// so there's no "Open Anyway" for updates. Anything that goes wrong falls back to the release page.
    @MainActor
    static func install(_ release: Release) async {
        guard let dmg = release.dmg else { NSWorkspace.shared.open(release.page); return }
        HUD.show("Downloading Reword \(release.version)…", .progress)
        do {
            let (file, _) = try await URLSession.shared.download(from: dmg)
            HUD.show("Installing…", .progress)
            let app = Bundle.main.bundleURL
            try await Task.detached { try replace(app, withAppIn: file) }.value
            relaunch(app)
        } catch {
            Log.add("Update to \(release.version) failed: \(error.localizedDescription)")
            HUD.show(error.localizedDescription, .error)
            NSWorkspace.shared.open(release.page)
        }
    }

    /// Mounts the DMG and replaces `installed` with the Reword.app inside, if it's signed like `installed`.
    nonisolated static func replace(_ installed: URL, withAppIn dmg: URL) throws {
        let mount = FileManager.default.temporaryDirectory.appendingPathComponent("reword-update-\(UUID())")
        try run("/usr/bin/hdiutil", ["attach", "-quiet", "-nobrowse", "-readonly", "-mountpoint", mount.path, dmg.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", "-quiet", "-force", mount.path]) }
        let new = mount.appendingPathComponent("Reword.app")
        try requireSameSigner(new, as: installed)
        // Stage next to the installed copy so the swap is a same-volume rename.
        let staged = installed.deletingLastPathComponent().appendingPathComponent(".Reword-update-\(UUID()).app")
        do {
            try FileManager.default.copyItem(at: new, to: staged)
            _ = try FileManager.default.replaceItemAt(installed, withItemAt: staged)
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw RewordError(message: "Couldn't replace Reword in \(installed.deletingLastPathComponent().path). Install the update from the release page.")
        }
    }

    /// Only builds signed with the same certificate as the installed app may replace it.
    nonisolated static func requireSameSigner(_ new: URL, as installed: URL) throws {
        var installedCode: SecStaticCode?, requirement: SecRequirement?, newCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(installed as CFURL, [], &installedCode) == errSecSuccess, let installedCode,
              SecCodeCopyDesignatedRequirement(installedCode, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCreateWithPath(new as CFURL, [], &newCode) == errSecSuccess, let newCode,
              SecStaticCodeCheckValidity(newCode, [], requirement) == errSecSuccess else {
            throw RewordError(message: "This update isn't signed like your Reword, so it wasn't installed. Get it from the release page.")
        }
    }

    @MainActor
    private static func relaunch(_ app: URL) {
        let opener = Process()
        opener.executableURL = URL(fileURLWithPath: "/bin/sh")
        opener.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", app.path] // outlives us, then opens the new copy
        try? opener.run()
        NSApp.terminate(nil)
    }

    nonisolated private static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw RewordError(message: "Couldn't open the update (\(tool) failed).") }
    }
}
