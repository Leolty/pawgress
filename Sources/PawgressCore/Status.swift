import Foundation

public enum Agent: String, CaseIterable, Sendable {
    case claude, gpt, gemini

    public var name: String {
        switch self {
        case .claude: "Claude"
        case .gpt: "Codex"
        case .gemini: "Gemini"
        }
    }
}

/// One conversation with an agent, wherever it was opened.
public struct Chat: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case working(since: Date)
        /// Stopped in the middle of a task, until a person answers.
        case waiting(since: Date)
        case ended(at: Date, failed: Bool)
    }

    public var id: String
    public var title: String
    public var state: State
    /// Set if a usage limit stopped it.
    public var stop: LimitStop?

    public init(id: String, title: String, state: State, stop: LimitStop? = nil) {
        self.id = id
        self.title = title
        self.state = state
        self.stop = stop
    }
}

/// A usage limit that ran out in the middle of a chat.
public struct LimitStop: Equatable, Sendable {
    /// When the limit starts over, if the agent said so.
    public var until: Date?

    public init(until: Date?) { self.until = until }

    /// Reads "resets 3:20am (America/Los_Angeles)", "resets Jan 4 at 4am (Europe/Berlin)", "try again at 9:07 AM." and "try again at Jan 4th, 2027 5:54 PM."
    init(message: String, at: Date, zone: TimeZone = .current) {
        guard let match = message.firstMatch(of: #/(?:resets|try again at) (?:([A-Z][a-z]{2})[a-z]* (\d{1,2})(?:st|nd|rd|th)?(?:, (\d{4}))?,? (?:at )?)?(\d{1,2})(?::(\d{2}))? ?([ap])\.?m\.?(?: \(([^)]+)\))?/#.ignoresCase()),
              let hour = Int(match.4), (1...12).contains(hour) else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = match.7.flatMap { TimeZone(identifier: String($0)) } ?? zone
        var parts = DateComponents(hour: hour % 12 + (match.6.lowercased() == "p" ? 12 : 0), minute: match.5.flatMap { Int($0) } ?? 0, second: 0)
        if let name = match.1 {
            let names = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
            guard let month = names.firstIndex(of: name.lowercased()) else { return }
            parts.month = month + 1
            parts.day = match.2.flatMap { Int($0) }
        }
        if let year = match.3.flatMap({ Int($0) }) {
            parts.year = year
            until = calendar.date(from: parts)
        } else {
            // The next time that a clock shows this. The message has no seconds, so it can be the minute that has just begun.
            until = calendar.nextDate(after: at - 60, matching: parts, matchingPolicy: .nextTime)
        }
    }
}

/// How much of a usage limit is left.
public struct Limit: Equatable, Sendable {
    public var name: String
    /// From 0 to 1.
    public var left: Double
    /// Nothing is known about this while a limit is untouched.
    public var resets: Date?
    /// When the agent noted it.
    public var seen: Date
    /// It has started over since then, so how much is left is only a guess.
    public var hasReset = false

    public init(name: String, left: Double, resets: Date?, seen: Date) {
        self.name = name
        self.left = min(1, max(0, left))
        self.resets = resets
        self.seen = seen
    }

    public static func name(minutes: Int) -> String { minutes == 10080 ? "week" : "\(minutes / 60)h" }

    /// The newest note about each limit. Once a limit has started over, nobody knows how much is left until there is a new note: the agent may have worked on another computer.
    static func newest(_ notes: [Limit], now: Date) -> [Limit] {
        Dictionary(grouping: notes, by: \.name).values.compactMap { notes in
            guard var limit = notes.max(by: { $0.seen < $1.seen }) else { return nil }
            if let resets = limit.resets, resets <= now {
                if now.timeIntervalSince(resets) > 7 * 86400 { return nil }
                limit.left = 1
                limit.hasReset = true
            }
            return limit
        }.sorted { ($0.name == "week" ? 1 : 0, $0.name) < ($1.name == "week" ? 1 : 0, $1.name) }
    }
}

/// Everything the app shows about one agent.
public struct AgentStatus: Equatable, Sendable {
    public var chats: [Chat] = []
    public var limits: [Limit] = []

