import Foundation

/// Claude Code keeps a small file for each running copy of itself, which says whether it is busy. That covers the Claude app, terminals and Orca alike.
///
/// The file is gone when Claude quits, and an idle one can be older than its chat. So the time a chat finished comes from the chat itself, in ~/.claude/projects.
final class ClaudeReader {
    private let home: String
    private var transcripts: [String: String] = [:]
    private var newest: [(path: String, modified: Date)] = []
    private var scanned = Date.distantPast
    private var checked = Date.distantPast
    private var folders: [String: Date] = [:]
    private var endings: [String: (stamp: Stamp, ending: Ending?)] = [:]
    private var limits: (stamp: Stamp, limits: [Limit])?
    private let listing = Listing()
    private let isAlive: (Session) -> Bool

    init(home: String, isAlive: @escaping (Session) -> Bool = ClaudeReader.isAlive) {
        self.home = home
        self.isAlive = isAlive
    }

    struct Session: Decodable {
        var pid: Int32
        var sessionId: String
        var name: String?
        var status: String?
        var statusUpdatedAt: Double?
        var startedAt: Double?
        var cwd: String?
    }

    /// How a transcript ends at the moment.
    struct Ending {
        var at: Date
        var isOver: Bool
        var failed: Bool
        var stop: LimitStop?
        var title: String
    }

    func read(now: Date) -> [Chat] {
        if now.timeIntervalSince(checked) >= 10 || now < checked { check(now) }
        var chats: [String: Chat] = [:]
        var live: Set<String> = []
        for path in listing.files(in: home + "/.claude/sessions") where path.hasSuffix(".json") {
            guard let data = FileManager.default.contents(atPath: path),
                  let session = try? JSONDecoder().decode(Session.self, from: data), isAlive(session),
                  session.cwd?.hasSuffix("/" + Asker.folder) != true else { continue } // That is only a question from here.
            live.insert(session.sessionId)
            let since = Date(timeIntervalSince1970: (session.statusUpdatedAt ?? session.startedAt ?? 0) / 1000)
            let state: Chat.State
            switch session.status {
            case nil, "idle": continue
            case "waiting": state = .waiting(since: since)
            default: state = .working(since: since)
            }
            let title = session.name ?? transcripts[session.sessionId].flatMap(ending)?.title ?? ""
            chats[session.sessionId] = Chat(id: session.sessionId, title: title, state: state)
        }

        // A file is never older than what is in it. So once a file is older than the last three endings, the rest cannot matter.
        var ends: [Date] = []
        var files = newest
        for id in live where chats[id] == nil { // Idle ones can have finished since the last scan.
            guard let path = transcripts[id], let stamp = Stamp(path) else { continue }
            files.removeAll { $0.path == path }
            files.append((path, stamp.modified))
        }
        for file in files.sorted(by: { $0.modified > $1.modified }) {
            if ends.count >= 3, file.modified < ends.sorted(by: >)[2] { break }
            let id = URL(fileURLWithPath: file.path).deletingPathExtension().lastPathComponent
            guard chats[id] == nil, let ending = ending(of: file.path) else { continue }
            // Runs without a window of their own may not have a session file. They count as working while they keep writing.
            let isWriting = !live.contains(id) && !ending.isOver && now.timeIntervalSince(file.modified) < 120
            chats[id] = Chat(id: id, title: ending.title, state: isWriting ? .working(since: ending.at) : .ended(at: ending.at, failed: ending.failed), stop: isWriting ? nil : ending.stop)
            ends.append(ending.at)
        }
        return chats.values.sorted { $0.id < $1.id }
    }

    /// Looks at the latest chats again. All of them are only listed when a folder has a new one, and every few minutes, in case an old one goes on.
    private func check(_ now: Date) {
        checked = now
        let current = Dictionary(uniqueKeysWithValues: Files.realFolders(in: home + "/.claude/projects").map { ($0, Stamp($0)?.modified ?? .distantPast) })
        if current != folders || now.timeIntervalSince(scanned) >= 300 || now < scanned {
            folders = current
            scan(now)
        } else {
            newest = newest.compactMap { file in Stamp(file.path).map { (file.path, $0.modified) } }
        }
    }

