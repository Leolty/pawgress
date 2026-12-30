import Foundation

/// The size and age of a file. When both are unchanged, there is no need to read it again.
struct Stamp: Equatable {
    var modified: Date
    var size: Int

    init?(_ path: String) {
        var info = stat()
        guard stat(path, &info) == 0 else { return nil }
        modified = Date(timeIntervalSince1970: Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9)
        size = Int(info.st_size)
    }
}

enum Files {
    static func list(_ folder: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).map { folder + "/" + $0 }
    }

    /// The subfolders. Links are left out, because what they point to is listed under its own name.
    static func realFolders(in folder: String) -> [String] {
        list(folder).filter {
            var info = stat()
            return lstat($0, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
        }
    }

    /// The complete lines at the end of a file, newest first.
    static func lastLines(of path: String, bytes: Int) -> [Data] {
        guard let file = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? file.close() }
        guard let end = try? file.seekToEnd() else { return [] }
        let start = end > UInt64(bytes) ? end - UInt64(bytes) : 0
        guard (try? file.seek(toOffset: start)) != nil, let data = try? file.readToEnd() else { return [] }
        var lines = data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        if start > 0 { lines.removeFirst() }
        return lines.reversed().filter { !$0.isEmpty }.map { Data($0) }
    }

    /// Whether another process holds a lock on the file. It only asks, and never takes the lock itself.
    static func isLocked(_ path: String) -> Bool {
        let fd = open(path, O_RDONLY)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var query = flock(l_start: 0, l_len: 0, l_pid: 0, l_type: Int16(F_WRLCK), l_whence: Int16(SEEK_SET))
        return fcntl(fd, F_GETLK, &query) == 0 && query.l_type != Int16(F_UNLCK)
    }
}

/// Remembers what is in a folder. The folder itself changes whenever a file comes or goes, and until then there is no need to list it again.
final class Listing {
    private var known: [String: (stamp: Stamp, paths: [String])] = [:]

    func files(in folder: String) -> [String] { look(folder, folder, Files.list) }
    func realFolders(in folder: String) -> [String] { look(folder, folder + "/", Files.realFolders) }

    private func look(_ folder: String, _ key: String, _ list: (String) -> [String]) -> [String] {
        guard let stamp = Stamp(folder) else {
            known[key] = nil
            return []
        }
        if let entry = known[key], entry.stamp == stamp { return entry.paths }
        let paths = list(folder)
        known[key] = (stamp, paths)
        return paths
    }
}

enum Timestamp {
    /// Reads "2026-12-30T01:33:07.890Z" and "2026-12-29T12:10:00+00:00".
    static func parse(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: .iso8601))
    }
}

/// The first line of a text, short enough to be a title.
func headline(_ text: String) -> String {
    let line = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.first { $0.contains(where: \.isLetter) }
    return String((line ?? "").drop { $0 == "#" || $0 == " " }.prefix(120))
}
