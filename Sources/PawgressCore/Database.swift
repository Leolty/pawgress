import Foundation
import SQLite3

/// Reads an SQLite file that belongs to another app, without leaving a trace.
///
/// Even a read-only connection creates "-wal" and "-shm" files next to a database that has none. So a database that nobody is writing to is opened as immutable, which touches nothing.
final class Database {
    private var handle: OpaquePointer?

    init?(_ path: String) {
        let isInUse = (Stamp(path + "-wal")?.size ?? 0) > 0
        let escaped = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
        let uri = "file:\(escaped)?" + (isInUse ? "mode=ro" : "immutable=1")
        guard FileManager.default.fileExists(atPath: path),
              sqlite3_open_v2(uri, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK
        else {
            sqlite3_close(handle)
            return nil
        }
        sqlite3_busy_timeout(handle, 100)
    }

    deinit { sqlite3_close(handle) }

    struct Row {
        fileprivate let statement: OpaquePointer
        func text(_ column: Int32) -> String { sqlite3_column_text(statement, column).map { String(cString: $0) } ?? "" }
        func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
        func isNull(_ column: Int32) -> Bool { sqlite3_column_type(statement, column) == SQLITE_NULL }
        func data(_ column: Int32) -> Data {
            guard let bytes = sqlite3_column_blob(statement, column) else { return Data() }
            return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
        }
    }

    /// Nil if the database could not answer, which is different from an empty answer.
    func rows<T>(_ sql: String, _ read: (Row) -> T) -> [T]? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else { return nil }
        defer { sqlite3_finalize(statement) }
        var result: [T] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: result.append(read(Row(statement: statement)))
            case SQLITE_DONE: return result
            default: return nil
            }
        }
    }

    /// Changes whenever the database does, including changes that are still in its "-wal" file.
    static func stamp(_ path: String) -> [Stamp?] { [Stamp(path), Stamp(path + "-wal")] }

    /// An empty "-wal" file does not count, because looking at a database is enough to touch it.
    static func modified(_ path: String) -> Date { stamp(path).compactMap { $0.flatMap { $0.size > 0 ? $0.modified : nil } }.max() ?? .distantPast }
}
