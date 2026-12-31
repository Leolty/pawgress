import Foundation
import SQLite3
import Testing
@testable import PawgressCore

/// A home folder with nothing in it but what a test puts there.
final class Home {
    let path = NSTemporaryDirectory() + "pawgress-" + UUID().uuidString
    init() { try! FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(atPath: path) }

    func write(_ name: String, _ text: String, modified: Date? = nil) {
        let file = path + "/" + name
        try! FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try! text.write(toFile: file, atomically: true, encoding: .utf8)
        if let modified { touch(name, modified) }
    }

    func touch(_ name: String, _ date: Date) { try! FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: path + "/" + name) }

    func database(_ name: String, _ sql: String) {
        let file = path + "/" + name
        try! FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        var handle: OpaquePointer?
        #expect(sqlite3_open(file, &handle) == SQLITE_OK)
        #expect(sqlite3_exec(handle, "PRAGMA journal_mode = WAL;" + sql, nil, nil, nil) == SQLITE_OK)
        #expect(sqlite3_exec(handle, "PRAGMA wal_checkpoint(TRUNCATE)", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(handle)
        // The Mac's own SQLite leaves these behind, but the one in Antigravity does not.
        for end in ["-wal", "-shm"] { try? FileManager.default.removeItem(atPath: file + end) }
    }
}

let now = Date(timeIntervalSince1970: 1_798_594_400)
func ago(_ seconds: Double) -> Date { now - seconds }
private func stamp(_ date: Date) -> String { date.formatted(.iso8601) }

@Suite struct ClaudeTests {
    let home = Home()

