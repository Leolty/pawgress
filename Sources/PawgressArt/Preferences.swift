import Foundation
import PawgressCore

/// How the creatures are drawn. Each one has its own pictures in "Art/Pictures".
public enum Style: String, Codable, CaseIterable, Sendable {
    case pixel, flat, glass, plush, chalk, neon

    public var name: String {
        switch self {
        case .flat: "Flat"
        case .pixel: "Pixel"
        case .glass: "Jelly Glass"
        case .plush: "Plush"
        case .chalk: "Chalk"
        case .neon: "Neon"
        }
    }
}

/// Everything that a person can change.
public struct Preferences: Codable, Equatable, Sendable {
    public enum Side: String, Codable, CaseIterable, Sendable { case left, right, hidden }
    public enum Detail: String, Codable, CaseIterable, Sendable { case compact, standard, full }
    public enum Motion: String, Codable, CaseIterable, Sendable { case lively, calm, still }

    public struct Pet: Codable, Equatable, Sendable {
        public var agent: Agent
        public var side = Side.left
        public var style: Style

        public init(agent: Agent, side: Side = .left, style: Style = .pixel) {
            self.agent = agent
            self.side = side
            self.style = style
        }

        /// A style or place that this version does not have falls back to the default, and the rest stays.
        public init(from decoder: Decoder) throws {
            let box = try decoder.container(keyedBy: CodingKeys.self)
            self.init(agent: try box.decode(Agent.self, forKey: .agent))
            if let side = try? box.decode(Side.self, forKey: .side) { self.side = side }
            if let style = try? box.decode(Style.self, forKey: .style) { self.style = style }
        }
    }

    /// In the order in which they stand, from left to right.
    public var pets = Agent.allCases.map { Pet(agent: $0) }

    // Beside the notch
    public var showsAge = true
    public var showsCount = true
    public var motion = Motion.lively
    public var showsInFullScreen = true

    // In the panel
    public var detail = Detail.standard
    public var showsTitles = true
    public var showsLimits = true
    public var countsUsed = false
    /// Whether the agents' own programs may be asked for the limits.
    public var asksForLimits = true
    /// The seconds until it opens.
    public var openDelay = 0.35

    /// The names of system sounds. Empty means silence.
    public var doneSound = ""
    public var waitingSound = ""

    public init() {}

    /// Who may be asked for its limits.
    public var asked: [Agent] { asksForLimits && showsLimits && detail != .compact ? visible.map(\.agent) : [] }

    public var visible: [Pet] { pets.filter { $0.side != .hidden } }

    public func pets(on side: Side) -> [Pet] { pets.filter { $0.side == side } }

    public subscript(agent: Agent) -> Pet {
        get { pets.first { $0.agent == agent } ?? Pet(agent: agent) }
        set { if let i = pets.firstIndex(where: { $0.agent == agent }) { pets[i] = newValue } }
    }

    /// Moves a creature by one place among all three.
    public mutating func move(_ agent: Agent, by distance: Int) {
        guard let i = pets.firstIndex(where: { $0.agent == agent }), pets.indices.contains(i + distance) else { return }
        pets.swapAt(i, i + distance)
    }

    /// One creature always stays, because an app without any would be impossible to find again.
    mutating func repair() {
        var seen: Set<Agent> = []
        pets = pets.filter { seen.insert($0.agent).inserted }
        for agent in Agent.allCases where !seen.contains(agent) { pets.append(Pet(agent: agent)) }
        if visible.isEmpty { pets[0].side = .left }
    }

    // What an older version did not know, or what a newer one calls differently, keeps its default.
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) { if let found = try? box.decode(T.self, forKey: key) { value = found } }
        read(.pets, &pets)
        read(.showsAge, &showsAge)
        read(.showsCount, &showsCount)
        read(.motion, &motion)
        read(.showsInFullScreen, &showsInFullScreen)
        read(.detail, &detail)
        read(.showsTitles, &showsTitles)
        read(.showsLimits, &showsLimits)
        read(.countsUsed, &countsUsed)
        read(.asksForLimits, &asksForLimits)
        read(.openDelay, &openDelay)
        read(.doneSound, &doneSound)
        read(.waitingSound, &waitingSound)
        repair()
    }
}

extension Agent: Codable {}
