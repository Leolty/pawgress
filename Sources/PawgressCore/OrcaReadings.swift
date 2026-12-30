import Foundation

/// Orca looks up the usage limits of all three agents and keeps the results in a file. It is the only place on the Mac that has those of Antigravity, and often the newest one for the others.
///
/// The file only grows when a number changes. Without Orca, there is just no file.
final class OrcaReadings {
    private let path: String
    private var known: (stamp: Stamp, limits: [Agent: [Limit]])?

    init(home: String) { path = home + "/Library/Application Support/orca/orca-usage-readings.json" }

    private struct File: Decodable {
        struct Series: Decodable {
            var windowMinutes: Int
            /// Each one is the time, the part that was used in percent, and when the limit starts over.
            var points: [[Double?]]
        }
        var series: [String: Series]
    }

    func read() -> [Agent: [Limit]] {
        guard let stamp = Stamp(path) else { return [:] }
        if let known, known.stamp == stamp { return known.limits }
        // It is written again and again. While that happens, the last answer is good enough.
        guard let data = FileManager.default.contents(atPath: path), let file = try? JSONDecoder().decode(File.self, from: data) else { return known?.limits ?? [:] }
        let limits = Self.limits(file)
        known = (stamp, limits)
        return limits
    }

    private static func limits(_ file: File) -> [Agent: [Limit]] {
        var result: [Agent: [Limit]] = [:]
        for (key, series) in file.series {
            // "local|antigravity|default|gemini-5h": where, agent, account, limit
            let parts = key.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count == 4, series.windowMinutes >= 60, let point = series.points.last, point.count == 3, let at = point[0], let used = point[1] else { continue }
            let agent: Agent
            switch parts[1] {
            case "claude" where ["session", "weekly"].contains(parts[3]): agent = .claude
            case "codex" where ["session", "weekly"].contains(parts[3]): agent = .gpt
            // Antigravity counts the models of other companies on their own.
            case "antigravity" where parts[3].hasPrefix("gemini"): agent = .gemini
            default: continue
            }
            // Before the first use, the limit seems to start over a full window after every look.
            result[agent, default: []].append(Limit(name: Limit.name(minutes: series.windowMinutes), left: 1 - used / 100, resets: used > 0 ? point[2].map(date) : nil, seen: date(at)))
        }
        return result
    }

    private static func date(_ number: Double) -> Date { Date(timeIntervalSince1970: number > 1e11 ? number / 1000 : number) }
}
