import Foundation

/// Reads all three agents. It only ever looks at files.
public final class Watcher {
    private let home: String
    private var claude: ClaudeReader
    private var codex: CodexReader
    private var antigravity: AntigravityReader
    private var answers: [Agent: [Limit]] = [:]

    public init(home: String = NSHomeDirectory()) {
        self.home = home
        claude = ClaudeReader(home: home)
        codex = CodexReader(home: home)
        antigravity = AntigravityReader(home: home)
    }

    /// Forgets what is known, so that the next look starts from nothing.
    public func forget() {
        claude = ClaudeReader(home: home)
        codex = CodexReader(home: home)
        antigravity = AntigravityReader(home: home)
    }

    /// Keeps what an agent's own program has answered.
    public func note(_ limits: [Limit], for agent: Agent) { answers[agent] = limits }

    public func read(now: Date = Date()) -> [Agent: AgentStatus] {
        func status(_ agent: Agent, _ chats: [Chat], _ limits: [Limit]) -> AgentStatus {
            AgentStatus(chats: chats, limits: Limit.newest(limits + (answers[agent] ?? []), now: now))
        }
        return [
            .claude: status(.claude, claude.read(now: now), claude.readLimits()),
            .gpt: status(.gpt, codex.read(now: now), codex.readLimits()),
            .gemini: status(.gemini, antigravity.read(now: now), []),
        ]
    }
}
