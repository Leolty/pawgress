import AppKit
import PawgressCore

/// What the open panel says: a card for each creature, more about one of them below, and three buttons beside the notch.
@MainActor
final class PanelView: NSView {
    enum Button: CaseIterable { case refresh, pin, settings }

    let notch: CGSize
    private(set) var cards: [CardView] = []
    private(set) var buttons: [Button: NSButton] = [:]
    var press: (Button) -> Void = { _ in }
    /// The space that everything needs has changed.
    var resize: () -> Void = {}

    private let checked = NSTextField(labelWithString: "")
    private let more = MoreView()
    private var statuses: [Agent: AgentStatus] = [:]
    private var preferences = Preferences()
    private var now = Date()
    private var chosen: Agent?

    private static let edge: CGFloat = 12, gap: CGFloat = 8

    override var isFlipped: Bool { true }

    init(notch: CGSize) {
        self.notch = notch
        super.init(frame: .zero)
        wantsLayer = true
        checked.font = rounded(10.5, .medium)
        checked.textColor = NSColor(white: 1, alpha: 0.45)
        addSubview(checked)
        addSubview(more)
        for button in Button.allCases {
            let view = EagerButton()
            view.target = self
            view.action = #selector(pressed)
            buttons[button] = view
            addSubview(view)
        }
        set(.refresh, "arrow.clockwise", "Check again now")
        setPinned(false)
        set(.settings, "gearshape.fill", "Settings")
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func set(_ button: Button, _ symbol: String, _ label: String) {
        let size = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
        buttons[button]!.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?.withSymbolConfiguration(size)
        buttons[button]!.toolTip = label
    }

    func setPinned(_ pinned: Bool) {
        set(.pin, pinned ? "pin.fill" : "pin", pinned ? "Close when the pointer leaves" : "Keep open")
        buttons[.pin]!.contentTintColor = pinned ? Mood.waiting.color : EagerButton.tint
    }

    @objc private func pressed(_ sender: NSButton) {
        guard let button = buttons.first(where: { $0.value === sender })?.key else { return }
        press(button)
    }

    // MARK: Contents

    func show(_ statuses: [Agent: AgentStatus], _ preferences: Preferences, checkedAt: Date?, isChecking: Bool, now: Date) {
        (self.statuses, self.preferences, self.now) = (statuses, preferences, now)
        let agents = preferences.visible.map(\.agent)
        if cards.map(\.agent) != agents {
            cards.forEach { $0.removeFromSuperview() }
            cards = agents.map { agent in
                let card = CardView(agent)
                card.press = { [weak self] in self?.choose(agent) }
                addSubview(card)
                return card
            }
        }
        if preferences.detail != .standard || chosen.map(agents.contains) == false { chosen = nil }
        // All cards have room for the same things, so that everything lines up.
        let limits = preferences.detail == .compact || !preferences.showsLimits ? 0 : cards.map { min(2, statuses[$0.agent]?.limits.count ?? 0) }.max() ?? 0
        for card in cards { card.show(statuses[card.agent] ?? AgentStatus(), preferences, limits: limits, now: now) }
        fillMore()
        checked.stringValue = isChecking ? "Checking…" : checkedAt.map { now.timeIntervalSince($0) < 5 ? "Up to date" : "Checked \(Int(now.timeIntervalSince($0))) s ago" } ?? ""
        spin(isChecking)
        layOut()
    }

    func choose(_ agent: Agent?) {
        guard preferences.detail == .standard else { return }
        chosen = agent == chosen ? nil : agent
        fillMore()
        resize()
        let appear = CABasicAnimation(keyPath: "opacity")
        appear.fromValue = 0
        appear.beginTime = CACurrentMediaTime() + 0.12 // Not before there is black behind it.
        appear.duration = 0.16
        appear.fillMode = .backwards
        more.layer?.add(appear, forKey: "opacity")
    }

    func forgetChosen() { chosen = nil }

    private func fillMore() {
        for card in cards { card.isChosen = card.agent == chosen }
        var lines: [MoreView.Line] = []
        func line(_ chat: Chat, _ agent: Agent, named: Bool) -> MoreView.Line {
            let title = preferences.showsTitles && !chat.title.isEmpty ? chat.title : "Chat"
            return .init(label: named ? agent.name : nil, text: title, detail: Words.state(chat, now: now), color: Mood(chat, now: now).color)
        }
        // What decides how a creature looks is already on its card.
        func others(_ agent: Agent) -> [Chat] { statuses[agent].map { status in status.recent.filter { $0.id != status.leading?.id } } ?? [] }
        if let chosen {
            // Also the one on the card, because a card is too narrow for most names.
            let chats = [statuses[chosen]?.leading].compactMap { $0 } + others(chosen)
            lines = chats.prefix(4).map { line($0, chosen, named: false) }
            if lines.isEmpty { lines = [.init(text: "No chats yet", detail: "")] }
            if preferences.showsLimits {
                lines += (statuses[chosen]?.limits ?? []).map { .init(label: $0.name, text: Words.resets($0, now: now), detail: Words.seen($0, now: now) ?? "") }
            }
        } else if preferences.detail == .full {
            let all = cards.flatMap { card in others(card.agent).map { (card.agent, $0) } }
            lines = all.sorted { Self.order($0.1) > Self.order($1.1) }.prefix(5).map { line($1, $0, named: true) }
        }
        more.lines = lines
    }

    /// Who works comes first, then who finished last.
    private static func order(_ chat: Chat) -> Date {
        switch chat.state {
        case .working, .waiting: .distantFuture
        case .ended(let at, _): at
        }
    }

    private func spin(_ spinning: Bool) {
        let button = buttons[.refresh]!
        guard let layer = button.layer, (layer.animation(forKey: "spin") != nil) != spinning else { return }
        guard spinning else { return layer.removeAnimation(forKey: "spin") }
        // A button's layer turns around its corner. This turns it around its middle.
        let middle = CATransform3DMakeTranslation(button.bounds.midX, button.bounds.midY, 0), turn = CAKeyframeAnimation(keyPath: "transform")
        turn.values = (0...8).map { i in
            let back = CATransform3DMakeTranslation(-button.bounds.midX, -button.bounds.midY, 0)
            return NSValue(caTransform3D: CATransform3DConcat(CATransform3DConcat(back, CATransform3DMakeRotation(-CGFloat(i) * .pi / 4 * (layer.isGeometryFlipped ? -1 : 1), 0, 0, 1)), middle))
        }
        if layer.anchorPoint != .zero { turn.values = (0...8).map { NSValue(caTransform3D: CATransform3DMakeRotation(-CGFloat($0) * .pi / 4, 0, 0, 1)) } }
        turn.duration = 0.7
        turn.repeatCount = .infinity
        layer.add(turn, forKey: "spin")
    }

    // MARK: Layout

    /// Three cards decide the width themselves. With fewer, the words and buttons beside the notch do.
    static func width(cards: Int, notch: CGSize) -> CGFloat { max(cards > 2 ? 480 : 340, notch.width + 230) }

    var size: CGSize {
        let below = more.lines.isEmpty ? 0 : Self.gap + more.height
        return CGSize(width: Self.width(cards: cards.count, notch: notch), height: notch.height + 4 + (cards.first?.height ?? 0) + below + Self.edge)
    }

    func layOut() {
        checked.frame = CGRect(x: 18, y: (notch.height - 14) / 2, width: (bounds.width - notch.width) / 2 - 22, height: 14)
        for (i, button) in Button.allCases.reversed().enumerated() {
            buttons[button]!.frame = CGRect(x: bounds.width - 12 - 28 * CGFloat(i + 1), y: (notch.height - 24) / 2, width: 26, height: 24)
        }
        let count = CGFloat(max(1, cards.count)), width = (bounds.width - Self.edge * 2 - Self.gap * (count - 1)) / count
        for (i, card) in cards.enumerated() { card.frame = CGRect(x: Self.edge + (width + Self.gap) * CGFloat(i), y: notch.height + 4, width: width, height: card.height) }
        more.isHidden = more.lines.isEmpty
        more.frame = CGRect(x: Self.edge, y: notch.height + 4 + (cards.first?.height ?? 0) + Self.gap, width: bounds.width - Self.edge * 2, height: more.height)
    }

    /// Where a creature stands, in this view.
    func place(for agent: Agent) -> CGRect? { cards.first { $0.agent == agent }.map { $0.picture.offsetBy(dx: $0.frame.minX, dy: $0.frame.minY) } }
}

/// The panel never takes the keyboard from the app in front, so its buttons have to accept a click that comes out of nowhere.
private final class EagerButton: NSButton {
    static let tint = NSColor(white: 1, alpha: 0.6)

