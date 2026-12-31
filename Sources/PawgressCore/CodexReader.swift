import Foundation

/// Codex keeps every turn, with its start and its end, in a small database that its app and its command line share.
final class CodexReader {
    private let home: String
    private let listing = Listing()
    private var stamp: [Stamp?] = []
    private var turns: [Turn] = []
    private var rollouts: [String] = []
    private var tails: [String: (stamp: Stamp, limits: Limits?)] = [:]

    init(home: String) { self.home = home + "/.codex" }

    private struct Turn {
        var thread: String
        var title: String
        var rollout: String
        var status: String
        var started: Date
        var completed: Date?
        var stop: LimitStop?
    }

    private struct Thread {
        var id: String
        var rollout: String
        var title: String
        var isHelper: Bool
    }

    private struct Limits {
        var at: Date
        var limits: [Limit]
    }

    /// Codex numbers its databases, and starts a new number when it changes how they work.
    private func database(_ name: String) -> String? {
        listing.files(in: home).compactMap { path -> (Int, String)? in
            guard let file = path.split(separator: "/").last, file.hasPrefix(name + "_"), file.hasSuffix(".sqlite") else { return nil }
            return Int(file.dropFirst(name.count + 1).dropLast(7)).map { ($0, path) }
        }.max { $0.0 < $1.0 }?.1
    }

    func read(now: Date) -> [Chat] {
        refresh()
        var chats: [String: Chat] = [:]
        for turn in turns where chats[turn.thread] == nil { // Newest first
            let state: Chat.State
            if turn.status == "inProgress", turn.completed == nil {
                if isAlive(turn, now) {
                    state = .working(since: turn.started)
                } else {
                    state = .ended(at: max(turn.started, Stamp(turn.rollout)?.modified ?? turn.started), failed: true)
                }
            } else {
                state = .ended(at: turn.completed ?? turn.started, failed: turn.status == "failed")
            }
            chats[turn.thread] = Chat(id: turn.thread, title: turn.title, state: state, stop: turn.stop)
        }
        return chats.values.sorted { $0.id < $1.id }
    }

    /// A turn that was cut off by a crash stays "in progress" forever. A real one has a lock on its chat, or at least wrote something lately.
    private func isAlive(_ turn: Turn, _ now: Date) -> Bool {
        Files.isLocked(home + "/thread-writer-locks/\(turn.thread).lock")
            || now.timeIntervalSince(Stamp(turn.rollout)?.modified ?? turn.started) < 600
    }

    private func refresh() {
        guard let history = database("thread_history"), let state = database("state") else { return }
        let current = Database.stamp(history) + Database.stamp(state)
        guard current != stamp else { return }
        // Without an answer, keep what is known and ask again next time.
        guard let threads = Database(state)?.rows("SELECT id, rollout_path, coalesce(nullif(name, ''), title), source, thread_source FROM threads ORDER BY updated_at DESC LIMIT 400", {
            Thread(id: $0.text(0), rollout: $0.text(1), title: headline($0.text(2)), isHelper: $0.text(3).contains("subagent") || ["subagent", "guardian_review"].contains($0.text(4)))
        }), let recent = Database(history)?.rows("SELECT thread_id, status, started_at, completed_at FROM thread_turns WHERE started_at IS NOT NULL ORDER BY started_at DESC LIMIT 200", {
            ($0.text(0), $0.text(1), $0.int(2), $0.isNull(3) ? nil : $0.int(3))
        }) else { return }
        // Asked on its own, because nothing else should depend on it.
        struct Failure: Decodable {
            var message: String?
            var codexErrorInfo: String?
        }
        let failures = Database(history)?.rows("SELECT thread_id, started_at, error_json, completed_at FROM thread_turns WHERE status = 'failed' AND error_json IS NOT NULL ORDER BY started_at DESC LIMIT 50", { row in
            (row.text(0), row.int(1), try? JSONDecoder().decode(Failure.self, from: row.data(2)), row.isNull(3) ? row.int(1) : row.int(3))
        }) ?? []
        stamp = current
        turns = recent.compactMap { id, status, started, completed in
            // After a long chat was compacted, its turns carry a new number, which is only part of the file's name.
            let thread = threads.first { $0.id == id } ?? threads.first { $0.rollout.hasSuffix("_\(id).jsonl") }
            if thread?.isHelper == true { return nil }
            return Turn(thread: thread?.id ?? id, title: thread?.title ?? "", rollout: thread?.rollout ?? "", status: status,
                        started: Date(timeIntervalSince1970: Double(started)), completed: completed.map { Date(timeIntervalSince1970: Double($0)) },
                        stop: failures.first { $0.0 == id && $0.1 == started && $0.2?.codexErrorInfo == "usageLimitExceeded" }.map { LimitStop(message: $0.2?.message ?? "", at: Date(timeIntervalSince1970: Double($0.3))) })
        }
        rollouts = threads.filter { !$0.isHelper }.prefix(4).map(\.rollout)
    }

    /// The limits that came with the most recent answer.
    func readLimits() -> [Limit] {
        for path in rollouts {
            guard let stamp = Stamp(path), tails[path]?.stamp != stamp else { continue }
            tails[path] = (stamp, Self.limits(Files.lastLines(of: path, bytes: 1 << 18)))
        }
        tails = tails.filter { rollouts.contains($0.key) }
        return tails.values.compactMap(\.limits).max { $0.at < $1.at }?.limits ?? []
    }

    private static func limits(_ newestFirst: [Data]) -> Limits? {
        struct Line: Decodable {
            struct Payload: Decodable {
                struct Limits: Decodable {
                    struct Window: Decodable {
                        var used_percent: Double
                        var window_minutes: Int
                        var resets_at: Double
                    }
                    var primary: Window?
                    var secondary: Window?
                }
                var rate_limits: Limits?
            }
            var timestamp: String
            var payload: Payload
        }
        let mark = Data(#""rate_limits":{"#.utf8)
        for line in newestFirst where line.range(of: mark) != nil {
            guard let entry = try? JSONDecoder().decode(Line.self, from: line), let limits = entry.payload.rate_limits, let at = Timestamp.parse(entry.timestamp) else { continue }
            let windows = [limits.primary, limits.secondary].compactMap { $0 }.map {
                Limit(name: Limit.name(minutes: $0.window_minutes), left: 1 - $0.used_percent / 100, resets: Date(timeIntervalSince1970: $0.resets_at), seen: at)
            }
            if !windows.isEmpty { return Limits(at: at, limits: windows) }
        }
        return nil
    }
}
