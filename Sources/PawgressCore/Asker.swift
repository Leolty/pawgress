import Foundation

/// Asks the agents' own programs how much of the usage limits is left.
///
/// They are signed in already, so Pawgress never sees a login. None of these questions starts a chat or uses any of a limit.
public final class Asker {
    /// The programs run in a folder of their own. Claude Code notes it, which is how a question can be told from a chat.
    static let folder = "pawgress-asks"

    private let home: String
    private let folders: [String]

    /// An app doesn't know where the terminal looks for programs, so these are the usual places.
    public convenience init(home: String = NSHomeDirectory()) {
        let versions = Files.list(home + "/.nvm/versions/node").sorted { $0.compare($1, options: .numeric) == .orderedDescending }
        self.init(home: home, folders: [home + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", home + "/.claude/local", home + "/.bun/bin", home + "/.volta/bin", home + "/.npm-global/bin"]
            + versions.map { $0 + "/bin" } + ["/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin"])
    }

    init(home: String, folders: [String]) {
        self.home = home
        self.folders = folders
        signal(SIGPIPE, SIG_IGN) // A program that quits early should not take this one with it.
    }

    /// Takes a few seconds. Nil if there is no answer.
    public func ask(_ agent: Agent) -> [Limit]? {
        let limits = switch agent {
        case .claude: askClaude()
        case .gpt: askCodex()
        case .gemini: askAntigravity()
        }
        return limits?.isEmpty == false ? limits : nil
    }

    // MARK: Claude Code

    /// "/usage" notes the limits in a file right away, and then studies the chats of a whole week. So it is stopped as soon as the note is there.
    private func askClaude() -> [Limit]? {
        let before = ClaudeReader.limits(home: home)?.seen
        // The hooks of other apps should not hear about this.
        guard let run = Run("claude", ["-p", "/usage", "--no-session-persistence", "--strict-mcp-config", "--settings", #"{"disableAllHooks":true}"#], self, seconds: 20) else { return nil }
        defer { run.stop() }
        let end = Date() + 15
        while Date() < end {
            let isOver = !run.isRunning
            if let new = ClaudeReader.limits(home: home), new.seen != before { return new.limits }
            if isOver { break }
            usleep(50_000)
        }
        return nil
    }

    // MARK: Codex

    private func askCodex() -> [Limit]? {
        guard let run = Run("codex", ["app-server"], self, seconds: 20) else { return nil }
        defer { run.stop() }
        run.write(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"pawgress","version":"1"}}}"#)
        struct Answer: Decodable {
            struct Result: Decodable {
                struct Limits: Decodable {
                    var primary: Window?
                    var secondary: Window?
                }
                struct Window: Decodable {
                    var usedPercent: Double
                    var windowDurationMins: Int?
                    var resetsAt: Double?
                }
                var rateLimits: Limits?
            }
            var id: Int?
            var result: Result?
        }
        while let line = run.readLine() {
            guard let answer = try? JSONDecoder().decode(Answer.self, from: line), let id = answer.id else { continue }
            if id == 1 {
                run.write(#"{"jsonrpc":"2.0","method":"initialized","params":{}}"#)
                run.write(#"{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read","params":{}}"#)
            } else if id == 2 {
                let now = Date()
                return [answer.result?.rateLimits?.primary, answer.result?.rateLimits?.secondary].compactMap { window in
                    guard let window, let minutes = window.windowDurationMins, minutes >= 60 else { return nil }
                    // Before the first use, a limit seems to start over a full window after every look.
                    return Limit(name: Limit.name(minutes: minutes), left: 1 - window.usedPercent / 100, resets: window.usedPercent > 0 ? window.resetsAt.map(Date.init(timeIntervalSince1970:)) : nil, seen: now)
                }
            }
        }
        return nil
    }

    // MARK: Antigravity

    private func askAntigravity() -> [Limit]? {
        // An older one could take the question for a message to the model, which uses up some of the limit.
        guard let version = Run("agy", ["--version"], self, seconds: 10)?.readAll(), let number = String(decoding: version, as: UTF8.self).firstMatch(of: #/\d+\.\d+\.\d+/#),
              number.0.compare("1.5.22", options: .numeric) != .orderedAscending,
              let output = Run("agy", ["usage", "--json"], self, seconds: 20)?.readAll() else { return nil }
        struct Answer: Decodable {
            struct Command: Decodable { var data: Groups }
            struct Groups: Decodable { var groups: [Group] }
            struct Group: Decodable { var buckets: [Bucket] }
            struct Bucket: Decodable {
                var id: String
                var remaining_fraction: Double?
                var reset_time: String?
            }
            var command: Command
        }
        let now = Date(), names = ["gemini-5h": "5h", "gemini-weekly": "week"] // It counts the models of other companies on their own.
        return (try? JSONDecoder().decode(Answer.self, from: output))?.command.data.groups.flatMap(\.buckets).compactMap { bucket in
            guard let name = names[bucket.id], let left = bucket.remaining_fraction else { return nil }
            return Limit(name: name, left: left, resets: left < 1 ? bucket.reset_time.flatMap(Timestamp.parse) : nil, seen: now)
        }
    }

    // MARK: Programs

    /// A program that runs without a window, and never longer than it may.
    private final class Run {
        private let process = Process()
        private let input = Pipe(), output = Pipe()
        private var rest = Data()

        init?(_ name: String, _ arguments: [String], _ asker: Asker, seconds: Double = 10) {
            guard let program = asker.folders.map({ $0 + "/" + name }).first(where: FileManager.default.isExecutableFile) else { return nil }
            let place = NSTemporaryDirectory() + Asker.folder
            try? FileManager.default.createDirectory(atPath: place, withIntermediateDirectories: true)
            process.executableURL = URL(fileURLWithPath: program)
            process.arguments = arguments
            process.currentDirectoryURL = URL(fileURLWithPath: place)
            process.environment = [
                "HOME": asker.home, "USER": NSUserName(), "LOGNAME": NSUserName(), "TMPDIR": NSTemporaryDirectory(), "LANG": "en_US.UTF-8",
                "PATH": (asker.folders + ["/usr/bin", "/bin", "/usr/sbin", "/sbin"]).joined(separator: ":"),
                "DISABLE_AUTOUPDATER": "1", "AGY_CLI_DISABLE_AUTO_UPDATE": "true",
            ]
            process.qualityOfService = .utility
            process.standardInput = input
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let process = process
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + seconds) { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        }

        var isRunning: Bool { process.isRunning }

        func write(_ line: String) { try? input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8)) }

        /// Waits for the next line. Nil at the end.
        func readLine() -> Data? {
            while true {
                if let end = rest.firstIndex(of: UInt8(ascii: "\n")) {
                    defer { rest = Data(rest[(end + 1)...]) }
                    return Data(rest[..<end])
                }
                let more = output.fileHandleForReading.availableData
                if more.isEmpty { return nil }
                rest += more
            }
        }

        /// Everything it prints, if it ends well.
        func readAll() -> Data? {
            try? input.fileHandleForWriting.close()
            let data = try? output.fileHandleForReading.readToEnd()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? data : nil
        }

        func stop() {
            try? input.fileHandleForWriting.close()
            guard process.isRunning else { return }
            process.terminate()
            let end = Date() + 3
            while process.isRunning, Date() < end { usleep(20_000) }
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }
}

/// Decides when it is time to ask. The limits are only seen in the panel, so that is mostly when it opens.
public struct Rhythm {
    public enum Reason { case background, looking, pressed }

    private var last: [Agent: (at: Date, answered: Bool)] = [:]

    public init() {}

    public func isDue(_ agent: Agent, _ status: AgentStatus, _ reason: Reason, now: Date) -> Bool {
        // Somebody who has never used an agent may not even be signed in.
        guard let lastUse = status.lastUse(now: now) else { return false }
        let since = last[agent].map { now.timeIntervalSince($0.at) } ?? .infinity
        let seen = status.limits.map(\.seen).max() ?? .distantPast, age = status.limits.contains(where: \.hasReset) ? .infinity : now.timeIntervalSince(seen)
        switch reason {
        case .pressed: return min(since, age) >= 90 // Claude Code itself only looks once a minute.
        case .looking: return min(since, age) >= 300 && (since >= 1800 || last[agent]?.answered != false)
        case .background: return min(since, age) >= 900 && (since >= 1800 || last[agent]?.answered != false) && lastUse > max(seen, last[agent]?.at ?? .distantPast)
        }
    }

    public mutating func note(_ agent: Agent, answered: Bool, now: Date) { last[agent] = (now, answered) }
}
