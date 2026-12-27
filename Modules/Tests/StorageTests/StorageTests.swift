import Core
import CryptoKit
import Foundation
import Testing
@testable import FileSecurity
@testable import Storage

private final class Bench {
    let folder = FileManager.default.temporaryDirectory.appending(path: "archive-\(UUID().uuidString)")
    let vault = Vault(key: SymmetricKey(size: .bits256))
    func open(_ vault: Vault? = nil) throws -> Archive { try Archive(folder: folder, vault: vault ?? self.vault) }
    var database: URL { folder.appending(path: "archive.db") }
    var pictures: [String] { get throws { try FileManager.default.contentsOfDirectory(atPath: folder.appending(path: "Pictures").path) } }
    deinit { do { try FileManager.default.removeItem(at: folder) } catch { Issue.record(error) } }
}

private func text(_ text: String, _ kind: ItemKind = .text, date: Date = Date()) -> CapturedItem {
    CapturedItem(kind: kind, text: text, sourceApp: "com.example.editor", date: date)
}

private func picture(_ text: String = "", width: Int = 800, height: Int = 500, seed: UInt8 = 1, date: Date = Date()) throws -> CapturedItem {
    let pixels = Data((0..<(width * height)).flatMap { [UInt8(truncatingIfNeeded: $0 / width), seed, 9, 255] })
    let raw = try #require(RawPicture(width: width, height: height, pixels: pixels))
    return CapturedItem(kind: .image, text: text, picture: raw, sourceApp: nil, date: date)
}

@Suite struct ArchiveTests {
    @Test func everythingSurvivesARestart() async throws {
        let bench = Bench()
        let long = String(repeating: "ığ😀", count: 30_000), image = try picture("words")
        var archive = try bench.open()
        let first = try await archive.add(text(long, date: Date(timeIntervalSinceNow: -60))), second = try await archive.add(image)
        let folder = Folder(name: "Work")
        try await archive.save(folder)
        try await archive.update([first.id]) { $0.name = "Name"; $0.note = "Note"; $0.tags = ["a", " A ", "b", ""]; $0.folder = folder.id }
        archive = try bench.open()
        let records = await archive.allRecords()
        #expect(records.map(\.id) == [second.id, first.id])
        #expect(records[1].tags == ["a", "b"] && records[1].name == "Name" && records[1].folder == folder.id)
        #expect(!records[1].isExcerptComplete && records[0].isExcerptComplete)
        #expect(try await archive.text(of: first.id) == long)
        #expect(try await archive.text(of: second.id) == "words")
        #expect(try await archive.picture(of: second.id) == image.picture)
        let small = try await archive.thumbnail(of: second.id)
        #expect(small.width == Limits.thumbnailSide && small.height == 225)
        #expect(await archive.allFolders() == [folder])
        #expect(await archive.damagedCount == 0)
    }

    @Test func sameContentIsKeptOnce() async throws {
        let bench = Bench(), archive = try bench.open()
        let first = try await archive.add(text("same", date: Date(timeIntervalSinceNow: -100)))
        _ = try await archive.add(text("other"))
        let again = try await archive.add(text("same", date: Date(timeIntervalSinceNow: 1)))
        #expect(again.id == first.id)
        #expect(await archive.allRecords().map(\.excerpt) == ["same", "other"])
        _ = try await archive.add(text("same", .link))
        _ = try await archive.add(try picture(seed: 1))
        _ = try await archive.add(try picture(seed: 2))
        _ = try await archive.add(try picture(seed: 2))
        #expect(await archive.allRecords().count == 5)
        // A copy in the trash must not swallow a new one.
        try await archive.moveToTrash([first.id])
        #expect(try await archive.add(text("same")).id != first.id)
    }

    @Test func aMovedCardKeepsItsPlaceUntilItIsCopiedAgain() async throws {
        let bench = Bench(), place = Date(timeIntervalSince1970: 1_000.123)
        var archive = try bench.open()
        let record = try await archive.add(text("a"))
        try await archive.update([record.id]) { $0.position = place }
        archive = try bench.open()
        #expect(await archive.allRecords().first?.order == place)
        #expect(await archive.allRecords().first?.date == record.date)
        #expect(try await archive.add(text("a")).position == nil)
    }

    @Test func undoBringsBackTheOldDetails() async throws {
        let bench = Bench(), archive = try bench.open()
        let a = try await archive.add(text("a", date: Date(timeIntervalSinceNow: -500))), b = try await archive.add(text("b"))
        let before = await archive.allRecords()
        try await archive.moveToTrash([a.id, b.id])
        try await archive.revert(to: before)
        #expect(await archive.allRecords() == before)
        try await archive.deleteForever([a.id])
        try await archive.revert(to: before)
        #expect(await archive.allRecords().map(\.id) == [b.id])
    }

