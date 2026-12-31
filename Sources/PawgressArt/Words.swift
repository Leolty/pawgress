import Foundation
import PawgressCore

/// The words in the open panel.
enum Words {
    static func duration(_ seconds: TimeInterval) -> String {
        switch max(0, seconds) {
        case ..<60: "less than a minute"
        case ..<3600: "\(Int(seconds / 60)) min"
        case ..<86400: "\(Int(seconds / 3600)) h" + (seconds < 10 * 3600 && Int(seconds / 60) % 60 > 0 ? " \(Int(seconds / 60) % 60) min" : "")
        case let long: Int(long / 86400) == 1 ? "1 day" : "\(Int(long / 86400)) days"
        }
    }

    static func state(_ status: AgentStatus, now: Date) -> String {
        guard let leading = status.leading else { return "not used yet" }
        if let free = status.canGoOn(now: now) { return free > now ? "back in " + duration(free.timeIntervalSince(now)) : "ready again" }
        return status.workingCount > 1 ? "\(status.workingCount) chats working" : state(leading, now: now)
    }

    static func state(_ chat: Chat, now: Date) -> String {
        switch chat.state {
        case .working(let since): "working for \(duration(now.timeIntervalSince(since)))"
        case .waiting: "waiting for you"
        case .ended(let at, let failed):
            (failed ? "stopped " : "finished ") + (now.timeIntervalSince(at) < 60 ? "just now" : duration(now.timeIntervalSince(at)) + " ago")
        }
    }

    /// The answer at a glance, for a card: only the largest unit of time.
    static func short(_ status: AgentStatus, now: Date) -> String {
        func rough(_ seconds: TimeInterval) -> String { duration(seconds < 3600 ? seconds : (seconds / 3600).rounded(.down) * 3600) }
        guard let leading = status.leading else { return "Not used yet" }
        if let free = status.canGoOn(now: now) { return free > now ? "Back in " + rough(free.timeIntervalSince(now)) : "Ready again" }
        switch leading.state {
        case .working where status.workingCount > 1: return "\(status.workingCount) chats working"
        case .working(let since): return now.timeIntervalSince(since) < 60 ? "Working" : "Working " + rough(now.timeIntervalSince(since))
        case .waiting: return "Your turn"
        case .ended(let at, let failed):
            let ago = now.timeIntervalSince(at)
            return (failed ? "Stopped " : "Done ") + (ago < 60 ? "just now" : rough(ago) + " ago")
        }
    }

    static func share(_ limit: Limit, used: Bool) -> String {
        limit.hasReset ? "–" : "\(Int(((used ? 1 - limit.left : limit.left) * 100).rounded()))% \(used ? "used" : "left")"
    }

    static func resets(_ limit: Limit, now: Date) -> String {
        guard let resets = limit.resets else { return "starts with the next message" }
        if limit.hasReset { return "has reset, there is no new number yet" }
        let far = resets.timeIntervalSince(now) > 86400
        return "resets " + resets.formatted(far ? .dateTime.weekday(.abbreviated).hour().minute() : .dateTime.hour().minute()) + ", in " + duration(resets.timeIntervalSince(now))
    }

    static func resetsShort(_ limit: Limit, now: Date) -> String {
        limit.hasReset ? "has reset" : limit.resets.map { "resets in " + duration($0.timeIntervalSince(now)) } ?? "not started"
    }

    /// Only worth a mention when a number is not from right now.
    static func seen(_ limit: Limit, now: Date) -> String? {
        now.timeIntervalSince(limit.seen) < 900 ? nil : "as of " + limit.seen.formatted(now.timeIntervalSince(limit.seen) > 64800 ? .dateTime.weekday(.abbreviated).hour().minute() : .dateTime.hour().minute())
    }
}
