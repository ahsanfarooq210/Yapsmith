import Foundation
import FoundationModels
import Security

struct Action: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let instruction: String
    var detail: String? = nil // one line under it in the palette

    static let rewrite: [Action] = [
        .init(id: "rephrase", title: "Rephrase", symbol: "arrow.triangle.2.circlepath", instruction: "Rephrase it with fresh wording. Keep the meaning, length and tone.", detail: "Fresh wording, same meaning"),
        .init(id: "shorten", title: "Shorten", symbol: "arrow.down.right.and.arrow.up.left", instruction: "Make it noticeably shorter. Keep every key point.", detail: "Keep every key point"),
        .init(id: "formalize", title: "Formalize", symbol: "textformat", instruction: "Make it formal and professional.", detail: "Formal and professional"),
        .init(id: "expand", title: "Expand", symbol: "arrow.up.left.and.arrow.down.right", instruction: "Expand it with a little more detail and context. Do not invent facts.", detail: "A little more detail"),
        .init(id: "grammar", title: "Fix grammar", symbol: "checkmark", instruction: "Fix grammar, spelling and punctuation only. Change nothing else.", detail: "Spelling and punctuation only"),
        .init(id: "bullets", title: "Bullet points", symbol: "list.bullet", instruction: "Turn it into short, clear bullet points.", detail: "Short, clear bullets"),
        .init(id: "summarize", title: "Summarize", symbol: "text.append", instruction: "Summarize it in one or two sentences.", detail: "One or two sentences"),
    ]
    static let tones = ["Professional", "Friendly", "Confident", "Polite", "Persuasive", "Empathetic"].map {
        Action(id: "tone-\($0)", title: $0, symbol: "", instruction: "Rewrite it in a \($0.lowercased()) tone.")
    }
    static let languages: [Action] = [
        .init(id: "to-english", title: "Roman Urdu → English", symbol: "character.book.closed", instruction: "Translate it into natural, fluent English. The input may be Roman Urdu, Urdu or Hinglish."),
        .init(id: "to-urdu", title: "English → Urdu", symbol: "character.book.closed", instruction: "Translate it into natural Urdu written in Urdu script."),
    ]
    /// Wispr Flow's Prompt Engineer works English to English; this one also takes Roman Urdu or Urdu and writes English.
    static let promptEngineer = Action(id: "prompt", title: "Turn into a prompt", symbol: "terminal",
        instruction: "Turn this into a clear prompt for an AI coding agent such as Claude Code, Cursor or Codex. Start with one line saying what to build or fix. Then short sections: Context, Requirements (bullets), Constraints, and Done when. Keep every detail the user gave: names, files, numbers, errors and their priorities. Don't invent requirements, files or tools they didn't mention; if something important is missing, list it under Open questions.",
        detail: "A brief for a coding agent")
    static let reply = Action(id: "reply", title: "Reply to it", symbol: "arrowshape.turn.up.left",
        instruction: "Write the user's reply to this message: friendly, to the point, in the same language and script as the message. Only the reply, no greeting line unless the message has one.",
        detail: "A reply in the same language")
    static let extras = [promptEngineer, reply]
    /// ⌥8: one key both ways. English goes to the script "Write in" points at (Roman Urdu unless it's Urdu script).
    @MainActor static var translate: Action {
        let urdu = Settings.shared.writeIn == .urdu ? "Urdu script" : "Roman Urdu: Urdu in Latin letters, the way people type in chats"
        return Action(id: "translate", title: "Translate", symbol: "character.book.closed",
                      instruction: "Translate it. If it's in English, write it in \(urdu). If it's in Urdu, Roman Urdu or Hinglish, write it in natural, fluent English. Only the translation.")
    }

    static func custom(_ text: String) -> Action {
        .init(id: "custom", title: "Custom", symbol: "sparkles", instruction: text)
    }
}

enum Length: Int, CaseIterable {
    case shorter, same, longer
    var label: String { ["Shorter", "Same", "Longer"][rawValue] }
    var hint: String { ["Make the result shorter than the input.", "", "Make the result a bit longer than the input."][rawValue] }
}

struct YapsmithError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// AI services with a free key and an OpenAI-style API. The user brings their own key; Yapsmith has no server.
enum Provider: String, CaseIterable, Identifiable {
    case groq, gemini, openRouter, custom
    var id: Self { self }

