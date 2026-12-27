import Core
import Foundation
import Testing
@testable import Search

private func engine(_ texts: [String]) async -> (SearchEngine, [UUID: String]) {
    let documents = texts.map { SearchDocument(id: UUID(), fields: [$0]) }, engine = SearchEngine()
    await engine.update(documents)
    return (engine, Dictionary(uniqueKeysWithValues: zip(documents.map(\.id), texts)))
}

private func find(_ query: String, _ mode: SearchMode = .fuzzy, in texts: [String]) async throws -> Set<String> {
    let (engine, names) = await engine(texts)
    return Set(try await engine.search(query, mode)?.keys.compactMap { names[$0] } ?? [])
}

@Suite struct SearchTests {
    @Test(arguments: [("ISPARTA", "ısparta"), ("isparta", "ISPARTA"), ("istanbul", "İSTANBUL"), ("İSTANBUL", "istanbul"),
                      ("İzmir", "Izmir"), ("izmir", "Izmir"), ("Izmir", "İzmir"), ("cagri", "Çağrı"), ("ÇAĞRI", "çağrı"), ("two one", "one and two"), ("exam", "https://example.com/page"),
                      ("com/pa", "https://example.com/page")])
    func findsText(_ query: String, _ text: String) async throws {
        for mode in [SearchMode.fuzzy, .exact] where !query.contains(" ") {
            #expect(try await find(query, mode, in: ["something else", text]) == [text])
        }
        #expect(try await find(query, in: ["something else", text]) == [text])
    }

    @Test(arguments: [("meetng", "Meeting moved"), ("meetign", "Meeting moved"), ("meeeting", "Meeting moved"), ("exmaple", "https://example.com"),
                      ("fatura", "faturra no"), ("anahtsr", "anahtar kelime"), ("ıstanbll", "İstanbul gezisi")])
    func forgivesTypos(_ query: String, _ text: String) async throws {
        #expect(try await find(query, in: ["unrelated words here", text]) == [text])
        #expect(try await find(query, .exact, in: [text]).isEmpty)
    }

    @Test(arguments: [("cat", "cut"), ("meeting", "eating"), ("folder", "colder"), ("house", "hour"), ("abcd", "wxyz")])
    func doesNotGuessWildly(_ query: String, _ text: String) async throws {
        #expect(try await find(query, in: [text]).isEmpty)
    }

    @Test func betterMatchesRankFirst() async throws {
        let (engine, names) = await engine(["note", "notebook", "keynote", "nothe"])
        let ranks = try #require(try await engine.search("note", .fuzzy))
        #expect(ranks.sorted { $0.value < $1.value }.map { names[$0.key] } == ["note", "notebook", "keynote", "nothe"])
    }

    @Test func exactKeepsTheOrderOfWords() async throws {
        let texts = ["blue folder", "folder blue", "Blue\n  Folder x", "blue big folder"]
        #expect(try await find("blue folder", .exact, in: texts) == [texts[0], texts[2]])
        #expect(try await find("blue folder", in: texts) == Set(texts))
    }

    @Test func patternsWork() async throws {
        let texts = ["Order 1234", "Order abc", "ORDER 99"]
        #expect(try await find("order [0-9]+", .regex, in: texts) == [texts[0], texts[2]])
        for bad in ["(", "[a", "a*", "x{2,1}"] {
            await #expect(throws: CodedError(.ruleInvalid)) { _ = try await find(bad, .regex, in: texts) }
        }
    }

    @Test(arguments: ["(a+)+$", "(a|aa)+$", "(.*a){20}$"])
    func hostilePatternsStopInTime(_ pattern: String) async throws {
        let (engine, _) = await engine(Array(repeating: String(repeating: "a", count: 5_000) + "!", count: 20))
        let start = ContinuousClock.now
        await #expect(throws: CodedError(.searchTimeout)) { _ = try await engine.search(pattern, .regex, limit: .milliseconds(100)) }
        #expect(ContinuousClock.now - start < .seconds(1))
    }

    @Test func canceledSearchStops() async throws {
        let (engine, _) = await engine([String(repeating: "a", count: 5_000) + "!"])
        let task = Task { try await engine.search("(a+)+$", .regex, limit: .seconds(20)) }
        try await Task.sleep(for: .milliseconds(50))
        let start = ContinuousClock.now
        task.cancel()
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(ContinuousClock.now - start < .seconds(1))
    }

    @Test func emptyQueriesAreNoSearch() async throws {
        let (engine, _) = await engine(["a"])
        for query in ["", "  \n"] { #expect(try await engine.search(query, .regex) == nil) }
        #expect(try await engine.search(String(repeating: "x", count: 100_000), .fuzzy)?.isEmpty == true)
    }

    @Test func removedTextIsForgotten() async throws {
        let first = SearchDocument(id: UUID(), fields: ["first"]), second = SearchDocument(id: UUID(), fields: ["second"]), engine = SearchEngine()
        await engine.update([first, second])
        await engine.update([second, SearchDocument(id: UUID(), fields: ["third"])])
        #expect(try await engine.search("first", .fuzzy)?.isEmpty == true)
        #expect(try await engine.search("third", .fuzzy)?.count == 1)
        await engine.update([SearchDocument(id: second.id, fields: ["changed"])])
        #expect(try await engine.search("second", .fuzzy)?.isEmpty == true)
        #expect(try await engine.search("changed", .fuzzy)?.keys.first == second.id)
    }

    /// Target from the plan: under 50 ms for 10,000 short records. The limit here is looser, because test machines are shared.
    @Test func tenThousandRecordsAreFast() async throws {
        let words = (0..<8_000).map { "word\($0)\(["en", "ing", "lar", "de"][$0 % 4])" }
        let documents = (0..<10_000).map { index in
            SearchDocument(id: UUID(), fields: [(0..<25).map { words[(index * 31 + $0 * 977) % words.count] }.joined(separator: " ")])
        }
        let engine = SearchEngine(), clock = ContinuousClock()
        let build = await clock.measure { await engine.update(documents) }
        var times: [String] = []
        for (query, mode) in [("word123", SearchMode.fuzzy), ("wrod77ing wor", .fuzzy), ("word31en", .exact), ("word3[0-9]lar", .regex)] {
            let start = clock.now
            _ = try await engine.search(query, mode)
            let time = clock.now - start
            times.append("\(mode.rawValue) \(time)")
            if mode != .regex { #expect(time < .milliseconds(200)) }
        }
        try FileHandle.standardError.write(contentsOf: Data("SEARCH-TIMES build \(build), \(times.joined(separator: ", "))\n".utf8))
    }
}
