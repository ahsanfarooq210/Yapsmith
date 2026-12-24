import Foundation
import FoundationModels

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
