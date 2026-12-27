/// How well one word of a query fits one word of a text. Works on UTF-8, because comparing bytes is much faster than comparing characters.
enum Nearness {
    /// 0 is best. Nil means no match.
    static let same = 0, start = 1, inside = 2, typo = 3

    /// Short words allow no mistake: almost everything would match them.
    static func allowedMistakes(_ word: [UInt8]) -> Int { word.count < 4 ? 0 : word.count < 8 ? 1 : 2 }

    static func rank(_ word: [UInt8], in token: Vocabulary.Token, allowsTypos: Bool) -> Int? {
        if let place = firstPlace(of: word, in: token.bytes) {
            return place == 0 ? (word.count == token.bytes.count ? same : start) : inside
        }
        let allowed = allowsTypos ? allowedMistakes(word) : 0
        guard allowed > 0 else { return nil }
        return token.parts.contains { isNear(word, token.bytes[$0], allowed) } ? typo : nil
    }

    static func firstPlace(of word: [UInt8], in bytes: [UInt8]) -> Int? {
        guard let first = word.first, word.count <= bytes.count else { return nil }
        for place in 0...(bytes.count - word.count) where bytes[place] == first {
            var length = 1
            while length < word.count, bytes[place + length] == word[length] { length += 1 }
            if length == word.count { return place }
        }
        return nil
    }

    /// Compares with the start of the token too, so an unfinished word with a mistake is found while typing.
    /// Missing, extra, wrong and swapped letters are one mistake each.
    static func isNear(_ word: [UInt8], _ token: ArraySlice<UInt8>, _ allowed: Int) -> Bool {
        guard token.count + allowed >= word.count, let first = word.first, let start = token.first else { return false }
        // People rarely get the first letter wrong. This also skips most of the work.
        guard first == start || (word.count > 1 && token.count > 1 && word[1] == start && token[token.startIndex + 1] == first) else { return false }
        let text = Array(token.prefix(word.count + allowed))
        var older = [Int](repeating: 0, count: text.count + 1), old = Array(0...text.count), row = old
        for i in 1...word.count {
            row[0] = i
            var best = i
            for j in stride(from: 1, through: text.count, by: 1) {
                var value = min(old[j] + 1, row[j - 1] + 1, old[j - 1] + (word[i - 1] == text[j - 1] ? 0 : 1))
                if i > 1, j > 1, word[i - 1] == text[j - 2], word[i - 2] == text[j - 1] { value = min(value, older[j - 2] + 1) }
                row[j] = value
                best = min(best, value)
            }
            guard best <= allowed else { return false }
            (older, old, row) = (old, row, older)
        }
        return (old.min() ?? .max) <= allowed
    }
}
