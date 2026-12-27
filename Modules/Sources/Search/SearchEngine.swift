import Core
import FileSecurity
import Foundation

public enum SearchMode: String, Sendable, CaseIterable { case fuzzy, exact, regex }

public struct SearchDocument: Sendable, Equatable {
    public let id: UUID
    /// Name, note, tags and content.
    public let fields: [String]

    public init(id: UUID, fields: [String]) {
        self.id = id
        self.fields = fields.filter { !$0.isEmpty }
    }
}

/// Searches in memory and away from the interface. Nothing of it is written to disk.
public actor SearchEngine {
    public static let maximumQueryLength = GuardedPattern.maximumLength
    /// Time for one regular expression over all records.
    public static let timeLimit = Duration.seconds(1)

    private struct Entry {
        let document: SearchDocument
        let words: [Int32]
    }

    private var entries: [UUID: Entry] = [:]
    private var vocabulary = Vocabulary()

    public init() {}

    /// Only new and changed documents are read again. When something was removed, its words must not stay in memory, so all is built anew.
    public func update(_ documents: [SearchDocument]) {
        let isGrowing = entries.count <= documents.count && {
            let known = Dictionary(uniqueKeysWithValues: documents.map { ($0.id, $0) })
            return entries.allSatisfy { known[$0.key] == $0.value.document }
        }()
        if !isGrowing {
            entries = [:]
            vocabulary = Vocabulary()
        }
        for document in documents where entries[document.id] == nil {
            entries[document.id] = Entry(document: document, words: vocabulary.add(document.fields.flatMap(Folding.words)))
        }
    }

    /// Found documents and how well they fit, 0 is best. Nil for an empty query, which means no search at all.
    public func search(_ query: String, _ mode: SearchMode, limit: Duration = timeLimit) async throws -> [UUID: Int]? {
        let query = String(query.prefix(Self.maximumQueryLength))
        guard !query.allSatisfy(\.isWhitespace) else { return nil }
        switch mode {
        case .fuzzy: return try findWords(Folding.words(query), allowsTypos: true)
        case .exact: return try findPhrase(Folding.words(query))
        case .regex: return try await findPattern(query, ContinuousClock.now + limit)
        }
    }

    /// Every word must be somewhere in the document. The worst word decides the rank.
    private func findWords(_ words: [String], allowsTypos: Bool) throws -> [UUID: Int] {
        var ranks: [[UInt8]] = []
        let none = UInt8.max
        for word in Set(words) {
            try Task.checkCancellation()
            let bytes = Array(word.utf8)
            ranks.append(vocabulary.tokens.map { Nearness.rank(bytes, in: $0, allowsTypos: allowsTypos).map(UInt8.init) ?? none })
        }
        try Task.checkCancellation()
        var found: [UUID: Int] = [:]
        for (id, entry) in entries {
            var worst: UInt8 = 0
            for rank in ranks {
                var best = none
                for word in entry.words { best = min(best, rank[Int(word)]) }
                worst = max(worst, best)
                if worst == none { break }
            }
            if worst != none { found[id] = Int(worst) }
        }
        return found
    }

    /// The words in this order, whatever the spaces and line breaks between them.
    private func findPhrase(_ words: [String]) throws -> [UUID: Int] {
        let candidates = try findWords(words, allowsTypos: false)
        guard words.count > 1 else { return candidates.mapValues { _ in 0 } }
        let phrase = Array(words.joined(separator: " ").utf8)
        var found: [UUID: Int] = [:]
        for id in candidates.keys {
            try Task.checkCancellation()
            guard let fields = entries[id]?.document.fields else { continue }
            let isFound = fields.contains { Nearness.firstPlace(of: phrase, in: Array(Folding.words($0).joined(separator: " ").utf8)) != nil }
            if isFound { found[id] = 0 }
        }
        return found
    }

    /// Split over a few processor cores, because one expression has to read every text.
    private func findPattern(_ pattern: String, _ deadline: ContinuousClock.Instant) async throws -> [UUID: Int] {
        let pattern = try GuardedPattern(pattern, ignoresCase: true), documents = entries.values.map(\.document)
        let parts = min(4, max(1, ProcessInfo.processInfo.activeProcessorCount)), size = max(1, (documents.count + parts - 1) / parts)
        return try await withThrowingTaskGroup(of: [UUID].self) { group in
            for start in stride(from: 0, to: documents.count, by: size) {
                let part = documents[start..<min(start + size, documents.count)]
                group.addTask { try Self.find(pattern, in: part, before: deadline) }
            }
            var found: [UUID: Int] = [:]
            for try await ids in group { for id in ids { found[id] = 0 } }
            return found
        }
    }

    private static func find(_ pattern: GuardedPattern, in documents: ArraySlice<SearchDocument>, before deadline: ContinuousClock.Instant) throws -> [UUID] {
        do {
            return try documents.filter { document in
                try Task.checkCancellation()
                return try document.fields.contains { try pattern.matches($0, before: deadline) }
            }.map(\.id)
        } catch let error as CodedError where error.code == .scanTimeout {
            // The pattern stops in the same way when the search is canceled.
            try Task.checkCancellation()
            throw CodedError(.searchTimeout)
        }
    }
}
