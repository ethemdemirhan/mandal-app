import Core
import FileSecurity
import Foundation
import Storage
import Testing
@testable import Shelves

private struct Bench {
    let archive: Archive
    let ids: [String: UUID]

    /// Copies are one hour apart, newest first.
    init(_ items: [(String, ItemKind, String?)]) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "library-\(UUID().uuidString)")
        archive = try Archive(folder: folder, vault: .temporary())
        var ids: [String: UUID] = [:]
        for (index, item) in items.enumerated() {
            ids[item.0] = try await archive.add(CapturedItem(
                kind: item.1, text: item.0, sourceApp: item.2, date: Date().addingTimeInterval(-3_600 * Double(index)))).id
        }
        self.ids = ids
    }

    func id(_ name: String) throws -> UUID { try #require(ids[name]) }
    func state() async -> LibraryState {
        var state = LibraryState()
        state.show(await archive.allRecords(), folders: await archive.allFolders())
        return state
    }
}

@Suite struct LibraryStateTests {
    private func bench() async throws -> Bench {
        try await Bench([("a", .text, "app.one"), ("b", .link, "app.two"), ("c", .text, nil), ("d", .text, "app.one")])
    }

    @Test func sectionsShowTheirRecords() async throws {
        let bench = try await bench()
        let outer = Folder(name: "Outer"), inner = Folder(name: "Inner", parent: outer.id)
        try await bench.archive.save(outer)
        try await bench.archive.save(inner)
        try await bench.archive.update([bench.id("a")]) { $0.folder = inner.id; $0.tags = ["Work"] }
        try await bench.archive.update([bench.id("b")]) { $0.isPinned = true; $0.tags = ["work", "x"] }
        try await bench.archive.moveToTrash([bench.id("d")])
        var state = await bench.state()
        #expect(state.tags.map { $0.lowercased() } == ["work", "x"])
        let expected: [(LibraryState.Section, [String])] = [
            (.all, ["a", "b", "c"]), (.pinned, ["b"]), (.trash, ["d"]), (.folder(outer.id), ["a"]), (.folder(inner.id), ["a"]),
            (.tag("WORK"), ["a", "b"]),
        ]
        for (section, names) in expected {
            state.section = section
            #expect(state.visible.map(\.excerpt) == names)
        }
        #expect(state.tree.map(\.folder.name) == ["Outer", "Inner"] && state.tree.map(\.depth) == [0, 1])
    }

    @Test func filtersCombine() async throws {
        let bench = try await bench()
        var state = await bench.state()
        state.sourceApp = "app.one"
        #expect(state.visible.map(\.excerpt) == ["a", "d"])
        state.hits = [try bench.id("d"): 0, try bench.id("a"): 2, try bench.id("b"): 1]
        #expect(state.visible.map(\.excerpt) == ["d", "a"])
        state.kind = .link
        #expect(state.visible.isEmpty)
        state.hits = nil
        state.sourceApp = nil
        #expect(state.visible.map(\.excerpt) == ["b"])
    }

    @Test func periodsUseTheClock() async throws {
        let bench = try await bench()
        for (days, week, month) in [(0.0, 4, 4), (8, 0, 4), (31, 0, 0)] {
            var state = LibraryState { Date().addingTimeInterval(days * 86_400) }
            state.show(await bench.archive.allRecords(), folders: [])
            state.period = .week
            #expect(state.visible.count == week)
            state.period = .month
            #expect(state.visible.count == month)
            state.period = .any
            #expect(state.visible.count == 4)
        }
    }

    @Test func removedFoldersTagsAndAppsLeaveTheFilter() async throws {
        let bench = try await bench(), folder = Folder(name: "F")
        try await bench.archive.save(folder)
        var state = await bench.state()
        state.section = .folder(folder.id)
        state.sourceApp = "app.two"
        try await bench.archive.deleteFolder(folder.id)
        try await bench.archive.deleteForever([bench.id("b")])
        state.show(await bench.archive.allRecords(), folders: await bench.archive.allFolders())
        #expect(state.section == .all && state.sourceApp == nil && state.visible.count == 3)
    }

    @Test func selectionFollowsWhatIsVisible() async throws {
        let bench = try await bench()
        var state = await bench.state()
        state.move(by: 1)
        #expect(state.selected.map(\.excerpt) == ["a"])
        state.move(by: 2)
        state.move(by: 5)
        #expect(state.selected.map(\.excerpt) == ["c"])
        state.extend(to: try bench.id("a"))
        state.toggle(try bench.id("b"))
        #expect(state.selected.map(\.excerpt) == ["a", "c"])
        state.selectAll()
        state.kind = .link
        #expect(state.selected.map(\.excerpt) == ["b"] && state.focus == bench.ids["b"])
        state.section = .trash
        #expect(state.selected.isEmpty && state.focus == nil)
        state.move(by: 1)
        state.selectAll()
        #expect(state.selected.isEmpty)
    }
}

@Suite struct ExportNameTests {
    @Test(arguments: [
        ("../../etc/passwd", "etc passwd"), ("/a:b\\c", "a b c"), (".hidden", "hidden"), ("  \u{202E}gnp.x \u{0} ", "gnp.x"),
        ("Çağrı notu (2)", "Çağrı notu (2)"), ("first\nsecond", "first"), ("...", ""), ("name...", "name"),
    ])
    func unsafeCharactersDisappear(_ text: String, _ expected: String) {
        #expect(ExportNames.clean(text) == expected)
    }

    @Test func namesAreShortAndUnique() async throws {
        let bench = try await Bench([("Same", .text, nil), ("same ", .text, nil), ("///", .text, nil), (String(repeating: "x", count: 500), .text, nil)])
        var names = ExportNames()
        let result = await bench.archive.allRecords().map { names.next(for: $0, fallback: "Text") }
        #expect(result == ["Same.txt", "same 2.txt", "Text.txt", String(repeating: "x", count: 60) + ".txt"])
        var others = ExportNames(existing: ["SAME.TXT"])
        let first = try #require(await bench.archive.allRecords().first)
        #expect(others.next(for: first, fallback: "Text") == "Same 2.txt")
    }
}
