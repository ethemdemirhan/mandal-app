import Core
import FileSecurity
import Foundation
import Storage
import Testing
@testable import Shelves

/// Real records from an archive in a temporary folder, because only the archive can make them.
private func records(_ items: [(String, ItemKind)]) async throws -> [Record] {
    let folder = FileManager.default.temporaryDirectory.appending(path: "shelves-\(UUID().uuidString)")
    let archive = try Archive(folder: folder, vault: .temporary())
    let start = Date()
    for (index, item) in items.enumerated() {
        try await archive.add(CapturedItem(kind: item.1, text: item.0, sourceApp: nil, date: start.addingTimeInterval(-Double(index))))
    }
    try Archive.erase(folder)
    return await archive.allRecords()
}

private let kinds: [ItemKind] = [.image, .text, .link]

@Suite struct ShelfStateTests {
    private func state(_ items: [(String, ItemKind)]) async throws -> (ShelfState, [String: UUID]) {
        let all = try await records(items)
        var state = ShelfState()
        state.show(all, kinds: kinds)
        return (state, Dictionary(uniqueKeysWithValues: all.map { ($0.excerpt, $0.id) }))
    }

    @Test func startsAtTheNewestCard() async throws {
        let (state, ids) = try await state([("l1", .link), ("t1", .text), ("t2", .text)])
        #expect(state.shelves.map(\.kind) == kinds)
        #expect(state.shelves.map(\.records.count) == [0, 2, 1])
        #expect(state.focus == ids["l1"] && state.selected.map(\.excerpt) == ["l1"])
    }

    @Test func arrowsMoveAndStopAtTheEdges() async throws {
        var (state, ids) = try await state([("t1", .text), ("t2", .text), ("t3", .text), ("l1", .link)])
        for (direction, expected) in [(.left, "t1"), (.right, "t2"), (.right, "t3"), (.right, "t3"), (.down, "l1"), (.down, "l1"),
                                      (.up, "t1"), (.up, "t1")] as [(ShelfState.Direction, String)] {
            state.move(direction)
            #expect(state.focus == ids[expected])
        }
        state.move(.right, extending: true)
        #expect(state.selected.map(\.excerpt) == ["t1", "t2"])
        state.move(.right)
        #expect(state.selected.map(\.excerpt) == ["t3"])
    }

    @Test func emptyShelvesDoNotBreakAnything() {
        var state = ShelfState()
        state.show([], kinds: kinds)
        for direction in [ShelfState.Direction.left, .right, .up, .down] { state.move(direction) }
        state.selectAll()
        state.toggle(UUID())
        state.extend(to: UUID())
        state.apply([UUID(): 0])
        #expect(state.focus == nil && state.selection.isEmpty && state.shelves.isEmpty)
    }

    @Test func clicksSelectSeveralCards() async throws {
        var (state, ids) = try await state([("t1", .text), ("t2", .text), ("t3", .text), ("t4", .text), ("l1", .link)])
        func id(_ name: String) throws -> UUID { try #require(ids[name]) }
        state.select(try id("t2"))
        state.extend(to: try id("t4"))
        #expect(state.selected.map(\.excerpt) == ["t2", "t3", "t4"])
        state.toggle(try id("t3"))
        state.toggle(try id("l1"))
        #expect(state.selected.map(\.excerpt) == ["t2", "t4", "l1"])
        state.toggle(try id("l1"))
        #expect(state.selected.count == 2 && state.focus.map(state.selection.contains) == true)
        state.selectAll()
        #expect(state.selected.count == 4)
    }

    @Test func focusMovesToTheNeighborOfADeletedCard() async throws {
        var (state, ids) = try await state([("t1", .text), ("t2", .text), ("t3", .text)])
        let all = state.shelves[1].records
        state.select(try #require(ids["t2"]))
        state.show(all.filter { $0.excerpt != "t2" }, kinds: kinds)
        #expect(state.focus == ids["t3"])
        state.show(all.filter { $0.excerpt == "t1" }, kinds: kinds)
        #expect(state.focus == ids["t1"] && state.selected.count == 1)
    }

    @Test func pinnedCardsComeFirst() async throws {
        let all = try await records([("t1", .text), ("t2", .text), ("t3", .text)]).map { old in
            var record = old
            record.isPinned = old.excerpt == "t3"
            return record
        }
        var state = ShelfState()
        state.show(all, kinds: [.text])
        #expect(state.shelves.first?.records.map(\.excerpt) == ["t3", "t1", "t2"])
        #expect(state.focused?.excerpt == "t1")
    }

    /// The texts themselves are tested in SearchTests.
    @Test func searchShowsTheBestCardFirst() async throws {
        var (state, ids) = try await state([("t1", .text), ("t2", .text), ("t3", .text), ("l1", .link)])
        func id(_ name: String) throws -> UUID { try #require(ids[name]) }
        state.apply([try id("t1"): 3, try id("t3"): 0, try id("t2"): 3])
        #expect(state.shelves.map(\.kind) == [.text])
        #expect(state.shelves.first?.records.map(\.excerpt) == ["t3", "t1", "t2"])
        #expect(state.focused?.excerpt == "t3" && state.selected.count == 1)
        state.apply([:])
        #expect(state.shelves.isEmpty && state.focus == nil)
        state.apply(nil)
        #expect(state.shelves.count == 3 && state.focused?.excerpt == "t1")
    }
}