    var name: String {
        switch self {
        case .gemini: "Google Gemini"
        case .groq: "Groq"
        case .openRouter: "OpenRouter"
        case .custom: "Other (OpenAI-compatible)"
        }
    }

    var hint: String {
        switch self {
        case .gemini: "Best with Urdu. Free key with a Google account."
        case .groq: "Fastest replies. Free key, no card."
        case .openRouter: "Many free models, including DeepSeek and Gemma."
        case .custom: "Any service with an OpenAI-style API: paste its base URL."
        }
    }
    /// The services Get started offers, with "Name · why" labels.
    static let free: [Provider] = [.gemini, .groq, .openRouter]
    var tagline: String? {
        switch self {
        case .gemini: "best with Urdu"
        case .groq: "fastest"
        case .openRouter, .custom: nil
        }
    }

    /// Where the user gets a free key.
    var keyPage: URL? {
        switch self {
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .groq: URL(string: "https://console.groq.com/keys")
        case .openRouter: URL(string: "https://openrouter.ai/keys")
        case .custom: nil
        }
    }

    /// Debug builds only: --dictation-test can point Groq somewhere unreachable, to test a VPN or a dropped connection.
    /// Never in a release, where any program could launch Yapsmith with it and be sent the user's key.
    private static var groqURL: String {
        #if DEBUG
        if CommandLine.arguments.contains("--dictation-test"), let url = ProcessInfo.processInfo.environment["YAPSMITH_TEST_GROQ_URL"] { return url }
        #endif
        return "https://api.groq.com/openai/v1/"
    }

    var baseURL: String {
        switch self {
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai/"
        case .groq: Self.groqURL
        case .openRouter: "https://openrouter.ai/api/v1/"
        case .custom: Settings.shared.customURL.hasSuffix("/") ? Settings.shared.customURL : Settings.shared.customURL + "/"
        }
    }

    /// Picked when the user hasn't chosen one; "Load models" replaces it with what the key can really use.
    var fallbackModel: String {
        switch self {
        case .gemini: "gemini-2.5-flash"
        case .groq: "openai/gpt-oss-120b"
        case .openRouter: "minimax/minimax-m3.1-flash:free"
        case .custom: ""
        }
    }

    /// Best first, matched as substrings of the live model list.
    var preferred: [String] {
        switch self {
        case .gemini: ["flash"]
        case .groq: ["gpt-oss-120b", "gpt-oss-20b", "qwen"]
        case .openRouter: ["minimax-m3.1-flash:free", "gemma-4-31b-it:free", "deepseek", ":free"]
        case .custom: []
        }
    }
}

final class Settings: ObservableObject {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    @Published var provider: Provider {
        didSet {
            defaults.set(provider.rawValue, forKey: "provider")
            apiKey = Keychain.read(provider.rawValue)
            model = defaults.string(forKey: "model.\(provider.rawValue)") ?? ""
        }
    }
    @Published var apiKey: String { didSet { Keychain.save(apiKey, for: provider.rawValue) } }
    @Published var model: String { didSet { defaults.set(model, forKey: "model.\(provider.rawValue)") } }
    @Published var customURL: String { didSet { defaults.set(customURL, forKey: "customURL") } }
    @Published var showVersions: Bool { didSet { defaults.set(showVersions, forKey: "showVersions") } }
    @Published var devMode: Bool { didSet { defaults.set(devMode, forKey: "devMode") } } // read by Log
    @Published var showRestingBar: Bool { didSet { defaults.set(showRestingBar, forKey: "showRestingBar") } }
    @Published var toneNotes: String { didSet { defaults.set(toneNotes, forKey: "toneNotes") } }
    @Published var voiceLocale: String { didSet { defaults.set(voiceLocale, forKey: "voiceLocale") } }
    @Published var micID: Int { didSet { defaults.set(micID, forKey: "micID") } } // 0 = system default
    @Published var boostQuietVoice: Bool { didSet { defaults.set(boostQuietVoice, forKey: "boostQuietVoice") } }
    @Published var cleanUpVoice: Bool { didSet { defaults.set(cleanUpVoice, forKey: "cleanUpVoice") } }
    /// Nothing leaves the Mac: rewrites and cleanup use Apple's on-device model instead of the cloud key.
    @Published var offlineMode: Bool { didSet { defaults.set(offlineMode, forKey: "offlineMode") } }
    @Published var cleanupLevel: CleanupLevel { didSet { defaults.set(cleanupLevel.rawValue, forKey: "cleanupLevel") } }
    /// "Write in" from the menu bar or ⌥7: one switch for every app. nil follows each app's style.
    @Published var writeIn: Script? { didSet { defaults.set(writeIn?.rawValue, forKey: "writeIn") } }
    static let writeInChoices: [Script?] = [nil, .romanUrdu, .urdu, .english, .auto]

