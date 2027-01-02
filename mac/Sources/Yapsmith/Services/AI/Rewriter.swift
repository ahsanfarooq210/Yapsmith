import Foundation
import FoundationModels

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
        // JSON that can't be read, like a cut-off one, must not replace the user's text.
        if output.range(of: #"\{\s*"versions"\s*:"#, options: .regularExpression) != nil { return [] }
        let plain = output.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.isEmpty ? [] : [plain]
    }

    @MainActor static func run(_ action: Action, text: String, length: Length = .same, count: Int) async throws -> [String] {
        let words = Library.shared.words
        let notes = Settings.shared.toneNotes + (words.isEmpty ? "" : " Spell these exactly: \(words.joined(separator: ", ")).")
        let hasText = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let output = try await complete(system: systemPrompt(action, length: length, count: count, notes: notes, hasText: hasText),
                                        text: hasText ? text : "(nothing selected)")
        let versions = parseVersions(output)
        guard !versions.isEmpty else { throw YapsmithError(message: "The AI sent back nothing. Try again.") }
        return Array(versions.prefix(count)) // models sometimes send more than asked
    }

    /// Connects to the provider ahead of a request, which then starts about 0.4 s sooner. Sends no key and no text.
    @MainActor static func connect() {
        guard let url = URL(string: Settings.shared.provider.baseURL), url.host != nil else { return }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "HEAD"
        Task { [request] in _ = try? await URLSession.shared.data(for: request) }
    }

    /// One model call with the user's own key, straight to their provider. `thinks`: false for a job so simple that
    /// thinking first only adds a wait, like dictation cleanup.
    @MainActor static func complete(system: String, text: String, timeout: TimeInterval = 60, thinks: Bool = true) async throws -> String {
        let settings = Settings.shared
        if settings.offlineMode { return try await onDevice(system: system, text: text) }
        guard settings.hasKey else { throw YapsmithError(message: "Add a free AI key in Settings › AI to use this.") }
        let provider = settings.provider, model = settings.activeModel
        guard let url = URL(string: provider.baseURL + (provider == .anthropic ? "messages" : "chat/completions")), url.host != nil else {
            throw YapsmithError(message: "The AI address in Settings › AI isn't valid.")
        }
        var request = authorized(url, provider, key: settings.apiKey, timeout: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body(provider, model: model, system: system, text: text, thinks: thinks))
        let json = try await send(request, provider: provider)
        let usage = json["usage"] as? [String: Any]
        Log.add("Model \(json["model"] ?? model), tokens in \(usage?["prompt_tokens"] ?? usage?["input_tokens"] ?? "?") out \(usage?["completion_tokens"] ?? usage?["output_tokens"] ?? "?")")
        guard let output = try reply(json, provider), !output.isEmpty else {
            throw YapsmithError(message: "\(provider.name) sent back nothing. Try again, or pick another model in Settings › AI.")
        }
        return output
    }

    /// The text of a model's answer; nil when there is none.
    static func reply(_ json: [String: Any], _ provider: Provider) throws -> String? {
        let choice = (json["choices"] as? [[String: Any]])?.first
        // Checked first: what comes with these is cut off, and would replace the user's text.
        switch (provider == .anthropic ? json["stop_reason"] : choice?["finish_reason"]) as? String {
        case "refusal": throw YapsmithError(message: "Claude declined this one. Try wording it differently.")
        case "content_filter": throw YapsmithError(message: "\(provider.name) declined this one. Try wording it differently.")
        case "max_tokens", "model_context_window_exceeded", "length": throw YapsmithError(message: "That's too long for one go. Try a shorter piece of text.")
        default: break
        }
        guard provider == .anthropic else { return (choice?["message"] as? [String: Any])?["content"] as? String }
        // Thinking comes in blocks of its own, before the answer.
        return (json["content"] as? [[String: Any]])?.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
    }

    static func body(_ provider: Provider, model: String, system: String, text: String, thinks: Bool = true) -> [String: Any] {
        if provider == .anthropic { return anthropicBody(model: model, system: system, text: text, thinks: thinks) }
        var body: [String: Any] = ["messages": [["role": "system", "content": system], ["role": "user", "content": text]]]
        // OpenRouter's free models are flaky and each has its own daily cap; fall back to another free one.
        // Elsewhere the model stays exact.
        if provider == .openRouter, model.hasSuffix(":free") {
            body["models"] = [model, model.contains("gemma-4-31b") ? "google/gemma-4-26b-a4b-it:free" : "google/gemma-4-31b-it:free"]
        } else {
            body["model"] = model
        }
        body["reasoning_effort"] = effort(provider, model: model, thinks: thinks)
        return body
    }

    /// Haiku 5.5 thinks unless told not to. Haiku 4.5 and older don't, and refuse `effort`; models after 5.5 may refuse to stop
    /// thinking, and a typed-in one that isn't Haiku may refuse either, so each gets only what it's sure to take.
    private static func anthropicBody(model: String, system: String, text: String, thinks: Bool) -> [String: Any] {
        var body: [String: Any] = ["model": model, "system": system, "messages": [["role": "user", "content": text]],
                                   "max_tokens": 16000] // required; thinking counts toward it
        if model.hasPrefix("claude-haiku-"), !model.hasPrefix("claude-haiku-4") { body["output_config"] = ["effort": "low"] }
        if model.hasPrefix("claude-haiku-5-5"), !thinks { body["thinking"] = ["type": "disabled"] }
        return body
    }

    /// How much a model thinks before it answers; nil leaves it as it is. Without `thinks`, the least the model takes:
    /// a value it doesn't know is refused with a 400, and gpt-oss, Gemini 3 and later always think.
    /// OpenRouter's models each have their own rules, and Gemma, the usual one there, doesn't think unless asked.
    static func effort(_ provider: Provider, model: String, thinks: Bool) -> String? {
        switch provider {
        case .openAI where model.contains("-luna"): thinks ? "low" : "none"
        case .groq where model.contains("gpt-oss"): "low"
        case .groq where model.contains("qwen3") && !thinks: "none"
        case .gemini where model.hasPrefix("gemini-") && !thinks: model.contains("2.5-flash") ? "none" : "low"
        default: nil
        }
    }

    /// Apple's model comes with macOS 26; without it there's no Offline mode.
    static var hasOnDeviceModel: Bool { !SpeechEngine.isOld }

    /// Offline mode's model: Apple's, on this Mac. Slower and simpler than the cloud, but nothing leaves the Mac.
    static func onDevice(system: String, text: String) async throws -> String {
        guard #available(macOS 26, *), hasOnDeviceModel else { throw YapsmithError(message: "Offline mode needs macOS 26 or later.") }
        guard case .available = SystemLanguageModel.default.availability else {
            throw YapsmithError(message: "Offline mode needs Apple Intelligence. Turn it on in System Settings › Apple Intelligence & Siri.")
        }
        Log.add("On-device model: \(text.count) characters")
        do { return try await LanguageModelSession(instructions: system).respond(to: text).content } catch {
            throw YapsmithError(message: "The on-device model couldn't do this: \(error.localizedDescription)")
        }
    }

    /// Chat models this key can use, best guess first (embedding, speech and image models left out).
    @MainActor static func models(_ provider: Provider, key: String) async throws -> [String] {
        guard let url = URL(string: provider.baseURL + (provider == .anthropic ? "models?limit=1000" : "models")), url.host != nil else {
            throw YapsmithError(message: "The AI address isn't valid.")
        }
        let json = try await send(authorized(url, provider, key: key, timeout: 20), provider: provider)
        let list = (json["data"] as? [[String: Any]]) ?? []
        if provider == .anthropic { return haikus(list) }
        let ids = list.compactMap { ($0["id"] as? String)?.replacingOccurrences(of: "models/", with: "") }
        return usable(ids, provider)
    }

    /// Anthropic says which line each model belongs to, and lists the newest first.
    static func haikus(_ list: [[String: Any]]) -> [String] {
        list.filter { $0["line"] as? String == "haiku" }.compactMap { $0["id"] as? String }
    }

    static func usable(_ ids: [String], _ provider: Provider) -> [String] {
        let skip = ["embed", "tts", "image", "audio", "whisper", "guard", "moderation", "transcribe", "live", "vision", "safety"]
        return ids.filter { id in !skip.contains { id.lowercased().contains($0) } }
            .filter { provider != .openRouter || $0.hasSuffix(":free") } // only the free ones
            .filter { provider != .openAI || $0.hasSuffix("-luna") } // cheap and good enough; not variants like -luna-healthcare
            .sorted(by: { better($0, than: $1, provider) })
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

    private static func authorized(_ url: URL, _ provider: Provider, key: String, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue("Bearer \(key.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        request.setValue("Yapsmith", forHTTPHeaderField: "X-Title")
        if provider == .anthropic { request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version") }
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
        guard 200..<300 ~= status, object != nil else { throw YapsmithError(message: problem(status, provider, detail: detail)) }
        return json
    }

    /// What to tell the user when the provider refuses a request.
    static func problem(_ status: Int, _ provider: Provider, detail: String?) -> String {
        switch status {
        case 401, 403: "\(provider.name) didn't accept the key. Check it in Settings › AI."
        case 429 where provider == .openAI: "Your OpenAI account is out of credit or at its limit. Check billing on platform.openai.com, or try again later."
        case 429 where provider == .anthropic: "Your Anthropic account is at its limit. Check it on platform.claude.com, or try again later."
        case 429: "Your free \(provider.name) limit is used up for now. Try again later, or switch provider in Settings › AI."
        default: detail ?? "\(provider.name) sent an unexpected reply (\(status))."
        }
    }
}
