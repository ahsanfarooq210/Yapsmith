import SwiftUI

/// What changed, marked in both texts: cut words struck through in the original, new words in the app's color in the result.
enum ChangeText {
    static func mostlySame(_ parts: [(word: String, change: WordDiff.Change)], _ original: String) -> Bool {
        parts.filter { $0.change == .same }.count * 2 >= original.split(whereSeparator: \.isWhitespace).count
    }

    /// `text` with its own spacing and line breaks: the original for `.removed`, the result for `.added`.
    static func marked(_ text: String, _ parts: [(word: String, change: WordDiff.Change)], as change: WordDiff.Change) -> AttributedString {
        // The parts that are in this text, one for each of its words.
        let changes = parts.map(\.change).filter { $0 == .same || $0 == change }
        var marked = AttributedString()
        var end = text.startIndex
        for (word, wordChange) in zip(text.split(whereSeparator: \.isWhitespace), changes) {
            marked += AttributedString(text[end..<word.startIndex])
            var piece = AttributedString(word)
            if wordChange == .removed {
                piece.swiftUI.strikethroughStyle = .single
                piece.swiftUI.foregroundColor = UI.secondary
            } else if wordChange == .added {
                piece.swiftUI.foregroundColor = UI.accentText
            }
            marked += piece
            end = word.endIndex
        }
        return marked + AttributedString(text[end...])
    }
}
