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

    public init(id: String, title: String, state: State) {
        self.id = id
        self.title = title
        self.state = state
    }
}

/// How much of a usage limit is left.
public struct Limit: Equatable, Sendable {
    public var name: String
    /// From 0 to 1.
    public var left: Double
    /// Nothing is known about this while a limit is untouched.
    public var resets: Date?
    /// When an agent or Orca noted it.
    public var seen: Date

    public init(name: String, left: Double, resets: Date?, seen: Date) {
        self.name = name
        self.left = min(1, max(0, left))
        self.resets = resets
        self.seen = seen
    }

    public static func name(minutes: Int) -> String { minutes == 10080 ? "week" : "\(minutes / 60)h" }

    /// The newest note about each limit. Once a limit has started over, an old note only helps if the agent has not worked since: then all of it is left.
    static func newest(_ notes: [Limit], lastUse: Date?, now: Date) -> [Limit] {
        Dictionary(grouping: notes, by: \.name).values.compactMap { notes in
            guard var limit = notes.max(by: { $0.seen < $1.seen }) else { return nil }
            if let resets = limit.resets, resets <= now {
                if let lastUse, lastUse > resets { return nil }
                limit.left = 1
                limit.resets = nil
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
