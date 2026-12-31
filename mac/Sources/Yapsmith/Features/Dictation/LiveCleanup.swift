import Foundation

/// Cleans up a long dictation while it's still being spoken: each run of finished sentences goes to the AI at once, so
/// when fn is released only the last few are left to wait for. A short dictation is cleaned in one go, as is one
/// without a cloud key or with the older speech engine, which never calls `hear`.
@MainActor
final class LiveCleanup {
    private let app: String, fieldText: String?
    private let style: String
    private var sent = "" // the start of the dictation that `pieces` cover, as heard
    private var pieces: [Piece] = []
    private var cleaned: [Int: String] = [:] // the pieces done so far, by index

    private struct Piece {
        let raw: String, before: String?, continues: Bool
        let task: Task<(text: String, worked: Bool), Never>
    }

    init(app: String, fieldText: String?) {
        (self.app, self.fieldText) = (app, fieldText)
        style = Self.style(in: app)
    }

    /// `text`: everything heard so far that won't change any more.
    func hear(_ text: String) {
        let text = String(text.drop(while: \.isWhitespace)) // as `finish` gets it
        while text.hasPrefix(sent), let piece = Self.nextPiece(in: String(text.dropFirst(sent.count)), words: Self.pieceWords(Settings.shared.provider)) {
            let before = before, continues = !sent.isEmpty
            pieces.append(Piece(raw: piece, before: before, continues: continues, task: Task { [index = pieces.count] in
                let result = await clean(piece, before: before, patience: 10, continues: continues) // nobody is waiting yet
                cleaned[index] = result.text
                return result
            }))
            sent += piece
            Log.add("Cleaning up while listening: \(pieces.count)")
        }
    }

    /// The whole dictation, cleaned up.
    func finish(_ raw: String) async -> String {
        // "Write in" can change while listening; then what's done so far is in the wrong script.
        if !raw.hasPrefix(sent) || style != Self.style(in: app) {
            cancel()
            (pieces, sent, cleaned) = ([], "", [:])
        }
        let rest = String(raw.dropFirst(sent.count))
        let done = pieces.map { piece in
            Task {
                let (text, worked) = await piece.task.value
                if worked || Task.isCancelled { return text }
                Log.add("Cleaning up a part again")
                return await clean(piece.raw, before: piece.before, continues: piece.continues).text
            }
        }
        let last = Task { [before, sent] in await clean(rest, before: before, continues: !sent.isEmpty).text }
        let seconds = Cleanup.deadline(words: rest.split(whereSeparator: \.isWhitespace).count)
        // One deadline for all: a piece still out by then is typed as heard, like the rest is.
        let hurry = Task { [pieces] in
            try await Task.sleep(for: .seconds(seconds))
            done.forEach { $0.cancel() } // first, so nothing starts again
            pieces.forEach { $0.task.cancel() }
        }
        var texts: [String] = []
        for piece in done + [last] { texts.append(await piece.value) }
        hurry.cancel()
        return Self.join(texts)
    }

    func cancel() { pieces.forEach { $0.task.cancel() } }

    /// What was said before goes along as text already in the field, so "it" and "that" still make sense. Cleaned up
    /// where that's done, so the AI sees a list it's in the middle of.
    private var before: String? {
        guard !sent.isEmpty else { return fieldText }
        let said = Self.join(pieces.enumerated().map { cleaned[$0.offset] ?? $0.element.raw })
        return String("\(fieldText ?? "") \(said)".suffix(400))
    }

    private func clean(_ raw: String, before: String?, patience: Double? = nil, continues: Bool) async -> (text: String, worked: Bool) {
        var worked = true
        let text = await Cleanup.withSnippets(raw, Library.shared.snippets) {
            if let text = await Cleanup.attempt($0, app: app, fieldText: before, patience: patience, continues: continues) { return text }
            worked = false
            return Cleanup.asHeard($0, app: app)
        }
        return (text, worked)
    }

    private static func style(in app: String) -> String {
        let (style, level) = Cleanup.style(in: app)
        return "\(style?.tone.rawValue ?? "") \(style?.script.rawValue ?? "") \(level.rawValue)"
    }

    /// Words in a piece, at least. Smaller ones leave less to wait for, but each carries the whole prompt (about 1,000
    /// tokens), and the free tiers allow little a minute (Groq 8,000). OpenAI's and Anthropic's keys are paid for.
    nonisolated static func pieceWords(_ provider: Provider) -> Int { provider.isPaid ? 25 : 40 }

    /// The start of `text` that can be cleaned up by itself: whole sentences, cut where the next one is complete and
    /// neither takes anything back nor belongs to the same spoken list or line break. nil: wait for more.
    nonisolated static func nextPiece(in text: String, words least: Int = 40) -> String? {
        var sentences: [Substring] = []
        text.enumerateSubstrings(in: text.startIndex..., options: [.bySentences, .substringNotRequired]) { _, _, range, _ in
            sentences.append(text[range]) // with the spaces after it
        }
        func has(_ cues: [String], _ index: Int) -> Bool {
            guard sentences.indices.contains(index) else { return false }
            let words = Cleanup.phrases(String(sentences[index]))
            return cues.contains(where: words.contains)
        }
        var words = 0
        for index in sentences.indices.dropLast() {
            words += sentences[index].split(whereSeparator: \.isWhitespace).count
            let next = index + 1
            guard words >= least,
                  let end = sentences[next].last(where: { !$0.isWhitespace }), ".!?۔؟।".contains(end), // it's all there
                  !has(Cleanup.takeBacks, next),
                  !(index - 1...next).contains(where: { has(Cleanup.listCues, $0) }),
                  !(index - 5...index).contains(where: { has(Cleanup.listIntros, $0) }), // right before one is fine
                  !(index...next).contains(where: { has(["new line", "new paragraph"], $0) }) else { continue }
            return String(text[..<sentences[next].startIndex])
        }
        return nil
    }

    /// One text again; a list keeps its own lines, and a new topic its paragraph.
    nonisolated static func join(_ texts: [String]) -> String {
        let isItem = { (line: Substring?) in line?.range(of: Cleanup.listItem, options: .regularExpression) != nil }
        return texts.reduce(into: "") { all, text in
            // A paragraph starts at each mark; one before the text means it starts a paragraph itself.
            let parts = text.components(separatedBy: Cleanup.newParagraph).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            let body = parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
            guard !body.isEmpty else { return }
            let last = all.split(separator: "\n").last
            let list = isItem(body.split(separator: "\n").first) || isItem(last)
            all += (all.isEmpty ? "" : parts[0].isEmpty ? "\n\n" : list ? "\n" : " ")
                + (parts[0].isEmpty ? body : renumber(body, after: number(last)))
        }
    }

    /// The number a list item starts with; nil for anything else.
    private nonisolated static func number(_ line: Substring?) -> Int? {
        line?.range(of: #"^\d+(?=[.)] )"#, options: .regularExpression).flatMap { Int(line![$0]) }
    }

    /// Carries a numbered list on across two pieces: the AI may start the second one at 1 again.
    private nonisolated static func renumber(_ text: String, after last: Int?) -> String {
        guard var last else { return text }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        for index in lines.indices {
            guard let old = number(lines[index][...]) else { break }
            last += 1
            lines[index] = "\(last)" + lines[index].dropFirst("\(old)".count)
        }
        return lines.joined(separator: "\n")
    }
}
