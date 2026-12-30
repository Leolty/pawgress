import AppKit
import Testing
@testable import PawgressArt
@testable import PawgressCore

private func ended(_ seconds: Double, failed: Bool = false, id: String = "") -> Chat { Chat(id: id, title: "", state: .ended(at: ago(seconds), failed: failed)) }

@Suite struct CreatureTests {
    /// Every combination that the settings offer needs its pictures, in both sizes.
    @Test(arguments: Style.allCases) func everyStyleHasPictures(style: Style) throws {
        for agent in Agent.allCases {
            for large in [false, true] {
                let image = try #require(Sheet.image(Preferences.Pet(agent: agent, style: style), large: large))
                let scale = large && style != .pixel ? 4 : 2
                #expect(image.width == Int(Sheet.size.width) * scale * Sheet.columns)
                #expect(image.height == Int(Sheet.size.height) * scale * Sheet.rows)
            }
        }
    }

    /// Otherwise a line of the next picture could show up beside a creature.
    @Test(arguments: Style.allCases) func everyPictureHasAnEmptyEdge(style: Style) throws {
        for agent in Agent.allCases {
            for large in [false, true] {
                let image = try #require(Sheet.image(Preferences.Pet(agent: agent, style: style), large: large))
                let width = image.width / Sheet.columns, height = image.height / Sheet.rows
                var alpha = [UInt8](repeating: 0, count: image.width * image.height)
                let context = CGContext(data: &alpha, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
                try #require(context).draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                let columns = (0..<Sheet.columns).flatMap { [$0 * width, ($0 + 1) * width - 1] }, rows = (0..<Sheet.rows).flatMap { [$0 * height, ($0 + 1) * height - 1] }
                #expect((0..<image.height).allSatisfy { y in columns.allSatisfy { alpha[y * image.width + $0] == 0 } })
                #expect(rows.allSatisfy { y in (0..<image.width).allSatisfy { alpha[y * image.width + $0] == 0 } })
            }
        }
    }

    /// The clips lie on the sheet one after another, with nothing left over.
    @Test func theClipsFillTheSheet() {
        let clips = [Sheet.work, Sheet.jump, Sheet.done, Sheet.rest, Sheet.sleep, Sheet.wait, Sheet.stopped]
        #expect(clips.flatMap(\.pictures) == Array(0..<Sheet.columns * Sheet.rows))
        #expect(Sheet.work.calmer.pictures == [0, 2, 4, 6, 8, 10])
        #expect(Sheet.part(0) == CGRect(x: 0, y: 0.875, width: 1 / 12.0, height: 0.125))
    }

    @Test @MainActor func theSettingsHaveASampleOfEveryStyle() {
        for agent in Agent.allCases { #expect(Sheet.samples[agent]?.count == Style.allCases.count) }
    }

    @Test func aCreatureCalmsDown() {
        #expect([0, 299, 301, 1799, 1801, 10_799, 10_801].map { Mood(ended($0), now: now) } == [.cheering, .cheering, .resting, .resting, .asleep, .asleep, .faded])
        #expect(Mood(ended(10, failed: true), now: now) == .dizzy)
        #expect(Mood(nil, now: now) == .faded)
    }

    @Test func anyWorkingChatMeansWorking() {
        let status = AgentStatus(chats: [ended(1), Chat(id: "w", title: "", state: .working(since: ago(9000))), Chat(id: "q", title: "", state: .waiting(since: ago(2)))])
        #expect(Mood(status.leading, now: now) == .working)
        #expect(status.workingCount == 1)
        #expect(status.recent.map(\.id) == ["q", "w", ""])
        #expect(AgentStatus(chats: [ended(50), ended(5), ended(500)]).leading == ended(5))
    }

    @Test func everyChatHasNewsOfItsOwn() {
        func status(_ a: Chat.State, _ b: Chat.State) -> AgentStatus { AgentStatus(chats: [Chat(id: "a", title: "", state: a), Chat(id: "b", title: "", state: b)]) }
        let busy = Chat.State.working(since: ago(60)), waits = Chat.State.waiting(since: ago(1)), done = Chat.State.ended(at: ago(1), failed: false)
        #expect(status(busy, busy).news(since: status(busy, busy), now: now) == nil)
        #expect(status(busy, done).news(since: status(busy, busy), now: now) == .finished)
        #expect(status(busy, waits).news(since: status(busy, busy), now: now) == .waits)
        #expect(status(done, waits).news(since: status(busy, busy), now: now) == .waits)
        #expect(status(busy, waits).news(since: status(busy, waits), now: now) == nil)
        #expect(status(busy, done).news(since: status(busy, done), now: now) == nil)
        #expect(status(busy, .ended(at: ago(4000), failed: false)).news(since: status(busy, busy), now: now) == nil)
        #expect(AgentStatus(chats: [ended(1)]).news(since: AgentStatus(), now: now) == nil)
    }

    @Test func agesAreShort() {
        #expect([-5, 59, 60, 3599, 3600, 86_399, 86_400, 9e5].map(shortAge) == ["now", "now", "1m", "59m", "1h", "23h", "1d", "10d"])
    }
}

@Suite struct PreferencesTests {
    private func decode(_ text: String) throws -> Preferences { try JSONDecoder().decode(Preferences.self, from: Data(text.utf8)) }

    @Test func theyAreTheSameAfterSaving() throws {
        var preferences = Preferences()
        preferences[.gpt] = .init(agent: .gpt, side: .right, style: .chalk)
        preferences.move(.gemini, by: -2)
        preferences.move(.gemini, by: -1)
        preferences.detail = .full
        preferences.doneSound = "Glass"
        #expect(try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(preferences)) == preferences)
    }

    @Test func whatIsMissingOrUnknownKeepsItsDefault() throws {
        #expect(try decode("{}") == Preferences())
        let preferences = try decode(#"{"motion":"dancing","showsAge":false,"pets":[{"agent":"gemini","side":"right","style":"neon"}]}"#)
        #expect(preferences.motion == .lively)
        #expect(!preferences.showsAge)
        #expect(preferences.pets.map(\.agent) == [.gemini, .claude, .gpt])
    }

    /// The first version had one more style.
    @Test func aStyleThatIsGoneOnlyChangesTheStyle() throws {
        let preferences = try decode(#"{"pets":[{"agent":"gpt","side":"right","style":"sticker"},{"agent":"claude","side":"left","style":"neon"}]}"#)
        #expect(preferences.pets == [.init(agent: .gpt, side: .right, style: .pixel), .init(agent: .claude, style: .neon), .init(agent: .gemini)])
    }

    @Test func oneCreatureAlwaysStays() throws {
        let hidden = Agent.allCases.map { #"{"agent":"\#($0.rawValue)","side":"hidden","style":"flat"}"# }.joined(separator: ",")
        #expect(try decode(#"{"pets":[\#(hidden)]}"#).visible.count == 1)
    }
}

/// Closed, the creatures belong to the menu bar. They must never reach down into a window.
@MainActor @Test(arguments: [CGSize(width: 185, height: 32), CGSize(width: 0, height: 24)]) func theClosedNotchStaysInTheMenuBar(notch: CGSize) {
    var preferences = Preferences()
    let view = NotchView(notch: notch, preferences: preferences)
    #expect(view.body.height == notch.height)
    #expect(view.body.maxY == view.bounds.maxY)
    #expect(view.body.maxX == view.notch.maxX)
    #expect(view.notch.minX - view.body.minX < 100)

    // One on the right, one hidden: the black area only reaches as far as it has to.
    preferences[.gemini].side = .right
    preferences[.gpt].side = .hidden
    view.setPreferences(preferences)
    #expect(view.notch.minX - view.body.minX == NotchView.wing(1))
    #expect(view.body.maxX - view.notch.maxX == NotchView.wing(1))
    #expect(view.body.height == notch.height)
}

/// Sends real clicks through a window that nobody sees.
@MainActor @Test func thePanelReactsToClicks() throws {
    let view = NotchView(notch: CGSize(width: 185, height: 32), preferences: Preferences())
    let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = view
    view.show([.claude: AgentStatus(chats: [ended(5, id: "a"), ended(500, id: "b")])], now: now)
    view.setOpen(true)
    let panel = try #require(view.subviews.compactMap { $0 as? PanelView }.first)
    func click(_ target: NSView) throws {
        let place = target.convert(CGPoint(x: target.bounds.midX, y: target.bounds.midY), to: nil)
        #expect(view.hitTest(place) === target)
        let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: place, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 0))
        if let button = target as? NSButton { button.performClick(nil) } else { target.mouseUp(with: up) }
    }

    // A card shows more below, another one replaces that, and a second click takes it away.
    let closed = view.body.height
    try click(panel.cards[0])
    let open = view.body.height
    #expect(open > closed)
    try click(panel.cards[1])
    #expect(view.body.height > closed && !panel.cards[0].isChosen && panel.cards[1].isChosen)
    try click(panel.cards[1])
    #expect(view.body.height == closed)

    var pressed: [String] = []
    view.refresh = { pressed.append("refresh") }
    view.openSettings = { pressed.append("settings") }
    try click(#require(panel.buttons[.refresh]))
    try click(#require(panel.buttons[.settings]))
    try click(#require(panel.buttons[.pin]))
    #expect(pressed == ["refresh", "settings"])
    #expect(view.isPinned)
}

@MainActor @Test func aCardSaysTheAnswerInAFewWords() {
    func short(_ states: Chat.State...) -> String { Words.short(AgentStatus(chats: states.enumerated().map { Chat(id: "\($0)", title: "", state: $1) }), now: now) }
    #expect(short(.working(since: ago(754))) == "Working 12 min")
    #expect(short(.working(since: ago(20))) == "Working")
    #expect(short(.working(since: ago(9)), .working(since: ago(9))) == "2 chats working")
    #expect(short(.waiting(since: ago(9))) == "Your turn")
    #expect(short(.ended(at: ago(20), failed: false)) == "Done just now")
    #expect(short(.ended(at: ago(4430), failed: false)) == "Done 1 h ago")
    #expect(short(.ended(at: ago(200_000), failed: true)) == "Stopped 2 days ago")
    #expect(short() == "Not used yet")
}

@MainActor @Test(arguments: Preferences.Detail.allCases) func theOpenPanelFitsIntoItsWindow(detail: Preferences.Detail) {
    var preferences = Preferences()
    preferences.detail = detail
    let chats = (0..<9).map { ended(Double($0) * 1000, id: "\($0)") }, limits = ["5h", "week"].map { Limit(name: $0, left: 0.5, resets: nil, seen: now) }
    let view = NotchView(notch: CGSize(width: 185, height: 38), preferences: preferences), closed = view.body
    view.show(Dictionary(uniqueKeysWithValues: Agent.allCases.map { ($0, AgentStatus(chats: chats, limits: limits)) }), now: now)
    view.setOpen(true)
    #expect(view.bounds.contains(view.body))
    #expect(view.body.contains(closed.intersection(view.notch)))
    view.setPinned(true)
    view.setOpen(false)
    #expect(view.body == closed)
    #expect(!view.isPinned)
}