    @Test func nothingReadableIsOnDisk() async throws {
        let bench = Bench(), archive = try bench.open()
        let words = ["unmistakable", "com.example.editor", "secretname", "secretnote", "secrettag", "secretfolder"]
        let record = try await archive.add(text("unmistakable words"))
        let image = try await archive.add(try picture("unmistakable"))
        let folder = Folder(name: "secretfolder")
        try await archive.save(folder)
        try await archive.update([record.id, image.id]) { $0.name = "secretname"; $0.note = "secretnote"; $0.tags = ["secrettag"]; $0.folder = folder.id }
        try await archive.moveToTrash([record.id])
        let files = try #require(FileManager.default.enumerator(at: bench.folder, includingPropertiesForKeys: nil)).allObjects.compactMap { $0 as? URL }
        #expect(files.count >= 3)
        for file in files {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            let isFolder = attributes[.type] as? FileAttributeType == .typeDirectory
            #expect(attributes[.posixPermissions] as? Int == (isFolder ? 0o700 : 0o600))
            if isFolder { continue }
            let data = try Data(contentsOf: file)
            for word in words {
                #expect(data.range(of: Data(word.utf8)) == nil)
                #expect(data.range(of: try #require(word.data(using: .utf16LittleEndian))) == nil)
            }
            // A run of equal pixels would show up as a repeated pattern.
            #expect(data.range(of: Data([0, 1, 9, 255, 0, 1, 9, 255])) == nil)
        }
    }

    @Test func deletedRecordsLeaveNoTrace() async throws {
        let bench = Bench(), archive = try bench.open()
        let record = try await archive.add(try picture("x"))
        let sealed = try Data(contentsOf: bench.folder.appending(path: "Pictures/\(record.id.uuidString)"))
        #expect(!sealed.isEmpty)
        let id = withUnsafeBytes(of: record.id.uuid) { Data($0) }
        #expect(try Data(contentsOf: bench.database).range(of: id) != nil)
        try await archive.deleteForever([record.id])
        #expect(try bench.pictures.isEmpty)
        #expect(try Data(contentsOf: bench.database).range(of: id) == nil)
        await #expect(throws: CodedError(.recordMissing)) { try await archive.text(of: record.id) }
        #expect(await archive.allRecords().isEmpty)
    }

    @Test func wrongKeyShowsNothingAndDeletesNothing() async throws {
        let bench = Bench()
        let record = try await bench.open().add(text("hello"))
        let other = try bench.open(Vault(key: SymmetricKey(size: .bits256)))
        #expect(await other.allRecords().isEmpty)
        #expect(await other.damagedCount == 1)
        #expect(try await bench.open().text(of: record.id) == "hello")
    }

    @Test func swappedAndDamagedDataIsNoticed() async throws {
        let bench = Bench()
        var archive = try bench.open()
        let a = try await archive.add(text("aaa")), b = try await archive.add(text("bbb"))
        let image = try await archive.add(try picture()), other = try await archive.add(try picture(seed: 2))
        let database = try Database(bench.database)
        func bytes(_ record: Record) -> Database.Value { .blob(withUnsafeBytes(of: record.id.uuid) { Data($0) }) }
        // An attacker puts the content of one record into another one.
        try database.rows("UPDATE record SET content = (SELECT content FROM record WHERE id = ?) WHERE id = ?", [bytes(a), bytes(b)])
        try database.rows("UPDATE record SET details = (SELECT details FROM record WHERE id = ?) WHERE id = ?", [bytes(b), bytes(a)])
        try database.rows("UPDATE record SET content = details WHERE id = ?", [bytes(image)])
        let folder = bench.folder.appending(path: "Pictures")
        try Data(contentsOf: folder.appending(path: image.id.uuidString)).write(to: folder.appending(path: other.id.uuidString))
        archive = try bench.open()
        #expect(await archive.damagedCount == 1)
        for record in [b, image] { await #expect(throws: CodedError(.recordDamaged)) { try await archive.text(of: record.id) } }
        await #expect(throws: CodedError(.recordDamaged)) { try await archive.picture(of: other.id) }
        try FileManager.default.removeItem(at: folder.appending(path: image.id.uuidString))
        await #expect(throws: CodedError(.recordMissing)) { try await archive.picture(of: image.id) }
    }

    @Test func brokenAndNewerDatabasesAreRefusedAndKept() throws {
        let bench = Bench()
        _ = try bench.open()
        try Database(bench.database).rows("PRAGMA user_version = 99")
        #expect(throws: CodedError(.archiveTooNew)) { try bench.open() }
        let junk = Data(repeating: 0x41, count: 8_192)
        try junk.write(to: bench.database)
        #expect(throws: CodedError(.archiveDamaged)) { try bench.open() }
        #expect(try Data(contentsOf: bench.database) == junk)
    }

    @Test func linkInPlaceOfTheDatabaseIsRefused() throws {
        let bench = Bench()
        _ = try bench.open()
        let target = bench.folder.appending(path: "other.db")
        try FileManager.default.moveItem(at: bench.database, to: target)
        try FileManager.default.createSymbolicLink(at: bench.database, withDestinationURL: target)
        #expect(throws: CodedError(.archiveDamaged)) { try Database(bench.database) }
    }

    @Test func leftoverPicturesAreRemovedAtTheStart() async throws {
        let bench = Bench()
        let record = try await bench.open().add(try picture())
        try Data("x".utf8).write(to: bench.folder.appending(path: "Pictures/\(UUID().uuidString)"))
        _ = try bench.open()
        #expect(try bench.pictures == [record.id.uuidString])
    }
}

@Suite struct CleaningTests {
    private let now = Date()
    private func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

