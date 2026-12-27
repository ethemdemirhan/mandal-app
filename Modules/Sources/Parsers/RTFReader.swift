import Foundation

/// Takes the characters out of RTF in one pass and ignores everything else: fonts, pictures, embedded objects.
struct RTFReader {
    private struct Group {
        var isIgnored = false
        /// How many plain characters follow each `\u` for old programs.
        var fallbackLength = 1
    }

    private static let maximumDepth = 1_000
    private static let ignored: Set<String> = [
        "fonttbl", "colortbl", "stylesheet", "listtable", "listoverridetable", "info", "pict", "object", "fldinst", "header", "footer",
        "headerl", "headerr", "headerf", "footerl", "footerr", "footerf", "themedata", "datastore", "latentstyles", "xmlnstbl", "rsidtbl",
    ]
    private static let characters: [String: UInt16] = [
        "par": 10, "line": 10, "row": 10, "sect": 10, "page": 10, "tab": 9, "cell": 9, "emdash": 0x2014, "endash": 0x2013,
        "lquote": 0x2018, "rquote": 0x2019, "ldblquote": 0x201C, "rdblquote": 0x201D, "bullet": 0x2022, "emspace": 0x2003, "enspace": 0x2002,
    ]

    private let bytes: [UInt8]
    private var index = 0
    private var group = Group()
    private var parents: [Group] = []
    private var output: [UInt16] = []
    private var encoding = String.Encoding.windowsCP1252
    /// Fallback characters still to be left out.
    private var pending = 0

    init(_ data: Data) { bytes = Array(data) }

    mutating func text() -> String {
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            switch byte {
            case UInt8(ascii: "{"):
                guard parents.count < Self.maximumDepth else { return result }
                parents.append(group)
                pending = 0
            case UInt8(ascii: "}"):
                guard let parent = parents.popLast(), !parents.isEmpty else { return result }
                group = parent
                pending = 0
            case UInt8(ascii: "\\"): control()
            case 10, 13: continue
            default: append(byte)
            }
        }
        return result
    }

    private var result: String { String(decoding: output, as: UTF16.self) }

    /// A character that a `\u` before it may have replaced.
    private mutating func append(_ byte: UInt8) {
        if pending > 0 { pending -= 1 } else if byte < 128 { append(UInt16(byte)) } else {
            for unit in String(data: Data([byte]), encoding: encoding)?.utf16 ?? "\u{FFFD}".utf16 { append(unit) }
        }
    }

    private mutating func append(_ unit: UInt16) { if !group.isIgnored { output.append(unit) } }

    private mutating func control() {
        guard index < bytes.count else { return }
        let first = bytes[index]
        guard (97...122).contains(first) || (65...90).contains(first) else {
            index += 1
            switch first {
            case UInt8(ascii: "'"):
                guard index + 2 <= bytes.count else { index = bytes.count; return }
                let digits = String(decoding: bytes[index..<(index + 2)], as: UTF8.self)
                index += 2
                if let value = UInt8(digits, radix: 16) { append(value) }
            case UInt8(ascii: "*"): group.isIgnored = true
            case UInt8(ascii: "~"): append(UInt16(0xA0))
            case UInt8(ascii: "_"): append(UInt8(ascii: "-"))
            case 10, 13: append(UInt16(10))
            case UInt8(ascii: "{"), UInt8(ascii: "}"), UInt8(ascii: "\\"): append(first)
            default: return
            }
            return
        }
        let (word, number) = word()
        switch word {
        case "u":
            append(UInt16(truncatingIfNeeded: number ?? 0xFFFD))
            pending = group.fallbackLength
        case "uc": group.fallbackLength = min(max(0, number ?? 1), 10)
        case "bin": index += min(max(0, number ?? 0), bytes.count - index)
        case "ansicpg":
            let page = CFStringConvertWindowsCodepageToEncoding(UInt32(clamping: number ?? 1252))
            if page != kCFStringEncodingInvalidId { encoding = .init(rawValue: CFStringConvertEncodingToNSStringEncoding(page)) }
        case "mac": encoding = .macOSRoman
        case let word where Self.ignored.contains(word): group.isIgnored = true
        default: if let unit = Self.characters[word] { append(unit) }
        }
    }

    private mutating func word() -> (String, Int?) {
        let start = index
        while index < bytes.count, index - start < 32, (97...122).contains(bytes[index]) || (65...90).contains(bytes[index]) { index += 1 }
        let word = String(decoding: bytes[start..<index], as: UTF8.self)
        let numberStart = index
        if index < bytes.count, bytes[index] == UInt8(ascii: "-") { index += 1 }
        while index < bytes.count, index - numberStart < 24, (48...57).contains(bytes[index]) { index += 1 }
        let digits = String(decoding: bytes[numberStart..<index], as: UTF8.self)
        // One space ends the word and does not belong to the text.
        if index < bytes.count, bytes[index] == 32 { index += 1 }
        return (word, digits.isEmpty ? nil : Int(digits) ?? .max)
    }
}
