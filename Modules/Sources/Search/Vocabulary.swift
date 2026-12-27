/// Every different word of all texts, once. A query word is compared with each only once, however many texts contain it.
struct Vocabulary {
    struct Token {
        let bytes: [UInt8]
        /// Runs of letters and digits, for finding words with mistakes inside addresses and code.
        let parts: [Range<Int>]
    }

    private(set) var tokens: [Token] = []
    private var numbers: [String: Int32] = [:]
    private static let maximumPart = 40

    /// Numbers of the different words in a text.
    mutating func add(_ words: [String]) -> [Int32] {
        var result: Set<Int32> = []
        for word in words {
            if let number = numbers[word] { result.insert(number); continue }
            let number = Int32(tokens.count), bytes = Array(word.utf8)
            tokens.append(Token(bytes: bytes, parts: Self.parts(bytes)))
            numbers[word] = number
            result.insert(number)
        }
        return Array(result)
    }

    private static func parts(_ bytes: [UInt8]) -> [Range<Int>] {
        var result: [Range<Int>] = [], start: Int?
        for (index, byte) in bytes.enumerated() {
            let isWord = byte >= 0x80 || (0x30...0x39).contains(byte) || (0x61...0x7A).contains(byte)
            if isWord, start == nil { start = index }
            if !isWord, let from = start { result.append(from..<index); start = nil }
        }
        if let start { result.append(start..<bytes.count) }
        return result.filter { (3...maximumPart).contains($0.count) }
    }
}
