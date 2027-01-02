import AppKit

/// Learns names and terms the user fixes by hand after a dictation, like Wispr Flow's auto-learn. Wispr asks a
/// server which edits are real terms; here a fix counts unless it only swaps one everyday word for another.
@MainActor
enum DictionaryLearning {
    /// Watches the field for 30 seconds after a dictation is pasted, learning each fix once it stops changing.
    private static var watching = 0 // each paste starts a new watch; the older one stops, as the next text isn't a fix

    static func watch(pasted: String, app: String) async {
        watching += 1
        let id = watching
        try? await Task.sleep(for: .milliseconds(500)) // the paste lands a moment after ⌘V
        guard let (field, pastedState) = FocusedField.current(), letters(pastedState).contains(letters(pasted)) else {
            return Log.add("Dictionary learning: can't read the text box in \(app)")
        }
        var previous = pastedState, learned: Set<String> = []
        for _ in 0..<15 {
            try? await Task.sleep(for: .seconds(2))
            // Stop when focus moves on, or another dictation lands: neither is an edit of this one.
            guard id == watching, let (now, text) = FocusedField.current(), CFEqual(now, field) else { return }
            // Only judge an edit once it has stopped changing, so a half-typed word isn't learned.
            if text == previous, text != pastedState {
                let new = corrections(from: pastedState, to: text, known: Library.shared.words + learned, isWord: isWord)
                if !new.isEmpty { learn(new) }
                learned.formUnion(new)
            }
            previous = text
        }
    }

    private static func learn(_ words: [String]) {
        Library.shared.words.append(contentsOf: words)
        Log.add("Learned \(words.map { "\"\($0)\"" }.joined(separator: ", ")) into Words")
        HUD.show("Added \(words.map { "“\($0)”" }.joined(separator: ", ")) to your words", .done, badge: "Undo") {
            Library.shared.words.removeAll(where: words.contains)
            Log.add("Undid learning \(words.joined(separator: ", "))")
            HUD.show("Removed from your words", .done)
        }
    }

    /// A word the Mac's dictionary knows, in any of the user's spell-check languages.
    static func isWord(_ word: String) -> Bool {
        NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0).location == NSNotFound
    }

    private nonisolated static func letters(_ text: String) -> String { text.lowercased().filter(\.isLetter) }

    /// Words typed over dictated ones that are worth learning, at most 4: not already known, spelled much like what
    /// they replaced, and not a swap of everyday words ("their" → "there"). Name- or code-shaped words (YouTube,
    /// iPhone, v2) always count: the spell checker knows many of them, so it can't be the only judge.
    nonisolated static func corrections(from pasted: String, to edited: String, known: [String], isWord: (String) -> Bool) -> [String] {
        var found: [String] = [], removed: [String] = []
        let known = Set(known.map { $0.lowercased() })
        for part in WordDiff.diff(pasted, edited, exact: true) {
            switch part.change {
            case .same: removed = []
            case .removed: removed.append(part.word)
            case .added where removed.count > 30: continue // a passage replaced, not a word fixed
            case .added:
                let word = part.word.trimmingCharacters(in: .punctuationCharacters), old = letters(removed.joined())
                let shaped = word.dropFirst().contains(where: \.isUppercase) || word.contains(where: \.isNumber) && word.contains(where: \.isLetter)
                guard !old.isEmpty, word.count >= 3, !known.contains(word.lowercased()), !found.contains(word),
                      !old.hasPrefix(letters(word)) || shaped, // a prefix is a word still being typed or deleted
                      letters(word) == old || !(letters(word).hasPrefix(old) || letters(word).hasSuffix(old)), // text glued on, not a fix
                      shaped || !isWord(word.lowercased()) || !removed.allSatisfy({ isWord($0.trimmingCharacters(in: .punctuationCharacters).lowercased()) }),
                      distance(old, letters(word)) <= max(2, word.count / 2) else { continue }
                found.append(word)
            }
        }
        return Array(found.prefix(4))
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
