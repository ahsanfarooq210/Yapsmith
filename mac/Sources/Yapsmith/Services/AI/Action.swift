import Foundation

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
