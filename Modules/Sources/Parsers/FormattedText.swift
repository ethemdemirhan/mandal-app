import Core
import Foundation

/// Takes the plain text out of formatted text. Used only when an app offers no plain text itself.
public enum FormattedText {
    public static func plainText(rtf data: Data) throws -> String {
        guard data.count <= Limits.richTextBytes else { throw CodedError(.contentTooLarge) }
        guard data.starts(with: Data("{\\rtf".utf8)) else { throw CodedError(.contentDamaged) }
        var reader = RTFReader(data)
        return String(reader.text().trimmingCharacters(in: .newlines).prefix(Limits.recognizedCharacters))
    }

    /// Reads the characters between the tags in one pass. Nothing is executed, loaded or laid out.
    public static func plainText(html data: Data) throws -> String {
        guard data.count <= Limits.richTextBytes else { throw CodedError(.contentTooLarge) }
        guard let html = String(data: data, encoding: .utf8) else { throw CodedError(.contentDamaged) }
        let characters = Array(html.unicodeScalars)
        var output = String.UnicodeScalarView()
        var index = 0
        while index < characters.count {
            switch characters[index] {
            case "<":
                if starts(characters, at: index, "<!--") {
                    index = end(characters, from: index + 4, "-->")
                    continue
                }
                let start = index + 1
                index = end(characters, from: start, ">")
                let name = tagName(characters, from: start)
                if hidden.contains(name) { index = end(characters, from: end(characters, from: index, "</\(name)"), ">") }
                if blocks.contains(name), let last = output.last, last != "\n" { output.append("\n") }
            case "&":
                let (scalar, next) = entity(characters, from: index)
                output.append(scalar)
                index = next
            case let scalar:
                // Line breaks in the source are only spaces.
                let isBlank = scalar.properties.isWhitespace && scalar != "\u{A0}"
                if !isBlank { output.append(scalar) } else if let last = output.last, last != " ", last != "\n" { output.append(" ") }
                index += 1
            }
        }
        return String(String(output).trimmingCharacters(in: .whitespacesAndNewlines).prefix(Limits.recognizedCharacters))
    }

    private static let hidden: Set<String> = ["script", "style", "head", "template", "noscript"]
    private static let blocks: Set<String> = [
        "br", "p", "/p", "div", "/div", "li", "/li", "tr", "/tr", "h1", "/h1", "h2", "/h2", "h3", "/h3", "h4", "/h4", "pre", "/pre",
        "ul", "/ul", "ol", "/ol", "table", "/table", "blockquote", "/blockquote",
    ]
    private static let entities: [String: Unicode.Scalar] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
    ]

    private static func starts(_ text: [Unicode.Scalar], at index: Int, _ word: String) -> Bool {
        var position = index
        for scalar in word.unicodeScalars {
            guard position < text.count else { return false }
            let value = text[position].value
            guard ((65...90).contains(value) ? value + 32 : value) == scalar.value else { return false }
            position += 1
        }
        return true
    }

    /// The position after `word`, or the end of the text.
    private static func end(_ text: [Unicode.Scalar], from start: Int, _ word: String) -> Int {
        var index = start
        while index < text.count {
            if starts(text, at: index, word) { return index + word.unicodeScalars.count }
            index += 1
        }
        return text.count
    }

    private static func tagName(_ text: [Unicode.Scalar], from start: Int) -> String {
        var name = ""
        for scalar in text[start..<min(text.count, start + 12)] {
            guard scalar.isASCII, scalar.properties.isAlphabetic || scalar == "/" && name.isEmpty || ("0"..."9").contains(scalar)
            else { break }
            name.unicodeScalars.append(scalar)
        }
        return name.lowercased()
    }

    private static func entity(_ text: [Unicode.Scalar], from start: Int) -> (Unicode.Scalar, Int) {
        guard let end = text[start..<min(text.count, start + 10)].firstIndex(of: ";") else { return ("&", start + 1) }
        let name = String(String.UnicodeScalarView(text[(start + 1)..<end]))
        if let scalar = entities[name] { return (scalar, end + 1) }
        if name.hasPrefix("#x") || name.hasPrefix("#X"), let value = UInt32(name.dropFirst(2), radix: 16),
           let scalar = Unicode.Scalar(value) { return (scalar, end + 1) }
        if name.hasPrefix("#"), let value = UInt32(name.dropFirst()), let scalar = Unicode.Scalar(value) { return (scalar, end + 1) }
        return ("&", start + 1)
    }
}
