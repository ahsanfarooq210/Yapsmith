import Foundation

/// Word-level changes between what was said and what was typed. Case and punctuation don't count as changes.
enum WordDiff {
    enum Change { case same, removed, added }

    /// `exact`: case counts too, so "iphone" → "iPhone" shows as a change (dictionary learning). Punctuation never does.
    static func diff(_ old: String, _ new: String, exact: Bool = false) -> [(word: String, change: Change)] {
        let a = old.split(whereSeparator: \.isWhitespace).map(String.init)
        let b = new.split(whereSeparator: \.isWhitespace).map(String.init)
        let key = { (word: String) in (exact ? word : word.lowercased()).filter { $0.isLetter || $0.isNumber } }
        let ka = a.map(key), kb = b.map(key)
        // Longest common subsequence, filled from the end so the walk below can go forwards.
        var common = Array(repeating: Array(repeating: 0, count: kb.count + 1), count: ka.count + 1)
        for i in ka.indices.reversed() {
            for j in kb.indices.reversed() {
                common[i][j] = ka[i] == kb[j] ? common[i + 1][j + 1] + 1 : max(common[i + 1][j], common[i][j + 1])
            }
        }
        var parts: [(word: String, change: Change)] = []
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, j < b.count, ka[i] == kb[j] {
                parts.append((b[j], .same)); i += 1; j += 1
            } else if i < a.count, j == b.count || common[i + 1][j] >= common[i][j + 1] {
                parts.append((a[i], .removed)); i += 1 // removed before added reads as "~~Ali~~ Sara"
            } else {
                parts.append((b[j], .added)); j += 1
            }
        }
        return parts
    }
}
