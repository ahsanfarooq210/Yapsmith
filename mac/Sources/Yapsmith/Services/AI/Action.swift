import Foundation

struct Action: Identifiable, Hashable {
    let id: String
    let title: String
    let instruction: String
    var detail: String? = nil // what it does, shown in the palette

    static let rewrite: [Action] = [
        .init(id: "rephrase", title: "Rephrase", instruction: "Rephrase it with fresh wording. Keep the meaning, length and tone.", detail: "Fresh wording, same meaning"),
        .init(id: "shorten", title: "Shorten", instruction: "Make it noticeably shorter. Keep every key point.", detail: "Keep every key point"),
        .init(id: "formalize", title: "Formalize", instruction: "Make it formal and professional.", detail: "Formal and professional"),
        .init(id: "expand", title: "Expand", instruction: "Expand it with a little more detail and context. Do not invent facts.", detail: "A little more detail"),
        .init(id: "grammar", title: "Fix grammar", instruction: "Fix grammar, spelling and punctuation only. Change nothing else.", detail: "Spelling and punctuation only"),
        .init(id: "bullets", title: "Bullet points", instruction: "Turn it into short, clear bullet points.", detail: "Short, clear bullets"),
        .init(id: "summarize", title: "Summarize", instruction: "Summarize it in one or two sentences.", detail: "One or two sentences"),
    ]
    static let tones = ["Professional", "Friendly", "Confident", "Polite", "Persuasive", "Empathetic"].map {
        Action(id: "tone-\($0)", title: $0, instruction: "Rewrite it in a \($0.lowercased()) tone.", detail: "Same message, \($0.lowercased()) tone")
    }
    static let languages: [Action] = [
        .init(id: "to-english", title: "Roman Urdu → English", instruction: "Translate it into natural, fluent English. The input may be Roman Urdu, Urdu or Hinglish.", detail: "From Urdu or Hinglish too"),
        .init(id: "to-urdu", title: "English → Urdu", instruction: "Translate it into natural Urdu written in Urdu script.", detail: "In Urdu script"),
    ]
    /// Wispr Flow's Prompt Engineer works English to English; this one also takes Roman Urdu or Urdu and writes English.
    static let promptEngineer = Action(id: "prompt", title: "Turn into a prompt",
        instruction: "Turn this into a clear prompt for an AI coding agent such as Claude Code, Cursor or Codex. Start with one line saying what to build or fix. Then short sections: Context, Requirements (bullets), Constraints, and Done when. Keep every detail the user gave: names, files, numbers, errors and their priorities. Don't invent requirements, files or tools they didn't mention; if something important is missing, list it under Open questions.",
        detail: "A brief for a coding agent")
    static let reply = Action(id: "reply", title: "Reply to it",
        instruction: "Write the user's reply to this message: friendly, to the point, in the same language and script as the message. Only the reply, no greeting line unless the message has one.",
        detail: "A reply in the same language")
    static let extras = [reply, promptEngineer]
    /// ⌥8: one key both ways. English goes to the script "Write in" points at (Roman Urdu unless it's Urdu script).
    @MainActor static var translate: Action {
        let urdu = Settings.shared.writeIn == .urdu ? "Urdu script" : "Roman Urdu: Urdu in Latin letters, the way people type in chats"
        return Action(id: "translate", title: "Translate",
                      instruction: "Translate it. If it's in English, write it in \(urdu). If it's in Urdu, Roman Urdu or Hinglish, write it in natural, fluent English. Only the translation.")
    }

    static func custom(_ text: String, title: String = "Rewrite") -> Action {
        .init(id: "custom", title: title, instruction: text)
    }

    /// The palette's columns.
    static let groups: [(title: String, actions: [Action])] = [("Rewrite", rewrite), ("Tone", tones), ("Translate and more", extras + languages)]

    /// "Shortening…", while it runs.
    var progress: String {
        let doing = ["rephrase": "Rephrasing", "shorten": "Shortening", "formalize": "Formalizing", "expand": "Expanding", "grammar": "Fixing grammar",
                     "bullets": "Making bullet points", "summarize": "Summarizing", "prompt": "Writing the prompt", "reply": "Writing a reply",
                     "to-english": "Translating", "to-urdu": "Translating", "translate": "Translating"]
        return (doing[id] ?? "Rewriting") + "…"
    }

    /// The actions a few typed letters could mean, best first. A translation is found by its target language first.
    /// More than one word is an instruction, so it only matches a name it starts.
    static func matching(_ query: String) -> [Action] {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return [] }
        func rank(_ action: Action) -> Int? {
            let name = action.title.lowercased(), words = name.split { !$0.isLetter }
            if languages.contains(action) {
                if words.last?.hasPrefix(query) == true { return 0 }
                if name.hasPrefix(query) { return 1 }
                if words.contains(where: { $0.hasPrefix(query) }) { return 2 }
                return query.count > 2 && "translate".hasPrefix(query) ? 3 : nil
            }
            if name.hasPrefix(query) { return 0 }
            return !query.contains(" ") && words.contains { $0.hasPrefix(query) } ? 2 : nil
        }
        return groups.flatMap(\.actions).enumerated().compactMap { index, action in rank(action).map { ($0, index, action) } }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }
}

enum Length: Int, CaseIterable {
    case shorter, same, longer
    var label: String { ["Shorter", "Normal", "Longer"][rawValue] }
    /// Measured against the task, not the input: a longer summary is still a summary. "Rephrase" asks to keep the length, so it has to win.
    var hint: String {
        ["Length: clearly shorter than this task would normally give. This overrides anything above about length.", "",
         "Length: clearly longer than this task would normally give, without adding facts. This overrides anything above about length."][rawValue]
    }
}