    private func assistant(_ date: Date, _ reason: String = "end_turn", _ more: String = "") -> String {
        #"{"type":"assistant","isSidechain":false,"timestamp":"\#(stamp(date))"\#(more),"message":{"stop_reason":"\#(reason)","content":[{"type":"text","text":"hi"}]}}"# + "\n"
    }
    private func user(_ date: Date, _ text: String) -> String {
        #"{"type":"user","isSidechain":false,"timestamp":"\#(stamp(date))","message":{"content":"\#(text)"}}"# + "\n"
    }
    private func session(_ id: String, _ status: String, _ since: Date, pid: Int = 1) {
        home.write(".claude/sessions/\(pid).json", #"{"pid":\#(pid),"sessionId":"\#(id)","name":"Name","status":"\#(status)","statusUpdatedAt":\#(Int(since.timeIntervalSince1970) * 1000)}"#)
    }
    private func read(alive: Bool = true) -> [Chat] { ClaudeReader(home: home.path, isAlive: { _ in alive }).read(now: now).sorted { $0.id < $1.id } }

    @Test func aBusySessionIsWorking() {
        session("a", "busy", ago(60))
        home.write(".claude/projects/p/a.jsonl", assistant(ago(500)), modified: ago(500))
        #expect(read() == [Chat(id: "a", title: "Name", state: .working(since: ago(60)))])
    }

    @Test func aQuestionFromPawgressIsNoChat() {
        home.write(".claude/sessions/1.json", #"{"pid":1,"sessionId":"a","status":"busy","startedAt":1,"cwd":"/private/tmp/pawgress-asks"}"#)
        #expect(read() == [])
    }

    @Test func aLimitThatStoppedAChatIsNoOrdinaryError() {
        func failure(_ kind: String) -> String {
            #"{"type":"assistant","isSidechain":false,"timestamp":"\#(stamp(ago(60)))","isApiErrorMessage":true,"error":"\#(kind)","message":{"stop_reason":"stop_sequence","content":[{"type":"text","text":"You've hit your 5-hour limit · resets 3am (UTC)"}]}}"# + "\n"
        }
        home.write(".claude/projects/p/a.jsonl", failure("rate_limit"), modified: ago(60))
        home.write(".claude/projects/p/b.jsonl", failure("server_error"), modified: ago(60))
        #expect(read().map(\.stop) == [LimitStop(until: Timestamp.parse("2026-12-30T03:00:00Z")), nil])
    }

    @Test func aSessionThatCrashedIsNotWorking() {
        session("a", "busy", ago(5000))
        home.write(".claude/projects/p/a.jsonl", assistant(ago(4000), "tool_use"), modified: ago(4000))
        #expect(read(alive: false).map(\.state) == [.ended(at: ago(4000), failed: false)])
    }

    @Test func openingOrRenamingAnOldChatDoesNotFinishItAgain() {
        session("a", "idle", ago(5))
        home.write(".claude/projects/p/a.jsonl", assistant(ago(9000)) + #"{"type":"custom-title","customTitle":"New","timestamp":"\#(stamp(ago(5)))"}"# + "\n", modified: ago(5))
        #expect(read() == [Chat(id: "a", title: "New", state: .ended(at: ago(9000), failed: false))])
    }

    @Test func commandsAreNotTasks() {
        home.write(".claude/projects/p/a.jsonl", assistant(ago(9000)) + user(ago(5), "<command-name>/model</command-name>") + user(ago(5), "<local-command-stdout>ok"), modified: ago(5))
        #expect(read().map(\.state) == [.ended(at: ago(9000), failed: false)])
    }

    @Test func anInterruptedChatIsOver() {
        home.write(".claude/projects/p/a.jsonl", assistant(ago(50), "tool_use") + user(ago(20), "[Request interrupted by user]"), modified: ago(20))
        #expect(read().map(\.state) == [.ended(at: ago(20), failed: false)])
    }

    @Test func aRunWithoutASessionFileIsWorkingWhileItWrites() {
        home.write(".claude/projects/p/a.jsonl", assistant(ago(30), "tool_use"), modified: ago(30))
        #expect(read().map(\.state) == [.working(since: ago(30))])
        home.touch(".claude/projects/p/a.jsonl", ago(600))
        #expect(read().map(\.state) == [.ended(at: ago(30), failed: false)])
    }

    @Test func aLinkedFolderIsNotASecondChat() throws {
        home.write(".claude/projects/real/a.jsonl", assistant(ago(100)), modified: ago(100))
        try FileManager.default.createSymbolicLink(atPath: home.path + "/.claude/projects/link", withDestinationPath: "./real")
        #expect(read().count == 1)
    }

    @Test func aNewFinishIsSeenBetweenScans() {
        let reader = ClaudeReader(home: home.path, isAlive: { _ in true })
        let file = ".claude/projects/p/a.jsonl"
        home.write(file, assistant(ago(900)), modified: ago(900))
        session("a", "busy", ago(10))
        #expect(reader.read(now: now).map(\.state) == [.working(since: ago(10))])
        home.write(file, assistant(ago(900)) + assistant(now + 1), modified: now + 1)
        session("a", "idle", now + 1)
        #expect(reader.read(now: now + 2).map(\.state) == [.ended(at: now + 1, failed: false)])
    }

    @Test func aNewChatIsFoundSoon() {
        let reader = ClaudeReader(home: home.path)
        home.write(".claude/projects/p/a.jsonl", assistant(ago(900)), modified: ago(900))
        #expect(reader.read(now: now).count == 1)
        home.write(".claude/projects/p/b.jsonl", assistant(now), modified: now)
        #expect(reader.read(now: now + 11).count == 2)
        // And so is an old one that goes on.
        home.write(".claude/projects/p/a.jsonl", assistant(now + 15), modified: now + 15)
        #expect(reader.read(now: now + 22).contains { $0.state == .ended(at: now + 15, failed: false) })
    }

    @Test func limitsComeWithTheTimeTheyWereSeen() {
        home.write(".claude.json", #"{"cachedUsageUtilization":{"fetchedAtMs":\#(ago(50).timeIntervalSince1970 * 1000),"utilization":{"seven_day":{"utilization":11,"resets_at":"\#(stamp(now + 1000))"}}}}"#)
        #expect(ClaudeReader(home: home.path).readLimits() == [Limit(name: "week", left: 0.89, resets: now + 1000, seen: ago(50))])
    }
}

@Suite struct CodexTests {
    let home = Home()

    private func fill(threads: String, turns: String) {
        home.database(".codex/state_5.sqlite", "CREATE TABLE threads (id, rollout_path, name, title, source, thread_source, updated_at); INSERT INTO threads VALUES \(threads);")
        home.database(".codex/thread_history_1.sqlite", "CREATE TABLE thread_turns (thread_id, status, started_at, completed_at); INSERT INTO thread_turns VALUES \(turns);")
    }
    private func at(_ seconds: Double) -> Int { Int(ago(seconds).timeIntervalSince1970) }
    private var rollout: String { home.path + "/r.jsonl" }
    private func read() -> [Chat] { CodexReader(home: home.path).read(now: now).sorted { $0.id < $1.id } }

    @Test func turnsBecomeChats() {
        home.write("r.jsonl", "", modified: ago(5))
        fill(threads: "('a', '\(rollout)', 'Name', 'x', 'vscode', 'user', 1), ('b', '/none', '', 'Title\nmore', 'cli', 'user', 1)",
             turns: "('a', 'completed', \(at(900)), \(at(800))), ('a', 'inProgress', \(at(100)), NULL), ('b', 'failed', \(at(50)), \(at(40)))")
        #expect(read() == [Chat(id: "a", title: "Name", state: .working(since: ago(100))), Chat(id: "b", title: "Title", state: .ended(at: ago(40), failed: true))])
    }

    @Test func aTurnCanBeStoppedByALimit() {
        home.database(".codex/state_5.sqlite", "CREATE TABLE threads (id, rollout_path, name, title, source, thread_source, updated_at);")
        home.database(".codex/thread_history_1.sqlite", """
        CREATE TABLE thread_turns (thread_id, status, started_at, completed_at, error_json);
        INSERT INTO thread_turns VALUES ('a', 'failed', \(at(90)), \(at(80)), '{"message":"Try again at Jan 2nd, 2027 5:54 PM.","codexErrorInfo":"usageLimitExceeded"}'), ('b', 'failed', \(at(90)), \(at(80)), '{"message":"Oh","codexErrorInfo":{"other":1}}');
        """)
        #expect(read().map { $0.stop != nil } == [true, false])
        #expect(read().first?.stop?.until != nil)
    }

    @Test func aTurnThatCrashedIsNotWorkingForever() {
        home.write("r.jsonl", "", modified: ago(4000))
        fill(threads: "('a', '\(rollout)', 'Name', 'x', 'vscode', 'user', 1)", turns: "('a', 'inProgress', \(at(5000)), NULL)")
        #expect(read().map(\.state) == [.ended(at: ago(4000), failed: true)])
        // A quiet turn whose chat is still locked by Codex is a long command.
        home.write(".codex/thread-writer-locks/a.lock", "")
        let fd = open(home.path + "/.codex/thread-writer-locks/a.lock", O_RDWR)
        flock(fd, LOCK_EX)
        defer { close(fd) }
        #expect(read().map(\.state) == [.working(since: ago(5000))])
    }

    @Test func helpersAreNotChatsAndCompactedChatsKeepTheirName() {
        fill(threads: "('a', '/x/rollout-1-a_new.jsonl', 'Name', '', 'vscode', 'user', 1), ('g', '/g', '', '', '{\"subagent\":1}', 'guardian_review', 1)",
             turns: "('new', 'completed', \(at(90)), \(at(80))), ('a', 'completed', \(at(900)), \(at(800))), ('g', 'inProgress', \(at(5)), NULL)")
        #expect(read() == [Chat(id: "a", title: "Name", state: .ended(at: ago(80), failed: false))])
    }

    @Test func limitsComeFromTheLastAnswer() {
        func line(_ date: Date, _ used: Int) -> String {
            #"{"timestamp":"\#(stamp(date))","payload":{"rate_limits":{"primary":{"used_percent":\#(used),"window_minutes":300,"resets_at":\#(Int(now.timeIntervalSince1970) + 60)},"secondary":null}}}"# + "\n"
        }
        home.write("r.jsonl", line(ago(20), 10) + line(ago(10), 80) + #"{"timestamp":"x","payload":{"rate_limits":null}}"#)
        fill(threads: "('a', '\(rollout)', 'Name', 'x', 'vscode', 'user', 1)", turns: "('a', 'completed', \(at(900)), \(at(800)))")
        let reader = CodexReader(home: home.path)
        _ = reader.read(now: now)
        let limits = reader.readLimits()
        #expect(limits.map(\.name) == ["5h"])
        #expect(abs((limits.first?.left ?? 0) - 0.2) < 0.001)
    }
}

@Suite struct AntigravityTests {
    let home = Home()

    private func hex(_ created: Date, _ finished: Date?) -> String {
        func varint(_ value: Int) -> [UInt8] { value < 128 ? [UInt8(value)] : [UInt8(value & 127 | 128)] + varint(value >> 7) }
        func time(_ field: Int, _ date: Date) -> [UInt8] {
            let body = [8] + varint(Int(date.timeIntervalSince1970))
            return [UInt8(field << 3 | 2), UInt8(body.count)] + body
        }
        return (time(1, created) + [0x18, 2] + (finished.map { time(8, $0) } ?? [])).map { String(format: "%02X", $0) }.joined()
    }
    private func chat(_ root: String, _ id: String, _ steps: [(kind: Int, status: Int, created: Date, finished: Date?)], modified: Date) {
        let rows = steps.enumerated().map { "(\($0), \($1.kind), \($1.status), x'\(hex($1.created, $1.finished))')" }.joined(separator: ",")
        home.database("\(root)/conversations/\(id).db", "CREATE TABLE steps (idx, step_type, status, metadata); INSERT INTO steps VALUES \(rows);")
        home.touch("\(root)/conversations/\(id).db", modified)
    }
    private func read() -> [Chat] { AntigravityReader(home: home.path).read(now: now).sorted { $0.id < $1.id } }

    @Test func chatsInsideAndOutsideOrcaAreFoundOnce() {
        let orca = "Library/Application Support/orca/agy-sessions/1"
        chat(orca, "aa", [(14, 3, ago(100), nil), (15, 8, ago(90), nil)], modified: ago(1))
        chat(".gemini/antigravity-cli", "bb", [(14, 3, ago(300), nil), (15, 3, ago(290), ago(200))], modified: ago(200))
        chat(orca, "bb", [(14, 3, ago(300), nil), (15, 8, ago(290), nil)], modified: ago(250)) // An older copy
        home.database("\(orca)/conversation_summaries.db", "CREATE TABLE conversation_summaries (conversation_id, title, preview, status); INSERT INTO conversation_summaries VALUES ('aa', '', '# Hello\nthere', 'CASCADE_RUN_STATUS_IDLE');")
        #expect(read() == [Chat(id: "aa", title: "Hello", state: .working(since: ago(100))), Chat(id: "bb", title: "", state: .ended(at: ago(200), failed: false))])
    }

    @Test func pausesBetweenStepsAreNotTheEnd() {
        func state(_ kind: Int, _ status: Int, _ at: Double, quiet: Double = 0) -> Chat.State { AntigravityReader.state(kind: kind, status: status, at: ago(at), started: ago(900), quiet: quiet, now: now) }
        #expect(state(15, 3, 1) == .working(since: ago(900)))
        #expect(state(15, 3, 10) == .ended(at: ago(10), failed: false))
        #expect(state(132, 3, 10) == .working(since: ago(900)))
        #expect(state(132, 3, 100) == .ended(at: ago(100), failed: false))
        #expect(state(132, 2, 1000, quiet: 1000) == .working(since: ago(900)))
        #expect(state(132, 2, 5000, quiet: 5000) == .ended(at: ago(5000), failed: false))
        #expect(state(132, 9, 100) == .waiting(since: ago(100)))
        #expect(state(15, 6, 1) == .ended(at: ago(1), failed: false))
        #expect(state(15, 7, 100) == .ended(at: ago(100), failed: true))
    }

    @Test func readingLeavesNoTrace() throws {
        chat(".gemini/antigravity", "aa", [(14, 3, ago(300), nil), (15, 3, ago(290), ago(200))], modified: ago(200))
        #expect(read().count == 1)
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.path + "/.gemini/antigravity/conversations") == ["aa.db"])
    }
}

@Test func aFolderIsListedAgainWhenItChanges() throws {
    let home = Home(), listing = Listing(), folder = home.path + "/a"
    #expect(listing.files(in: folder) == [])
    home.write("a/1", "")
    #expect(listing.files(in: folder) == [folder + "/1"])
    home.write("a/2", "")
    #expect(listing.files(in: folder).sorted() == [folder + "/1", folder + "/2"])
    try FileManager.default.removeItem(atPath: folder + "/1")
    #expect(listing.files(in: folder) == [folder + "/2"])
    try FileManager.default.createDirectory(atPath: folder + "/b", withIntermediateDirectories: false)
    #expect(listing.realFolders(in: folder) == [folder + "/b"])
    try FileManager.default.removeItem(atPath: folder)
    #expect(listing.files(in: folder) == [])
}

@Test func nothingInstalledIsFine() {
    let statuses = Watcher(home: Home().path).read()
    #expect(statuses.count == 3 && statuses.values.allSatisfy { $0 == AgentStatus() })
}

@Suite struct LimitTests {
    @Test func theNewestNoteCounts() {
        let old = Limit(name: "week", left: 0.89, resets: now + 60, seen: ago(9000)), new = Limit(name: "week", left: 0.75, resets: now + 60, seen: ago(10))
        #expect(Limit.newest([old, new], now: now) == [new])
        #expect(Limit.newest([new, old], now: now) == [new])
    }

    @Test func nobodyKnowsHowMuchIsLeftAfterAReset() {
        let limits = Limit.newest([Limit(name: "5h", left: 0.2, resets: ago(100), seen: ago(900))], now: now)
        #expect(limits.map(\.hasReset) == [true])
        #expect(Limit.newest([Limit(name: "5h", left: 0.2, resets: ago(8 * 86400), seen: ago(9 * 86400))], now: now) == [])
    }

    @Test(arguments: [
        ("You've hit your 5-hour limit · resets 3:20am (America/Los_Angeles)", "2026-12-30T11:20:00Z"),
        ("You've hit your session limit · resets 1am (America/Los_Angeles)", "2026-12-30T09:00:00Z"),
        ("You've hit your weekly limit · resets Jan 4 at 4am (America/Los_Angeles)", "2027-01-04T12:00:00Z"),
        ("You’ve hit your usage limit. Upgrade to Pro or try again at 12:07 AM.", "2026-12-31T00:07:00Z"),
        ("You’ve hit your usage limit. Try again at 1:33 AM.", "2026-12-30T01:33:00Z"),
        ("You’ve hit your usage limit. Upgrade to Pro or try again at Jan 2nd, 2027 5:54 PM.", "2027-01-02T17:54:00Z"),
        ("You've hit your monthly spend limit · raise it at claude.ai/settings", nil),
    ]) func messagesSayWhenALimitResets(message: String, until: String?) {
        // "now" is 01:33:20 on December 30 in Greenwich, which is still the 29th in Los Angeles.
        #expect(LimitStop(message: message, at: now + 20, zone: .gmt).until == until.flatMap(Timestamp.parse))
    }

    @Test func anAgentCanGoOnWhenTheLastLimitResets() {
        func status(_ stop: LimitStop?, failed: Bool = true, _ limits: Limit...) -> AgentStatus {
            AgentStatus(chats: [Chat(id: "a", title: "", state: .ended(at: ago(600), failed: failed), stop: stop)], limits: limits)
        }
        let empty = Limit(name: "week", left: 0, resets: now + 9000, seen: now), full = Limit(name: "5h", left: 0.9, resets: now + 50, seen: now)
        #expect(status(LimitStop(until: now + 60), full).canGoOn(now: now) == now + 60)
        #expect(status(LimitStop(until: now + 60), full, empty).canGoOn(now: now) == now + 9000)
        #expect(status(nil, empty).canGoOn(now: now) == now + 9000)
        #expect(status(nil, full).canGoOn(now: now) == nil) // Some other error
        #expect(status(nil, failed: false, empty).canGoOn(now: now) == nil)
        #expect(Mood(status(LimitStop(until: now + 60)), now: now) == .dizzy)
        #expect(Mood(status(LimitStop(until: ago(60))), now: now) == .resting)
    }

    @Test func askingIsRare() {
        var rhythm = Rhythm()
        func used(_ seconds: Double, seen: Double? = nil) -> AgentStatus {
            AgentStatus(chats: [Chat(id: "a", title: "", state: .ended(at: ago(seconds), failed: false))], limits: seen.map { [Limit(name: "5h", left: 0.5, resets: now + 9000, seen: ago($0))] } ?? [])
        }
        #expect(!rhythm.isDue(.claude, AgentStatus(), .looking, now: now)) // Never used
        #expect(rhythm.isDue(.claude, used(5000), .background, now: now)) // Nothing known yet
        #expect(!rhythm.isDue(.claude, used(5000, seen: 4000), .background, now: now)) // Not used since
        #expect(rhythm.isDue(.claude, used(3000, seen: 4000), .background, now: now))
        #expect(!rhythm.isDue(.claude, used(100, seen: 200), .looking, now: now))
        #expect(rhythm.isDue(.claude, used(5000, seen: 4000), .looking, now: now))
        rhythm.note(.claude, answered: false, now: ago(400))
        #expect(!rhythm.isDue(.claude, used(100, seen: 4000), .looking, now: now)) // It didn't answer
        #expect(rhythm.isDue(.claude, used(100, seen: 4000), .pressed, now: now))
        #expect(!rhythm.isDue(.claude, used(100, seen: 60), .pressed, now: now))
        #expect(rhythm.isDue(.gpt, used(100, seen: 4000), .looking, now: now))
    }
}

/// Small scripts play the agents' programs.
@Suite struct AskerTests {
    let home = Home()

    private func program(_ name: String, _ script: String) {
        home.write("bin/" + name, "#!/bin/sh\n" + script)
        try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home.path + "/bin/" + name)
    }
    private func ask(_ agent: Agent) -> [Limit]? { Asker(home: home.path, folders: [home.path + "/bin"]).ask(agent) }

    @Test func withoutTheProgramsThereIsNoAnswer() {
        #expect(Agent.allCases.allSatisfy { ask($0) == nil })
    }

    @Test func claudeIsStoppedOnceItHasNotedTheLimits() {
        program("claude", #"""
        [ "$1 $2" = "-p /usage" ] || exit 1
        echo '{"cachedUsageUtilization":{"fetchedAtMs":1798594400000,"utilization":{"five_hour":{"utilization":0,"resets_at":null},"seven_day":{"utilization":44,"resets_at":"2027-01-04T12:00:00+00:00"}}}}' > "$HOME/.claude.json"
        exec sleep 30
        """#)
        let start = Date()
        #expect(ask(.claude) == [Limit(name: "5h", left: 1, resets: nil, seen: now), Limit(name: "week", left: 0.56, resets: Timestamp.parse("2027-01-04T12:00:00Z"), seen: now)])
        #expect(Date().timeIntervalSince(start) < 14)
    }

    @Test func codexAnswersAfterAGreeting() {
        program("codex", #"""
        read hello; case "$hello" in *initialize*) ;; *) exit 1;; esac
        echo '{"method":"something/else","params":{}}'; echo '{"id":1,"result":{}}'
        read ready; read question; case "$question" in *account/rateLimits/read*) ;; *) exit 1;; esac
        echo '{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":0,"windowDurationMins":300,"resetsAt":1798717092},"secondary":{"usedPercent":61,"windowDurationMins":10080,"resetsAt":1799200458}}}}'
        read end
        """#)
        let limits = ask(.gpt)
        #expect(limits?.map(\.name) == ["5h", "week"])
        #expect(limits?.map(\.resets) == [nil, Date(timeIntervalSince1970: 1_799_200_458)])
        program("codex", "read hello; echo nonsense; exit 1")
        #expect(ask(.gpt) == nil)
    }

    @Test func anOldAntigravityIsNotAsked() {
        let answer = #"""
        [ "$1" = "--version" ] && { echo VERSION; exit 0; }
        touch "$HOME/asked"
        echo '{"command":{"data":{"groups":[{"buckets":[{"id":"gemini-weekly","remaining_fraction":0.85,"reset_time":"2027-01-02T23:48:01Z"},{"id":"gemini-5h","remaining_fraction":1,"reset_time":"2026-12-31T16:14:04Z"}]},{"buckets":[{"id":"3p-5h","remaining_fraction":0.1}]}]}}}'
        """#
        program("agy", answer.replacingOccurrences(of: "VERSION", with: "1.5.9"))
        #expect(ask(.gemini) == nil)
        #expect(!FileManager.default.fileExists(atPath: home.path + "/asked"))
        program("agy", answer.replacingOccurrences(of: "VERSION", with: "1.10.0"))
        #expect(ask(.gemini)?.map { [$0.name, "\($0.left)", $0.resets == nil ? "" : "resets"] } == [["week", "0.85", "resets"], ["5h", "1.0", ""]])
    }
}
@Suite struct TryTests {
    @Test(arguments: [Agent.gpt, .gemini]) func hang(agent: Agent) {
        let start = Date(); let a = Asker(home: "/tmp/pg-h", folders: ["/tmp/pg-h/bin"]).ask(agent)
        print("HANG", agent, a as Any, Date().timeIntervalSince(start))
    }
}
