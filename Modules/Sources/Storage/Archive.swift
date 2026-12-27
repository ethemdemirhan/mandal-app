import Core
import CryptoKit
import FileSecurity
import Foundation

/// The encrypted archive. Names, notes, texts and thumbnails are sealed in a database, pictures in one file each.
///
/// What stays visible on disk: how many records there are, their sizes and the times of the files.
public actor Archive {
    public static let trashDays = 30
    static let schema: UInt32 = 1
    private static let maximumNameLength = 500, maximumNoteLength = 20_000, maximumTags = 50

    private let database: Database
    private let vault: Vault
    private let pictures: URL
    private var records: [UUID: Record] = [:]
    private var folders: [UUID: Folder] = [:]
    /// Records that could not be opened. They are kept, because a later version may be able to read them.
    public private(set) var damagedCount = 0

    public static func exists(in folder: URL) -> Bool { FileManager.default.fileExists(atPath: databaseURL(folder).path) }
    private static func databaseURL(_ folder: URL) -> URL { folder.appending(path: "archive.db") }
    private static func picturesURL(_ folder: URL) -> URL { folder.appending(path: "Pictures") }

    public init(folder: URL, vault: Vault) throws {
        self.vault = vault
        pictures = Self.picturesURL(folder)
        try PrivateFolder.create(folder)
        try PrivateFolder.create(pictures)
        let url = Self.databaseURL(folder)
        let database = try Database(url)
        do { try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path) } catch {
            throw CodedError(.fileWriteFailed)
        }
        guard case .integer(let version)? = try database.rows("PRAGMA user_version").first?.first else { throw CodedError(.archiveDamaged) }
        switch version {
        case 0:
            try database.transaction {
                try database.rows("CREATE TABLE record (id BLOB PRIMARY KEY, details BLOB NOT NULL, content BLOB NOT NULL, thumbnail BLOB) WITHOUT ROWID")
                try database.rows("CREATE TABLE folder (id BLOB PRIMARY KEY, details BLOB NOT NULL) WITHOUT ROWID")
                try database.rows("PRAGMA user_version = \(Self.schema)")
            }
        case Int64(Self.schema): break
        default: throw CodedError(.archiveTooNew)
        }
        self.database = database
        var known: Set<String> = []
        for row in try database.rows("SELECT id, details FROM record") {
            guard let (id, sealed) = Self.pair(row) else { throw CodedError(.archiveDamaged) }
            known.insert(id.uuidString)
            do {
                let record = try JSONDecoder().decode(Record.self, from: vault.open(sealed, for: Self.context(.details, id)))
                guard record.id == id else { throw CodedError(.recordDamaged) }
                records[id] = record
            } catch { damagedCount += 1 }
        }
        for row in try database.rows("SELECT id, details FROM folder") {
            guard let (id, sealed) = Self.pair(row) else { throw CodedError(.archiveDamaged) }
            do { folders[id] = try JSONDecoder().decode(Folder.self, from: vault.open(sealed, for: Self.context(.details, id))) } catch {
                damagedCount += 1
            }
        }
        try Self.removeOrphans(pictures, known)
    }

    /// Pictures whose record was never written or is already gone, for example after a power cut.
    private static func removeOrphans(_ folder: URL, _ known: Set<String>) throws {
        do {
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) where !known.contains(name) {
                try FileManager.default.removeItem(at: folder.appending(path: name))
            }
        } catch { throw CodedError(.fileWriteFailed) }
    }

    // MARK: Reading

    /// Newest first, with the trash.
    public func allRecords() -> [Record] { records.values.sorted { $0.date > $1.date } }
    public func allFolders() -> [Folder] { folders.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }

    public func text(of id: UUID) throws -> String {
        guard records[id] != nil, case .blob(let sealed)? = try database.rows(
            "SELECT content FROM record WHERE id = ?", [.blob(Self.bytes(id))]).first?.first else { throw CodedError(.recordMissing) }
        guard let text = String(data: try vault.open(sealed, for: Self.context(.content, id)), encoding: .utf8) else {
            throw CodedError(.recordDamaged)
        }
        return text
    }

    public func picture(of id: UUID) throws -> RawPicture {
        guard let record = records[id], let width = record.pictureWidth, let height = record.pictureHeight else {
            throw CodedError(.recordMissing)
        }
        guard let data = try pictureFile(id).read(with: vault) else { throw CodedError(.recordMissing) }
        return try PictureCoding.decode(data, width: width, height: height)
    }

    public func thumbnail(of id: UUID) throws -> RawPicture {
        guard case .blob(let sealed)? = try database.rows(
            "SELECT thumbnail FROM record WHERE id = ?", [.blob(Self.bytes(id))]).first?.first else { throw CodedError(.recordMissing) }
        // Size first, four bytes each.
        let data = try vault.open(sealed, for: Self.context(.thumbnail, id))
        guard data.count > 8 else { throw CodedError(.recordDamaged) }
        let size = data.prefix(8).map(Int.init)
        let width = size[0..<4].reduce(0) { $0 << 8 | $1 }, height = size[4..<8].reduce(0) { $0 << 8 | $1 }
        return try PictureCoding.decode(Data(data.dropFirst(8)), width: width, height: height)
    }

    // MARK: Adding

    /// Copying the same thing again moves the old record to the top instead of adding a second one.
    @discardableResult
    public func add(_ item: CapturedItem) throws -> Record {
        var hash = SHA256()
        hash.update(data: Data(item.kind.rawValue.utf8))
        if let picture = item.picture {
            hash.update(data: Data("\(picture.width)x\(picture.height)".utf8))
            hash.update(data: picture.pixels)
        } else { hash.update(data: Data(item.text.utf8)) }
        let fingerprint = Data(hash.finalize())
        if var known = records.values.first(where: { $0.fingerprint == fingerprint && $0.trashedAt == nil }) {
            known.date = max(known.date, item.date)
            known.sourceApp = item.sourceApp
            known.position = nil
            try write([known])
            return known
        }
        let record = Record(item, fingerprint: fingerprint)
        var values: [Database.Value] = [
            .blob(Self.bytes(record.id)), .blob(try sealedDetails(record, record.id)),
            .blob(try vault.seal(Data(item.text.utf8), for: Self.context(.content, record.id))),
        ]
        if let picture = item.picture {
            let small = try picture.scaled(toFit: Limits.thumbnailSide)
            var data = Data([small.width, small.height].flatMap { size in [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: size >> $0) } })
            data.append(try PictureCoding.encode(small))
            values.append(.blob(try vault.seal(data, for: Self.context(.thumbnail, record.id))))
            // The file comes first. If the record then fails, the next start removes the file.
            try pictureFile(record.id).write(try PictureCoding.encode(picture), with: vault)
        }
        let marks = Array(repeating: "?", count: values.count).joined(separator: ", ")
        do {
            try database.rows("INSERT INTO record (id, details, content\(item.picture == nil ? "" : ", thumbnail")) VALUES (\(marks))", values)
        } catch {
            if item.picture != nil { try pictureFile(record.id).delete() }
            throw error
        }
        records[record.id] = record
        return record
    }

    // MARK: Changing

    /// Changes name, note, tags, folder or pin of several records together.
    public func update(_ ids: Set<UUID>, _ edit: @Sendable (inout Record) -> Void) throws {
        try write(try existing(ids).map { old in
            var record = old
            edit(&record)
            record.name = String(record.name.prefix(Self.maximumNameLength))
            record.note = String(record.note.prefix(Self.maximumNoteLength))
            var seen: Set<String> = []
            record.tags = record.tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0.count <= Self.maximumNameLength && seen.insert($0.lowercased()).inserted }
            record.tags = Array(record.tags.prefix(Self.maximumTags))
            if let folder = record.folder, folders[folder] == nil { record.folder = nil }
            return record
        })
    }

    public func moveToTrash(_ ids: Set<UUID>, now: Date = Date()) throws {
        try write(try existing(ids).map { var record = $0; record.trashedAt = record.trashedAt ?? now; return record })
    }

    public func restore(_ ids: Set<UUID>, now: Date = Date()) throws {
        try write(try existing(ids).map {
            var record = $0
            record.trashedAt = nil
            // Otherwise an old record would go straight back to the trash.
            record.date = now
            record.position = nil
            return record
        })
    }

    /// Undo: gives records their earlier details back. Records that are gone for good are left out.
    public func revert(to earlier: [Record]) throws {
        try write(earlier.filter { records[$0.id] != nil }.map { old in
            var record = old
            if let folder = record.folder, folders[folder] == nil { record.folder = nil }
            return record
        })
    }

    public func deleteForever(_ ids: Set<UUID>) throws {
        let ids = ids.filter { records[$0] != nil }
        try database.transaction { for id in ids { try database.rows("DELETE FROM record WHERE id = ?", [.blob(Self.bytes(id))]) } }
        for id in ids {
            let record = records.removeValue(forKey: id)
            if record?.pictureWidth != nil { try pictureFile(id).delete() }
        }
    }

    /// Moves records past their time to the trash and empties old trash. Returns how many were affected.
    @discardableResult
    public func clean(_ retentionDays: [ItemKind: Int], now: Date = Date()) throws -> Int {
        func isOlder(_ date: Date, _ days: Int) -> Bool { now.timeIntervalSince(date) > Double(days) * 86_400 }
        let gone = records.values.filter { $0.trashedAt.map { isOlder($0, Self.trashDays) } ?? false }.map(\.id)
        let expired = records.values.filter { record in
            guard record.trashedAt == nil, !record.isKept, let days = retentionDays[record.kind] else { return false }
            return isOlder(record.date, days)
        }.map(\.id)
        if !gone.isEmpty { try deleteForever(Set(gone)) }
        if !expired.isEmpty { try moveToTrash(Set(expired), now: now) }
        return gone.count + expired.count
    }

    // MARK: Folders

    public func save(_ folder: Folder) throws {
        var folder = folder
        folder.name = String(folder.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maximumNameLength))
        // A folder inside itself could never be reached again.
        var parent = folder.parent
        while let id = parent {
            guard id != folder.id, let next = folders[id] else { throw CodedError(.recordMissing) }
            parent = next.parent
        }
        try database.rows("INSERT INTO folder (id, details) VALUES (?, ?) ON CONFLICT (id) DO UPDATE SET details = excluded.details",
                          [.blob(Self.bytes(folder.id)), .blob(try sealedDetails(folder, folder.id))])
        folders[folder.id] = folder
    }

    /// What was inside moves one level up. No record is lost and none loses its protection from cleaning.
    public func deleteFolder(_ id: UUID) throws {
        guard let folder = folders[id] else { throw CodedError(.recordMissing) }
        var children = folders.values.filter { $0.parent == id }
        for index in children.indices { children[index].parent = folder.parent }
        let moved = records.values.filter { $0.folder == id }.map { old in
            var record = old
            record.folder = folder.parent
            if folder.parent == nil, !record.isKept { record.isPinned = true }
            return record
        }
        try database.transaction {
            for child in children {
                try database.rows("UPDATE folder SET details = ? WHERE id = ?",
                                  [.blob(try sealedDetails(child, child.id)), .blob(Self.bytes(child.id))])
            }
            for record in moved { try store(record) }
            try database.rows("DELETE FROM folder WHERE id = ?", [.blob(Self.bytes(id))])
        }
        for child in children { folders[child.id] = child }
        for record in moved { records[record.id] = record }
        folders[id] = nil
    }

    // MARK: Erasing

    /// Deletes the files of a closed archive. The key must be destroyed first: then a copy of them is worthless too.
    public static func erase(_ folder: URL) throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        do { try FileManager.default.removeItem(at: folder) } catch { throw CodedError(.fileWriteFailed) }
    }

    // MARK: Helpers

    private func existing(_ ids: Set<UUID>) throws -> [Record] {
        try ids.map { guard let record = records[$0] else { throw CodedError(.recordMissing) }; return record }
    }

    /// Memory changes only after the disk did.
    private func write(_ changed: [Record]) throws {
        try database.transaction { for record in changed { try store(record) } }
        for record in changed { records[record.id] = record }
    }

    private func store(_ record: Record) throws {
        try database.rows("UPDATE record SET details = ? WHERE id = ?",
                          [.blob(try sealedDetails(record, record.id)), .blob(Self.bytes(record.id))])
    }

    private func sealedDetails(_ value: some Encodable, _ id: UUID) throws -> Data {
        let data: Data
        do { data = try JSONEncoder().encode(value) } catch { throw CodedError(.internalError) }
        return try vault.seal(data, for: Self.context(.details, id))
    }

    private func pictureFile(_ id: UUID) -> SealedFile {
        SealedFile(url: pictures.appending(path: id.uuidString), context: Self.context(.content, id))
    }

    private static func context(_ purpose: SealContext.Purpose, _ id: UUID) -> SealContext { SealContext(purpose, record: id, schema: schema) }

    private static func bytes(_ id: UUID) -> Data {
        let u = id.uuid
        return Data([u.0, u.1, u.2, u.3, u.4, u.5, u.6, u.7, u.8, u.9, u.10, u.11, u.12, u.13, u.14, u.15])
    }

    private static func pair(_ row: [Database.Value]) -> (UUID, Data)? {
        guard row.count == 2, case .blob(let b) = row[0], b.count == 16, case .blob(let sealed) = row[1] else { return nil }
        return (UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15])), sealed)
    }
}