    nonisolated static func writeInTitle(_ script: Script?) -> String {
        script.map { $0 == .auto ? "As spoken" : $0.rawValue } ?? "Each app's style"
    }

    /// ⌥7 steps through the ones people switch between; "As spoken" stays in the menu.
    nonisolated static func nextWriteIn(after script: Script?) -> Script? {
        let cycle: [Script?] = [nil, .romanUrdu, .urdu, .english]
        return cycle[((cycle.firstIndex(of: script) ?? 0) + 1) % cycle.count]
    }
    /// What {name} types in snippets; empty uses the Mac account's full name.
    @Published var userName: String { didSet { defaults.set(userName, forKey: "userName") } }
    var name: String { userName.trimmingCharacters(in: .whitespaces).isEmpty ? NSFullUserName() : userName }
    /// The medal animation when an award is earned.
    @Published var celebrate: Bool { didSet { defaults.set(celebrate, forKey: "celebrate") } }
    /// A Monday notification with last week's numbers. Off until the user turns it on.
    @Published var weeklyRecap: Bool { didSet { defaults.set(weeklyRecap, forKey: "weeklyRecap") } }
    @Published var dictationKey: DictationKey { didSet { defaults.set(dictationKey.rawValue, forKey: "dictationKey") } }
    /// Tap to start and tap again to stop, instead of holding the key while talking.
    @Published var tapToTalk: Bool { didSet { defaults.set(tapToTalk, forKey: "tapToTalk") } }
    /// "hold fn" or "tap right ⌥": how to start dictating, for hints around the app.
    var dictationHint: String { (tapToTalk ? "tap " : "hold ") + dictationKey.label }
    @Published var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } } // applied by AppDelegate

    var hasKey: Bool { !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// Rewrites work with a cloud key, or on this Mac in Offline mode.
    var canRewrite: Bool { hasKey || offlineMode }
    /// What the palette, Home and the menu bar say is doing the AI work.
    var aiLabel: String { offlineMode ? "On this Mac · offline" : hasKey ? "\(provider.name) · \(activeModel)" : "No AI key" }
    var activeModel: String { model.isEmpty || Self.retired.contains(model) ? provider.fallbackModel : model }
    /// Groq shut these down on 2026-08-16; a key tested before then may still have one saved.
    private static let retired: Set = ["llama-3.3-70b-versatile", "llama-3.1-8b-instant"]

    private init() {
        // Urdu + English by default: Apple's Urdu model hears English and mixed speech too; the English one mangles Urdu.
        defaults.register(defaults: ["showVersions": true, "voiceLocale": "ur-IN", "boostQuietVoice": true, "cleanUpVoice": true, "showRestingBar": true])
        // Groq is the fastest for dictation. Gemini was the default before, so a Gemini key saved then keeps Gemini.
        let provider = Provider(rawValue: defaults.string(forKey: "provider") ?? "")
            ?? (Keychain.read(Provider.gemini.rawValue).isEmpty ? .groq : .gemini)
        self.provider = provider
        apiKey = Keychain.read(provider.rawValue)
        model = defaults.string(forKey: "model.\(provider.rawValue)") ?? ""
        customURL = defaults.string(forKey: "customURL") ?? ""
        voiceLocale = defaults.string(forKey: "voiceLocale") ?? "ur-IN"
        micID = defaults.integer(forKey: "micID")
        boostQuietVoice = defaults.bool(forKey: "boostQuietVoice")
        cleanUpVoice = defaults.bool(forKey: "cleanUpVoice")
        cleanupLevel = CleanupLevel(rawValue: defaults.string(forKey: "cleanupLevel") ?? "") ?? .balanced
        offlineMode = defaults.bool(forKey: "offlineMode")
        writeIn = defaults.string(forKey: "writeIn").flatMap(Script.init)
        showVersions = defaults.bool(forKey: "showVersions")
        devMode = defaults.bool(forKey: "devMode")
        showRestingBar = defaults.bool(forKey: "showRestingBar")
        toneNotes = defaults.string(forKey: "toneNotes") ?? ""
        appearance = Appearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
        dictationKey = DictationKey(rawValue: defaults.string(forKey: "dictationKey") ?? "") ?? .fn
        tapToTalk = defaults.bool(forKey: "tapToTalk")
        weeklyRecap = defaults.bool(forKey: "weeklyRecap")
        celebrate = defaults.object(forKey: "celebrate") as? Bool ?? true
        userName = defaults.string(forKey: "userName") ?? ""
    }
}

