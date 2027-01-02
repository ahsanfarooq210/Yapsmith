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
        // Only what's between the same start and the same end is compared: the table below grows with the square of it,
        // and dictionary learning passes whole documents.
        var start = 0, endA = a.count, endB = b.count
        while start < min(endA, endB), ka[start] == kb[start] { start += 1 }
        while endA > start, endB > start, ka[endA - 1] == kb[endB - 1] { endA -= 1; endB -= 1 }
        var parts: [(word: String, change: Change)] = b[..<start].map { ($0, .same) }
        let rest = b[endB...].map { (word: $0, change: Change.same) }
        // ponytail: past about 2,000 changed words everything between counts as replaced; Myers' diff if that ever matters
        guard (endA - start) * (endB - start) <= 4_000_000 else {
            return parts + a[start..<endA].map { ($0, .removed) } + b[start..<endB].map { ($0, .added) } + rest
        }
        // Longest common subsequence, filled from the end so the walk below can go forwards.
        var common = Array(repeating: Array(repeating: 0, count: endB - start + 1), count: endA - start + 1)
        for i in (start..<endA).reversed() {
            for j in (start..<endB).reversed() {
                let (x, y) = (i - start, j - start)
                common[x][y] = ka[i] == kb[j] ? common[x + 1][y + 1] + 1 : max(common[x + 1][y], common[x][y + 1])
            }
        }
        var i = start, j = start
        while i < endA || j < endB {
            if i < endA, j < endB, ka[i] == kb[j] {
                parts.append((b[j], .same)); i += 1; j += 1
            } else if i < endA, j == endB || common[i - start + 1][j - start] >= common[i - start][j - start + 1] {
                parts.append((a[i], .removed)); i += 1 // removed before added reads as "~~Ali~~ Sara"
            } else {
                parts.append((b[j], .added)); j += 1
            }
        }
        return parts + rest
    }
}