    public init(chats: [Chat] = [], limits: [Limit] = []) {
        self.chats = chats
        self.limits = limits
    }

    /// When the agent last did something, as far as the chats tell.
    func lastUse(now: Date) -> Date? {
        chats.map { if case .ended(let at, _) = $0.state { at } else { now } }.max()
    }

    /// When an agent that was stopped by a usage limit can go on. This can also be in the past.
    public func canGoOn(now: Date) -> Date? {
        guard let leading, case .ended(_, true) = leading.state else { return nil }
        // Another limit may have run out as well, and then the last one counts.
        let empty = limits.filter { $0.left < 0.005 && !$0.hasReset }.compactMap(\.resets)
        return (empty + [leading.stop?.until].compactMap { $0 }).max()
    }

    /// The chats for a list: what goes on first, then what ended last.
    public var recent: [Chat] {
        func rank(_ chat: Chat) -> (Int, Date) {
            switch chat.state {
            case .waiting(let since): (2, since)
            case .working(let since): (1, since)
            case .ended(let at, _): (0, at)
            }
        }
        return chats.sorted { rank($0) > rank($1) }
    }

    public var workingCount: Int { chats.count { if case .working = $0.state { true } else { false } } }

    public var waitingCount: Int { chats.count { if case .waiting = $0.state { true } else { false } } }

    public enum News: Sendable { case waits, finished }

    /// What is worth telling since an earlier look, even while other chats go on: one started to wait, or one that worked has just ended.
    public func news(since old: AgentStatus, now: Date) -> News? {
        let before = Dictionary(old.chats.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
        var news: News?
        for chat in chats {
            switch (before[chat.id], chat.state) {
            case (.waiting, .waiting): continue
            case (_, .waiting): return .waits
            case (.working, .ended(let at, _)) where now.timeIntervalSince(at) < 300: news = .finished
            default: continue
            }
        }
        return news
    }

    /// The chat that decides how the creature behaves. One that is working beats one that waits for an answer, which beats all finished ones. Among equals, the most recent wins.
    public var leading: Chat? {
        func rank(_ chat: Chat) -> (Int, Date) {
            switch chat.state {
            case .working(let since): (2, since)
            case .waiting(let since): (1, since)
            case .ended(let at, _): (0, at)
            }
        }
        return chats.max { rank($0) < rank($1) }
    }
}

/// What a creature is doing. The time since an agent finished shows as a pet that calms down and falls asleep.
public enum Mood: String, CaseIterable, Sendable {
    case working, waiting
    /// Finished less than 5 minutes ago.
    case cheering
    /// Finished less than 30 minutes ago.
    case resting
    /// Finished less than 3 hours ago.
    case asleep
    /// Finished long ago, or never used.
    case faded
    /// Stopped by an error or a usage limit, less than 3 hours ago.
    case dizzy

    /// Once a limit has started over, there is nothing wrong anymore.
    public init(_ status: AgentStatus, now: Date) {
        self.init(status.leading, now: now)
        if self == .dizzy, let free = status.canGoOn(now: now), free <= now { self = .resting }
    }

    public init(_ chat: Chat?, now: Date) {
        switch chat?.state {
        case nil: self = .faded
        case .working: self = .working
        case .waiting: self = .waiting
        case .ended(let at, let failed):
            switch now.timeIntervalSince(at) {
            case (3 * 3600)...: self = .faded
            case _ where failed: self = .dizzy
            case ..<300: self = .cheering
            case ..<1800: self = .resting
            default: self = .asleep
            }
        }
    }
}

/// "now", "4m", "3h", "2d"
public func shortAge(_ seconds: TimeInterval) -> String {
    switch seconds {
    case ..<60: "now"
    case ..<3600: "\(Int(seconds / 60))m"
    case ..<86400: "\(Int(seconds / 3600))h"
    default: "\(Int(seconds / 86400))d"
    }
}