/// One key per provider in the login Keychain.
enum Keychain {
    // Dev runs (--live-test, --voice-test, --snapshot…) never touch the user's keys, not even to read:
    // a read from a differently signed binary makes macOS ask for the login password.
    static var disabled = !CommandLine.arguments.contains("--dictation-test") && CommandLine.arguments.dropFirst().contains { $0.hasPrefix("--") } // that one runs as the signed app

    private static let service = "io.github.ahsanfarooq210.yapsmith.ai"

    private static func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    /// Yapsmith was called Reword, under two bundle IDs. On the first launch its settings, history and keys come along
    /// once, found by name (`*.reword.plist`, `*.reword.ai`); Reword's last ID wins over the one before it.
    static func migrateOldInstall() {
        let lastID = "io.github.noorxhk.reword"
        let defaults = UserDefaults.standard
        guard !disabled, !defaults.bool(forKey: "migrated") else { return }
        defaults.set(true, forKey: "migrated")
        let prefs = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Preferences")
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: prefs.path)) ?? []).filter { $0.hasSuffix(".reword.plist") }
        for file in files.sorted(by: { a, b in a == "\(lastID).plist" && a != b }) {
            for (key, value) in defaults.persistentDomain(forName: String(file.dropLast(6))) ?? [:] where defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }
        // Copied, not moved, so Reword still works if it's kept.
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let history = support.appendingPathComponent("Yapsmith/history.json")
        try? FileManager.default.createDirectory(at: history.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.copyItem(at: support.appendingPathComponent("Reword/history.json"), to: history) // fails if there's one already
        var found: AnyObject?
        let list: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecMatchLimit: kSecMatchLimitAll, kSecReturnAttributes: true]
        guard SecItemCopyMatching(list as CFDictionary, &found) == errSecSuccess else { return }
        let service = { (item: [String: Any]) in item[kSecAttrService as String] as? String ?? "" }
        for item in (found as? [[String: Any]] ?? []).sorted(by: { a, b in service(a) == "\(lastID).ai" && service(b) != service(a) }) {
            let old = service(item)
            guard old.hasSuffix(".reword.ai"), let account = item[kSecAttrAccount as String] as? String, read(account).isEmpty else { continue }
            // Never ask for the login password over this: a key that can't be read quietly is typed in again.
            let get: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: old, kSecAttrAccount: account,
                                        kSecReturnData: true, kSecUseAuthenticationUI: kSecUseAuthenticationUISkip]
            var data: AnyObject?
            if SecItemCopyMatching(get as CFDictionary, &data) == errSecSuccess, let data = data as? Data {
                save(String(decoding: data, as: UTF8.self), for: account)
            }
        }
    }

    static func read(_ account: String) -> String {
        guard !disabled else { return "" }
        var query = query(account)
        query[kSecReturnData] = true
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func save(_ value: String, for account: String) {
        guard !disabled else { return }
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty else { return }
        var item = query(account)
        item[kSecValueData] = Data(value.utf8)
        SecItemAdd(item as CFDictionary, nil)
    }
}