    init() {
        super.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        contentTintColor = Self.tint
        wantsLayer = true
        layer!.cornerRadius = 8
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { layer!.backgroundColor = CGColor(gray: 1, alpha: 0.14) }
    override func mouseExited(with event: NSEvent) { layer!.backgroundColor = nil }
    override func viewDidHide() { layer!.backgroundColor = nil }
}

/// One creature on its little stage, and what it is up to.
@MainActor
final class CardView: NSView {
    let agent: Agent
    var press: () -> Void = {}
    var isChosen = false { didSet { if isChosen != oldValue { needsDisplay = true } } }

    private var status = AgentStatus()
    private var preferences = Preferences()
    private var limitCount = 0
    private var now = Date()
    private var isHovered = false { didSet { if isHovered != oldValue { needsDisplay = true } } }

    override var isFlipped: Bool { true }

    init(_ agent: Agent) {
        self.agent = agent
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// `limits` is how many limits the cards have room for.
    func show(_ status: AgentStatus, _ preferences: Preferences, limits: Int, now: Date) {
        (self.status, self.preferences, self.limitCount, self.now) = (status, preferences, limits, now)
        needsDisplay = true
        setAccessibilityRole(canPress ? .button : .staticText)
        setAccessibilityLabel(([agent.name + " " + Words.state(status, now: now)] + self.limits.map { "\($0.name) limit \(Words.share($0, used: preferences.countsUsed))" }).joined(separator: ", "))
        toolTip = title.isEmpty ? nil : title
    }

    override func mouseEntered(with event: NSEvent) { isHovered = canPress }
    override func mouseExited(with event: NSEvent) { isHovered = false }
    override func viewDidHide() { isHovered = false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseUp(with event: NSEvent) { if canPress, bounds.contains(convert(event.locationInWindow, from: nil)) { press() } }
    override func accessibilityPerformPress() -> Bool { if canPress { press() }; return canPress }

    private var canPress: Bool { preferences.detail == .standard }
    private var limits: [Limit] { Array(status.limits.prefix(limitCount)) }
    private var hasTitle: Bool { preferences.showsTitles && preferences.detail != .compact }
    private var title: String { hasTitle ? status.leading?.title ?? "" : "" }

    // MARK: Layout

    private static let words: CGFloat = 78
    private var limitHeight: CGFloat { preferences.detail == .full ? 35 : 23 }
    var picture: CGRect { CGRect(x: ((bounds.width - 54) / 2).rounded(), y: 10, width: 54, height: 62) }
    var height: CGFloat { Self.words + 37 + (hasTitle ? 17 : 0) + (limitCount == 0 ? 8 : 9 + limitHeight * CGFloat(limitCount) + 3) }

    override func draw(_ dirtyRect: NSRect) {
        let mood = Mood(status.leading, now: now)
        drawStage(mood)
        let inner = bounds.insetBy(dx: 11, dy: 0)
        write(agent.name, rounded(11.5, .semibold), NSColor(white: 1, alpha: 0.6), CGRect(x: inner.minX, y: Self.words, width: inner.width, height: 15), .center)
        write(Words.short(status, now: now), rounded(15, .bold), mood.color, CGRect(x: inner.minX, y: Self.words + 14, width: inner.width, height: 20), .center, shrinks: true)
        let waiting = mood == .working ? status.waitingCount : 0
        if hasTitle, waiting > 0 {
            write(waiting == 1 ? "1 chat waits for you" : "\(waiting) chats wait for you", rounded(11, .semibold), Mood.waiting.color, CGRect(x: inner.minX, y: Self.words + 35, width: inner.width, height: 15), .center)
        } else if !title.isEmpty { write(title, .systemFont(ofSize: 11), NSColor(white: 1, alpha: 0.55), CGRect(x: inner.minX, y: Self.words + 35, width: inner.width, height: 15), .center) }
        guard limitCount > 0 else { return }
        let top = height - 3 - limitHeight * CGFloat(limitCount)
        if limits.isEmpty { write("No limits known", rounded(10.5, .medium), NSColor(white: 1, alpha: 0.3), CGRect(x: inner.minX, y: top + limitHeight * CGFloat(limitCount) / 2 - 9, width: inner.width, height: 14), .center) }
        for (i, limit) in limits.enumerated() { drawLimit(limit, CGRect(x: inner.minX, y: top + limitHeight * CGFloat(i), width: inner.width, height: limitHeight)) }
    }

    /// Light in the color of the mood falls on the creature and on the floor.
    private func drawStage(_ mood: Mood) {
        let outline = NSBezierPath(roundedRect: bounds, xRadius: 15, yRadius: 15)
        NSColor(white: 1, alpha: isChosen ? 0.14 : isHovered ? 0.11 : 0.07).setFill()
        outline.fill()
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        let isBright = [.working, .waiting, .cheering, .dizzy].contains(mood), light = isBright ? mood.color : .white
        let middle = CGPoint(x: bounds.midX, y: picture.midY + 6)
        NSGradient(colors: [light.withAlphaComponent(isBright ? 0.38 : 0.1), light.withAlphaComponent(isBright ? 0.1 : 0.03), light.withAlphaComponent(0)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)?
            .draw(fromCenter: middle, radius: 0, toCenter: middle, radius: 78, options: [])
        light.withAlphaComponent(isBright ? 0.22 : 0.1).setFill()
        NSBezierPath(ovalIn: CGRect(x: bounds.midX - 31, y: picture.maxY - 7, width: 62, height: 9)).fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawLimit(_ limit: Limit, _ area: CGRect) {
        let share = preferences.countsUsed ? 1 - limit.left : limit.left
        let color = limit.left < 0.15 ? NSColor(red: 1, green: 0.5, blue: 0.42, alpha: 1) : NSColor(white: 1, alpha: 0.78)
        write(limit.name, rounded(10.5, .medium), NSColor(white: 1, alpha: 0.45), CGRect(x: area.minX, y: area.minY, width: 50, height: 14))
        write(Words.share(limit, used: preferences.countsUsed), rounded(10.5, .semibold), color, CGRect(x: area.maxX - 80, y: area.minY, width: 80, height: 14), .right)
        let bar = CGRect(x: area.minX, y: area.minY + 14.5, width: area.width, height: 3.5)
        NSColor(white: 1, alpha: 0.13).setFill()
        NSBezierPath(roundedRect: bar, xRadius: 1.75, yRadius: 1.75).fill()
        if share > 0.004 {
            color.setFill()
            NSBezierPath(roundedRect: CGRect(x: bar.minX, y: bar.minY, width: max(3.5, bar.width * min(1, share)), height: bar.height), xRadius: 1.75, yRadius: 1.75).fill()
        }
        if preferences.detail == .full { write(Words.resetsShort(limit, now: now), rounded(9.5, .medium), NSColor(white: 1, alpha: 0.38), CGRect(x: area.minX, y: area.minY + 19, width: area.width, height: 12)) }
    }
}

/// The last chats, and when the limits start over.
@MainActor
final class MoreView: NSView {
    struct Line: Equatable {
        var label: String?
        var text: String
        var detail: String
        /// Chats have a dot in the color of what they are up to.
        var color: NSColor?
    }

    var lines: [Line] = [] { didSet { if lines != oldValue { needsDisplay = true; setAccessibilityLabel(lines.map { [$0.label ?? "", $0.text, $0.detail].joined(separator: " ") }.joined(separator: ", ")) } } }
    var height: CGFloat { CGFloat(lines.count) * 20 + 14 }

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 1, alpha: 0.07).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 15, yRadius: 15).fill()
        let right = bounds.width - 13
        for (i, line) in lines.enumerated() {
            let y = 7 + CGFloat(i) * 20
            var x: CGFloat = 13
            if let color = line.color {
                color.setFill()
                NSBezierPath(ovalIn: CGRect(x: x, y: y + 7, width: 6, height: 6)).fill()
                x += 15
            }
            if let label = line.label {
                write(label, rounded(11, .semibold), NSColor(white: 1, alpha: 0.6), CGRect(x: x, y: y + 2.5, width: 48, height: 15))
                x += line.color == nil ? 40 : 50
            }
            let detail = min(150, textWidth(line.detail, rounded(10.5, .medium)) + 2)
            write(line.text, .systemFont(ofSize: 11.5), NSColor(white: 1, alpha: line.color == nil ? 0.5 : 0.8), CGRect(x: x, y: y + 2.5, width: right - x - detail - 10, height: 15))
            write(line.detail, rounded(10.5, .medium), line.color?.withAlphaComponent(0.8) ?? NSColor(white: 1, alpha: 0.4), CGRect(x: right - detail, y: y + 3, width: detail, height: 15), .right)
        }
    }
}

// MARK: Words

@MainActor
private func textWidth(_ text: String, _ font: NSFont) -> CGFloat { NSAttributedString(string: text, attributes: [.font: font]).size().width.rounded(.up) }

@MainActor
private func write(_ text: String, _ font: NSFont, _ color: NSColor, _ area: CGRect, _ alignment: NSTextAlignment = .left, shrinks: Bool = false) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineBreakMode = .byTruncatingTail
    paragraph.alignment = alignment
    var font = font, area = area
    let width = shrinks ? textWidth(text, font) : 0
    if width > area.width {
        let smaller = NSFont(descriptor: font.fontDescriptor, size: max(11, font.pointSize * area.width / width * 0.99)) ?? font
        area.origin.y += (font.pointSize - smaller.pointSize) / 2
        font = smaller
    }
    NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]).draw(with: area, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
}
