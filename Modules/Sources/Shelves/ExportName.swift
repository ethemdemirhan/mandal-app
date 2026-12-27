import Core
import Foundation
import Storage

/// Safe file names for exported records. Names come from the user or from copied text, so nothing in them is trusted.
public struct ExportNames {
    private var used: Set<String> = []
    private static let maximumLength = 60

    /// `existing` are the names already in the folder. They are never overwritten.
    public init(existing: [String] = []) { used = Set(existing.map { $0.lowercased() }) }

    /// Unique within one export, whatever the capitals. `fallback` is used when nothing readable is left.
    public mutating func next(for record: Record, fallback: String) -> String {
        let source = record.name.isEmpty ? (record.kind == .image ? "" : String(record.excerpt.prefix(200))) : record.name
        let base = Self.clean(source).isEmpty ? Self.clean(fallback) : Self.clean(source)
        let type = record.kind == .image ? "png" : "txt"
        var name = "\(base).\(type)", number = 2
        while !used.insert(name.lowercased()).inserted {
            name = "\(base) \(number).\(type)"
            number += 1
        }
        return name
    }

    /// Letters, digits and a few harmless signs. No slashes, colons, control or invisible characters, and no dot at the start.
    static func clean(_ text: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_(), ."))
        let line = text.split(whereSeparator: \.isNewline).first ?? ""
        let safe = String(String.UnicodeScalarView(line.unicodeScalars.map { allowed.contains($0) ? $0 : " " }))
        let words = safe.split(separator: " ").joined(separator: " ")
        return String(words.drop { $0 == "." || $0 == " " }.prefix(maximumLength)).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
    }
}