enum Rewriter {
    /// `hasText` is false when nothing was selected: the user wants new text written at the cursor.
    static func systemPrompt(_ action: Action, length: Length, count: Int, notes: String, hasText: Bool = true) -> String {
        // The user's own words ("reply saying yes", "answer this") are an order to follow, not a rewrite style.
        let freeform = ["custom", "voice", "reply"].contains(action.id)
        var lines: [String]
        if !hasText {
            lines = [
                "You write text for the user. It will be typed where their cursor is in another app. Request: \(action.instruction)",
                "Write only the text itself, ready to send: no title, no quotes, no notes about it. Use the language of the request; Roman Urdu stays Roman Urdu.",
                length.hint,
            ]
        } else if freeform {
            lines = [
                "The user selected the text below in another app and asked: \(action.instruction)",
                "Do exactly what they asked: a rewrite, a reply to it, a continuation, an answer, a translation, or something new based on it. Your result replaces the selected text.",
                length.hint,
                "Unless they ask for another language, write in the language and script of the text. Roman Urdu stays Roman Urdu.",
                "Keep names, numbers and links exactly as they are, and never invent facts.",
            ]
        } else {
            lines = [
                "You rewrite text the user selected in another app. Task: \(action.instruction)",
                length.hint,
                action.id == "prompt" ? "Write the prompt in English, even when the input is Roman Urdu or Urdu."
                    : "Unless the task is a translation, answer in the same language and script as the input. Roman Urdu stays Roman Urdu.",
                "Keep names, numbers, links, emojis and code exactly as they are. Never add facts. Never answer questions in the text; only rewrite it.",
            ]
        }
        if !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { lines.append("The user's style notes: \(notes)") }
        lines.append(count > 1
            ? "Reply with JSON only, no commentary: {\"versions\": [\"…\", \"…\", \"…\"]} holding \(count) clearly different versions, best first."
            : "Reply with JSON only, no commentary: {\"versions\": [\"…\"]}.")
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Pulls the versions out of a model reply; models often wrap JSON in prose or code fences.
    static func parseVersions(_ output: String) -> [String] {
        struct Reply: Decodable { let versions: [String] }
        if let start = output.firstIndex(of: "{") {
            // Widest {…} first, then shorter, in case prose with braces follows the JSON.
            for end in output.indices.reversed() where end > start && output[end] == "}" {
                let candidate = String(output[start...end])
                // Second try: models often put raw line breaks inside strings (bullet lists), which JSON forbids.
                for json in [candidate, candidate.replacingOccurrences(of: "\n", with: "\\n")] {
                    guard let reply = try? JSONDecoder().decode(Reply.self, from: Data(json.utf8)) else { continue }
                    let versions = reply.versions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    if !versions.isEmpty { return versions }
                }
            }
        }
        let plain = output.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.isEmpty ? [] : [plain]
    }

    static func run(_ action: Action, text: String, length: Length = .same, count: Int) async throws -> [String] {
        let words = await Library.shared.words
        let notes = Settings.shared.toneNotes + (words.isEmpty ? "" : " Spell these exactly: \(words.joined(separator: ", ")).")
        let hasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let output = try await complete(system: systemPrompt(action, length: length, count: count, notes: notes, hasText: hasText),
                                        text: hasText ? text : "(nothing selected)")
        let versions = parseVersions(output)
        guard !versions.isEmpty else { throw YapsmithError(message: "The AI sent back nothing. Try again.") }
        return Array(versions.prefix(count)) // models sometimes send more than asked
    }

    /// One model call with the user's own key, straight to their provider.
    static func complete(system: String, text: String, timeout: TimeInterval = 60) async throws -> String {
        let settings = Settings.shared
        if settings.offlineMode { return try await onDevice(system: system, text: text) }
        guard settings.hasKey else { throw YapsmithError(message: "Add a free AI key in Settings › AI to use this.") }
        let provider = settings.provider, model = settings.activeModel
        guard let url = URL(string: provider.baseURL + "chat/completions"), url.host != nil else {
            throw YapsmithError(message: "The AI address in Settings › AI isn't valid.")
        }
        var body: [String: Any] = ["messages": [["role": "system", "content": system], ["role": "user", "content": text]]]
        // OpenRouter's free models are flaky and each has its own daily cap; fall back to another free one.
        // Elsewhere the model stays exact.
        if provider == .openRouter, model.hasSuffix(":free") {
            body["models"] = [model, model.contains("minimax") ? "google/gemma-4-31b-it:free" : "minimax/minimax-m3.1-flash:free"]
        } else {
            body["model"] = model
        }
        // gpt-oss thinks before answering; low effort keeps short jobs like dictation cleanup fast.
        if provider == .groq, model.contains("gpt-oss") { body["reasoning_effort"] = "low" }
        var request = authorized(url, key: settings.apiKey, timeout: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let json = try await send(request, provider: provider)
        let usage = json["usage"] as? [String: Any]
        Log.add("Model \(json["model"] ?? model), tokens in \(usage?["prompt_tokens"] ?? "?") out \(usage?["completion_tokens"] ?? "?")")
        let message = (json["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any]
        guard let output = message?["content"] as? String, !output.isEmpty else {
            throw YapsmithError(message: "\(provider.name) sent back nothing. Try again, or pick another model in Settings › AI.")
        }
        return output
    }

    /// Offline mode's model: Apple's, on this Mac. Slower and simpler than the cloud, but nothing leaves the Mac.
    static func onDevice(system: String, text: String) async throws -> String {
        guard case .available = SystemLanguageModel.default.availability else {
            throw YapsmithError(message: "Offline mode needs Apple Intelligence. Turn it on in System Settings › Apple Intelligence & Siri.")
        }
        Log.add("On-device model: \(text.count) characters")
        do { return try await LanguageModelSession(instructions: system).respond(to: text).content } catch {
            throw YapsmithError(message: "The on-device model couldn't do this: \(error.localizedDescription)")
        }
    }

    /// Chat models this key can use, best guess first (embedding, speech and image models left out).
    static func models(_ provider: Provider, key: String) async throws -> [String] {
        guard let url = URL(string: provider.baseURL + "models"), url.host != nil else {
            throw YapsmithError(message: "The AI address isn't valid.")
        }
        let json = try await send(authorized(url, key: key, timeout: 20), provider: provider)
        let skip = ["embed", "tts", "image", "audio", "whisper", "guard", "moderation", "transcribe", "live", "vision", "safety"]
        let ids = ((json["data"] as? [[String: Any]]) ?? []).compactMap { ($0["id"] as? String)?.replacingOccurrences(of: "models/", with: "") }
            .filter { id in !skip.contains { id.lowercased().contains($0) } }
            .filter { provider != .openRouter || $0.hasSuffix(":free") } // only the free ones
        return ids.sorted(by: { better($0, than: $1, provider) })
    }

    /// Preferred family first, stable releases before lite/preview ones, then the newest name.
    static func better(_ a: String, than b: String, _ provider: Provider) -> Bool {
        func rank(_ id: String) -> (Int, Int) {
            let family = provider.preferred.firstIndex { id.contains($0) } ?? provider.preferred.count
            // Hyphenated so "gemini" doesn't count as a "mini" model.
            let unstable = ["-lite", "-preview", "-exp", "-nano", "-mini"].contains { id.contains($0) } ? 1 : 0
            return (family, unstable)
        }
        return rank(a) != rank(b) ? rank(a) < rank(b) : a > b
    }

    private static func authorized(_ url: URL, key: String, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("Bearer \(key.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        request.setValue("Yapsmith", forHTTPHeaderField: "X-Title")
        return request
    }

    private static func send(_ request: URLRequest, provider: Provider) async throws -> [String: Any] {
        let data: Data, response: URLResponse
        let start = Date(), path = request.url?.lastPathComponent ?? ""
        do { (data, response) = try await URLSession.shared.data(for: request) } catch {
            Log.add("\(provider.name) \(path) failed: \(error.localizedDescription)")
            throw YapsmithError(message: "Can't reach \(provider.name). Check your internet connection.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // Gemini wraps errors in a list; the others use an object.
        let object = try? JSONSerialization.jsonObject(with: data)
        let json = (object as? [String: Any]) ?? ((object as? [[String: Any]])?.first ?? [:])
        let detail = (json["error"] as? [String: Any])?["message"] as? String
        Log.add("\(provider.name) \(path) → \(status) in \(Int(Date().timeIntervalSince(start) * 1000)) ms\(detail.map { ": \($0)" } ?? "")")
        switch status {
        case 200..<300 where object != nil: return json
        case 401, 403: throw YapsmithError(message: "\(provider.name) didn't accept the key. Check it in Settings › AI.")
        case 429: throw YapsmithError(message: "Your free \(provider.name) limit is used up for now. Try again later, or switch provider in Settings › AI.")
        default: throw YapsmithError(message: detail ?? "\(provider.name) sent an unexpected reply (\(status)).")
        }
    }
}
