import Core
import Foundation
import SQLite3

/// Thin layer over the SQLite of macOS. Only sealed data and random IDs go in here.
/// Not thread-safe: the archive actor owns the only instance.
final class Database {
    enum Value { case blob(Data), integer(Int64) }

    private var handle: OpaquePointer?

    init(_ url: URL) throws {
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOFOLLOW | SQLITE_OPEN_FULLMUTEX
        // The folder's real path. After that a link in place of the file is refused.
        let folder: String?
        do {
            folder = try url.deletingLastPathComponent().resourceValues(forKeys: [.canonicalPathKey]).canonicalPath
        } catch { throw CodedError(.fileReadFailed) }
        // `deinit` closes the handle, also when this fails.
        guard let folder, sqlite3_open_v2("\(folder)/\(url.lastPathComponent)", &handle, flags, nil) == SQLITE_OK else {
            throw CodedError(.archiveDamaged)
        }
        sqlite3_busy_timeout(handle, 2_000)
        // Deleted data is overwritten, and a hostile schema cannot run anything.
        for setting in ["secure_delete = ON", "trusted_schema = OFF", "journal_mode = TRUNCATE", "synchronous = FULL"] {
            _ = try rows("PRAGMA \(setting)")
        }
    }

    deinit { sqlite3_close_v2(handle) }

    @discardableResult
    func rows(_ sql: String, _ values: [Value] = []) throws -> [[Value]] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
        defer { sqlite3_finalize(statement) }
        for (index, value) in values.enumerated() {
            let position = Int32(index + 1)
            let result = switch value {
            case .integer(let number): sqlite3_bind_int64(statement, position, number)
            case .blob(let data): data.withUnsafeBytes { bytes in
                // The last argument makes SQLite take a copy.
                sqlite3_bind_blob64(statement, position, bytes.baseAddress, UInt64(bytes.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }
            }
            guard result == SQLITE_OK else { throw failure() }
        }
        var rows: [[Value]] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_DONE: return rows
            case SQLITE_ROW:
                rows.append((0..<sqlite3_column_count(statement)).map { column in
                    guard sqlite3_column_type(statement, column) == SQLITE_BLOB else {
                        return .integer(sqlite3_column_int64(statement, column))
                    }
                    let count = Int(sqlite3_column_bytes(statement, column))
                    return .blob(sqlite3_column_blob(statement, column).map { Data(bytes: $0, count: count) } ?? Data())
                })
            default: throw failure()
            }
        }
    }

    /// All or nothing.
    func transaction<Result>(_ body: () throws -> Result) throws -> Result {
        try rows("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try rows("COMMIT")
            return result
        } catch {
            // SQLite has already rolled back after some errors.
            if sqlite3_get_autocommit(handle) == 0 { try rows("ROLLBACK") }
            throw error
        }
    }

    private func failure() -> CodedError {
        switch sqlite3_errcode(handle) & 0xFF {
        case SQLITE_FULL, SQLITE_IOERR, SQLITE_READONLY, SQLITE_BUSY: CodedError(.fileWriteFailed)
        default: CodedError(.archiveDamaged)
        }
    }
}
