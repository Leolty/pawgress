import Foundation

/// Antigravity keeps one database for each chat, with a row for each step. Its app and its command line have a folder each, and Orca gives every chat its own.
///
/// There is also a list of all chats with a status, but that says "idle" even while one is working.
final class AntigravityReader {
    private let home: String
    private var known: [String: (stamp: [Stamp?], steps: Snapshot?)] = [:]
    private var titles: [String: (stamp: [Stamp?], title: String)] = [:]
    private let listing = Listing()

    init(home: String) { self.home = home }

    private struct Snapshot {
        var kind: Int
        var status: Int
        var at: Date
        var started: Date
    }

    private enum Kind {
        static let prompt = 14
        static let answer = 15
    }

    private enum Status {
        static let active: Set = [1, 2, 8, 12] // Pending, running, generating, queued
        static let waiting = 9
        static let error = 7
    }

    private var roots: [String] {
        [home + "/.gemini/antigravity", home + "/.gemini/antigravity-cli"] + listing.realFolders(in: home + "/Library/Application Support/orca/agy-sessions")
    }

    func read(now: Date) -> [Chat] {
        var files: [String: (path: String, root: String, modified: Date)] = [:]
        for root in roots {
            for path in listing.files(in: root + "/conversations") where path.hasSuffix(".db") {
                let id = String(path.dropLast(3).split(separator: "/").last ?? "")
                let modified = Database.modified(path)
                if let other = files[id], other.modified >= modified { continue }
                files[id] = (path, root, modified)
            }
        }
        known = known.filter { entry in files.values.contains { $0.path == entry.key } }

        var chats: [Chat] = []
        var ends: [Date] = []
        for (id, file) in files.sorted(by: { $0.value.modified > $1.value.modified }) {
            if ends.count >= 3, file.modified < ends.sorted(by: >)[2] { break }
            guard let last = snapshot(file.path) else { continue }
            let state = Self.state(kind: last.kind, status: last.status, at: last.at, started: last.started, quiet: now.timeIntervalSince(file.modified), now: now)
            if case .ended(let at, _) = state { ends.append(at) }
            chats.append(Chat(id: id, title: title(id, root: file.root), state: state))
        }
        return chats.sorted { $0.id < $1.id }
    }

    /// `quiet` is the time since anything was written.
    static func state(kind: Int, status: Int, at: Date, started: Date, quiet: TimeInterval, now: Date) -> Chat.State {
        if status == Status.waiting { return .waiting(since: at) }
        // A long command writes nothing while it runs. An hour of silence means that Antigravity was closed in the middle.
        if Status.active.contains(status), quiet < 3600 { return .working(since: started) }
        // Between two steps, the last one is done and the next one is not there yet.
        let pause: TimeInterval = kind == Kind.answer ? 4 : 60
        if status == 3, now.timeIntervalSince(at) < pause { return .working(since: started) }
        return .ended(at: at, failed: status == Status.error)
    }

    private func snapshot(_ path: String) -> Snapshot? {
        let stamp = Database.stamp(path)
        if let entry = known[path], entry.stamp == stamp { return entry.steps }
        guard let database = Database(path),
              let last = database.rows("SELECT step_type, status, metadata FROM steps ORDER BY idx DESC LIMIT 1", { ($0.int(0), $0.int(1), StepTimes($0.data(2))) }),
              let prompt = database.rows("SELECT metadata FROM steps WHERE step_type = \(Kind.prompt) ORDER BY idx DESC LIMIT 1", { StepTimes($0.data(0)) })
        else { return known[path]?.steps }
        let steps = last.first.flatMap { kind, status, times in
            (times.finished ?? times.created).map { Snapshot(kind: kind, status: status, at: $0, started: prompt.first?.created ?? times.created ?? $0) }
        }
        known[path] = (stamp, steps)
        return steps
    }

    private func title(_ id: String, root: String) -> String {
        // A name comes a little later than the chat, and can change.
        let summaries = root + "/conversation_summaries.db", stamp = Database.stamp(summaries)
        if let known = titles[id], known.stamp == stamp { return known.title }
        guard id.allSatisfy({ $0.isHexDigit || $0 == "-" }),
              let rows = Database(summaries)?.rows("SELECT title, preview FROM conversation_summaries WHERE conversation_id = '\(id)'", { ($0.text(0), $0.text(1)) })
        else { return titles[id]?.title ?? "" }
        let title = rows.first.map { headline($0.0.isEmpty ? $0.1 : $0.0) } ?? ""
        titles[id] = (stamp, title)
        return title
    }
}

/// The times in a step's metadata, a protocol buffer: field 1 is when it was created, field 8 is when it finished.
struct StepTimes {
    var created: Date?
    var finished: Date?

    init(_ data: Data) {
        for (field, value) in Self.fields(data) where field == 1 || field == 8 {
            let parts = Dictionary(Self.numbers(value), uniquingKeysWith: { $1 })
            guard let seconds = parts[1], seconds > 1_000_000_000, seconds < 100_000_000_000 else { continue }
            let date = Date(timeIntervalSince1970: Double(seconds) + Double(parts[2] ?? 0) / 1e9)
            if field == 1 { created = date } else { finished = date }
        }
    }

    private static func varint(_ bytes: [UInt8], _ i: inout Int) -> UInt64? {
        var result: UInt64 = 0
        for shift in stride(from: UInt64(0), to: 64, by: 7) {
            guard i < bytes.count else { return nil }
            defer { i += 1 }
            result |= UInt64(bytes[i] & 0x7F) << shift
            if bytes[i] < 0x80 { return result }
        }
        return nil
    }

    private static func walk(_ data: Data, bytes onBytes: (UInt64, Data) -> Void = { _, _ in }, number onNumber: (UInt64, UInt64) -> Void = { _, _ in }) {
        let bytes = [UInt8](data)
        var i = 0
        while i < bytes.count, let key = varint(bytes, &i) {
            switch key & 7 {
            case 0:
                guard let value = varint(bytes, &i) else { return }
                onNumber(key >> 3, value)
            case 1: i += 8
            case 5: i += 4
            case 2:
                guard let length = varint(bytes, &i), length <= UInt64(bytes.count - i) else { return }
                onBytes(key >> 3, Data(bytes[i..<(i + Int(length))]))
                i += Int(length)
            default: return
            }
        }
    }

    private static func fields(_ data: Data) -> [(UInt64, Data)] {
        var result: [(UInt64, Data)] = []
        walk(data, bytes: { result.append(($0, $1)) })
        return result
    }

    private static func numbers(_ data: Data) -> [(UInt64, UInt64)] {
        var result: [(UInt64, UInt64)] = []
        walk(data, number: { result.append(($0, $1)) })
        return result
    }
}
