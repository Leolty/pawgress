import Foundation

/// Reads all three agents. It only ever looks at files, so it works the same with Orca open or closed.
public final class Watcher {
    private let home: String
    private var claude: ClaudeReader
    private var codex: CodexReader
    private var antigravity: AntigravityReader
    private var orca: OrcaReadings

    public init(home: String = NSHomeDirectory()) {
        self.home = home
        claude = ClaudeReader(home: home)
        codex = CodexReader(home: home)
        antigravity = AntigravityReader(home: home)
        orca = OrcaReadings(home: home)
    }

    /// Forgets what is known, so that the next look starts from nothing.
    public func forget() {
        claude = ClaudeReader(home: home)
        codex = CodexReader(home: home)
        antigravity = AntigravityReader(home: home)
        orca = OrcaReadings(home: home)
    }

    public func read(now: Date = Date()) -> [Agent: AgentStatus] {
        let noted = orca.read()
        func status(_ agent: Agent, _ chats: [Chat], _ limits: [Limit]) -> AgentStatus {
            var status = AgentStatus(chats: chats)
            status.limits = Limit.newest(limits + (noted[agent] ?? []), lastUse: status.lastUse(now: now), now: now)
            return status
        }
        return [
            .claude: status(.claude, claude.read(now: now), claude.readLimits()),
            .gpt: status(.gpt, codex.read(now: now), codex.readLimits()),
            .gemini: status(.gemini, antigravity.read(now: now), []),
        ]
    }
}