    private func scan(_ now: Date) {
        scanned = now
        var found: [String: (path: String, modified: Date)] = [:]
        for folder in folders.keys {
            for path in Files.list(folder) where path.hasSuffix(".jsonl") {
                guard let stamp = Stamp(path) else { continue }
                let id = String(path.dropLast(6).split(separator: "/").last ?? "")
                // A chat that moved to another folder can leave its old file behind.
                if let other = found[id], other.modified >= stamp.modified { continue }
                found[id] = (path, stamp.modified)
            }
        }
        transcripts = found.mapValues(\.path)
        // Only the latest can matter, and a few more cost nothing.
        newest = Array(found.values.sorted { $0.modified > $1.modified }.prefix(40))
        let paths = Set(transcripts.values)
        endings = endings.filter { paths.contains($0.key) }
    }

    private func ending(of path: String) -> Ending? {
        guard let stamp = Stamp(path) else { return nil }
        if let known = endings[path], known.stamp == stamp { return known.ending }
        // Tool results can be huge. If nothing useful is near the end, look further back.
        let ending = Self.ending(Files.lastLines(of: path, bytes: 1 << 18)) ?? (stamp.size > 1 << 18 ? Self.ending(Files.lastLines(of: path, bytes: 1 << 22)) : nil)
        endings[path] = (stamp, ending)
        return ending
    }

    /// Finds the last real message. The file's own date is no help, because renaming or opening an old chat changes it too.
    static func ending(_ newestFirst: [Data]) -> Ending? {
        var title: String?
        var ending: Ending?
        for line in newestFirst {
            guard let entry = try? JSONSerialization.jsonObject(with: line) as? [String: Any], let type = entry["type"] as? String else { continue }
            if title == nil { title = (entry["customTitle"] ?? entry["aiTitle"]) as? String }
            if ending == nil, type == "user" || type == "assistant", entry["isSidechain"] as? Bool != true, entry["isMeta"] as? Bool != true,
               let at = (entry["timestamp"] as? String).flatMap(Timestamp.parse), let message = entry["message"] as? [String: Any] {
                let parts = message["content"] as? [[String: Any]]
                let text = message["content"] as? String ?? parts?.compactMap { $0["text"] as? String }.last ?? ""
                if type == "assistant" {
                    let failed = entry["isApiErrorMessage"] as? Bool == true
                    ending = Ending(at: at, isOver: failed || !["tool_use", nil].contains(message["stop_reason"] as? String), failed: failed,
                                    stop: failed && entry["error"] as? String == "rate_limit" ? LimitStop(message: text, at: at) : nil, title: "")
                } else if !text.hasPrefix("<local-command"), !text.hasPrefix("<command-") {
                    ending = Ending(at: at, isOver: text.hasPrefix("[Request interrupted"), failed: false, title: "")
                }
            }
            if ending != nil, title != nil { break }
        }
        ending?.title = title ?? ""
        return ending
    }

    /// A crash leaves the session file behind, and its number can later belong to another process. That one would have started much later.
    static func isAlive(_ session: Session) -> Bool {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(session.pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return false }
        guard let started = session.startedAt else { return true }
        return Double(info.pbi_start_tvsec) <= started / 1000 + 5
    }

    /// Claude Code notes the limits it last saw in its settings file. Only that part is used.
    func readLimits() -> [Limit] {
        guard let stamp = Stamp(home + "/.claude.json") else { return [] }
        if limits?.stamp != stamp { limits = (stamp, Self.limits(home: home)?.limits ?? []) }
        return limits?.limits ?? []
    }

    static func limits(home: String) -> (seen: Date, limits: [Limit])? {
        struct Settings: Decodable {
            struct Cache: Decodable {
                struct Window: Decodable {
                    var utilization: Double?
                    var resets_at: String?
                }
                struct Windows: Decodable {
                    var five_hour: Window?
                    var seven_day: Window?
                }
                var utilization: Windows?
                var fetchedAtMs: Double?
            }
            var cachedUsageUtilization: Cache?
        }
        guard let data = FileManager.default.contents(atPath: home + "/.claude.json"), let cache = (try? JSONDecoder().decode(Settings.self, from: data))?.cachedUsageUtilization else { return nil }
        let seen = Date(timeIntervalSince1970: (cache.fetchedAtMs ?? 0) / 1000)
        func limit(_ name: String, _ window: Settings.Cache.Window?) -> Limit? {
            guard let used = window?.utilization else { return nil }
            let resets = window?.resets_at.flatMap(Timestamp.parse)
            // Only an untouched limit has no time.
            return used > 0 && resets == nil ? nil : Limit(name: name, left: 1 - used / 100, resets: resets, seen: seen)
        }
        return (seen, [limit("5h", cache.utilization?.five_hour), limit("week", cache.utilization?.seven_day)].compactMap { $0 })
    }
}