    @Test func onlyOldUnkeptRecordsGo() async throws {
        let bench = Bench(), archive = try bench.open()
        let folder = Folder(name: "f")
        try await archive.save(folder)
        let old = try await archive.add(text("old", date: ago(7.1))), fresh = try await archive.add(text("fresh", date: ago(6.9)))
        let link = try await archive.add(text("link", .link, date: ago(7.1)))
        var kept: [UUID] = []
        for (index, edit) in ([{ $0.isPinned = true }, { $0.tags = ["t"] }, { $0.folder = folder.id }] as [@Sendable (inout Record) -> Void]).enumerated() {
            let record = try await archive.add(text("kept \(index)", date: ago(400)))
            try await archive.update([record.id], edit)
            kept.append(record.id)
        }
        let days: [ItemKind: Int] = [.text: 7, .link: 15, .image: 1]
        #expect(try await archive.clean(days, now: now) == 1)
        let left = await archive.allRecords().filter { $0.trashedAt == nil }.map(\.id)
        #expect(Set(left) == Set(kept + [fresh.id, link.id]))
        #expect(try await archive.clean(days, now: now) == 0)
        // Restored records get their full time again.
        try await archive.restore([old.id], now: now)
        #expect(try await archive.clean(days, now: now) == 0)
        try await archive.moveToTrash([old.id], now: ago(29.9))
        #expect(try await archive.clean(days, now: now) == 0)
        #expect(try await archive.clean(days, now: now.addingTimeInterval(86_400)) >= 1)
        let remaining = await archive.allRecords().map(\.id)
        #expect(!remaining.contains(old.id))
    }
}

@Suite struct FolderTests {
    @Test func foldersCannotFormACircle() async throws {
        let bench = Bench(), archive = try bench.open()
        var top = Folder(name: " top ")
        let middle = Folder(name: "middle", parent: top.id)
        try await archive.save(top)
        try await archive.save(middle)
        for parent in [top.id, middle.id, UUID()] {
            top.parent = parent
            let changed = top
            await #expect(throws: CodedError(.recordMissing)) { try await archive.save(changed) }
        }
        #expect(await archive.allFolders().map(\.name) == ["middle", "top"])
    }

    @Test func deletingAFolderKeepsItsRecords() async throws {
        let bench = Bench()
        var archive = try bench.open()
        let top = Folder(name: "top"), middle = Folder(name: "middle", parent: top.id), low = Folder(name: "low", parent: middle.id)
        for folder in [top, middle, low] { try await archive.save(folder) }
        let record = try await archive.add(text("x"))
        try await archive.update([record.id]) { $0.folder = middle.id }
        try await archive.deleteFolder(middle.id)
        #expect(await archive.allRecords().first?.folder == top.id)
        try await archive.deleteFolder(top.id)
        archive = try bench.open()
        #expect(await archive.allFolders().map(\.parent) == [nil])
        #expect(await archive.allRecords().first?.folder == nil)
        #expect(await archive.allRecords().first?.isPinned == true)
    }

    @Test func unknownRecordsChangeNothing() async throws {
        let bench = Bench(), archive = try bench.open()
        let record = try await archive.add(text("x"))
        await #expect(throws: CodedError(.recordMissing)) { try await archive.update([record.id, UUID()]) { $0.name = "new" } }
        #expect(await archive.allRecords().first?.name == "")
        try await archive.update([record.id]) { $0.folder = UUID() }
        #expect(await archive.allRecords().first?.folder == nil)
    }
}

@Suite struct SpeedTests {
    @Test func tenThousandRecordsOpenQuickly() async throws {
        let bench = Bench()
        let archive = try bench.open()
        // Written directly in one transaction. Copies arrive one at a time in real life.
        let database = try Database(bench.database)
        try database.transaction {
            for index in 0..<10_000 {
                let record = Record(text("made-up text number \(index) with a few more words"), fingerprint: Data("\(index)".utf8))
                let details = try bench.vault.seal(try JSONEncoder().encode(record), for: SealContext(.details, record: record.id, schema: 1))
                try database.rows("INSERT INTO record (id, details, content) VALUES (?, ?, ?)",
                                  [.blob(withUnsafeBytes(of: record.id.uuid) { Data($0) }), .blob(details), .blob(details)])
            }
        }
        _ = archive
        var start = ContinuousClock.now
        let full = try bench.open()
        let opening = start.duration(to: .now)
        #expect(await full.allRecords().count == 10_000)
        start = .now
        _ = try await full.add(text("one more"))
        let adding = start.duration(to: .now)
        print("MEASURE open \(opening) add \(adding)")
        #expect(opening < .seconds(3) && adding < .seconds(1))
    }
}
