import AppKit
import PawgressCore

/// The creatures beside the notch, and the panel that it grows into.
@MainActor
public final class NotchView: NSView {
    /// The notch in the coordinates of the view. On a screen without one, this has no width.
    public private(set) var notch: CGRect
    public private(set) var isOpen = false
    public private(set) var isPinned = false
    public var refresh: () -> Void = {}
    public var openSettings: () -> Void = {}

    private var preferences: Preferences
    private var residents: [Resident] = []
    private var statuses: [Agent: AgentStatus] = [:]
    private var shown: (checked: Date?, isChecking: Bool, now: Date) = (nil, false, Date())
    private let shape = CAShapeLayer()
    private let panel: PanelView
    private var scale: CGFloat = 2
    private var isStill = false

    private static let margin: CGFloat = 6
    /// Room for the shadow of the open panel.
    private static let halo: CGFloat = 40
    private static let slot = Sheet.size.width + 1

    /// How far the creatures reach on one side of the notch.
    public static func wing(_ count: Int) -> CGFloat { count == 0 ? 0 : slot * CGFloat(count) + margin * 2 }

    /// The view always has room for the largest panel. Only the black part of it can be seen.
    public init(notch size: CGSize, preferences: Preferences, height: CGFloat = 660) {
        let frame = CGRect(x: 0, y: 0, width: max(PanelView.width(cards: Agent.allCases.count, notch: size), size.width + Self.wing(Agent.allCases.count) * 2) + Self.halo * 2, height: height)
        notch = CGRect(x: (frame.width - size.width) / 2, y: frame.height - size.height, width: size.width, height: size.height)
        self.preferences = preferences
        panel = PanelView(notch: size)
        super.init(frame: frame)
        wantsLayer = true
        layer!.addSublayer(shape)
        shape.fillColor = .black
        shape.strokeColor = CGColor(gray: 1, alpha: 0)
        shape.lineWidth = 1
        shape.shadowRadius = 16
        shape.shadowOffset = CGSize(width: 0, height: -6)
        shape.shadowOpacity = 0
        panel.isHidden = true
        panel.press = { [weak self] button in
            guard let self else { return }
            switch button {
            case .refresh: self.refresh()
            case .pin: self.setPinned(!self.isPinned)
            case .settings: self.openSettings()
            }
        }
        panel.resize = { [weak self] in
            guard let self else { return }
            self.move(0.18) { self.layOut() }
        }
        addSubview(panel)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        settle()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    // MARK: Changing

    public func setPreferences(_ preferences: Preferences) {
        guard preferences != self.preferences else { return }
        self.preferences = preferences
        settle()
    }

    /// Brings in the creatures that belong here.
    private func settle() {
        for resident in residents { resident.layer.removeFromSuperlayer() }
        residents = preferences.visible.map { Resident($0, preferences) }
        withoutAnimation {
            for resident in residents {
                layer!.addSublayer(resident.layer)
                resident.setScale(scale)
                resident.setMotion(isStill ? .still : preferences.motion)
                resident.show(statuses[resident.pet.agent] ?? AgentStatus(), now: shown.now)
            }
            if isOpen { fill() }
            layOut()
        }
    }

    public func show(_ statuses: [Agent: AgentStatus], checked: Date? = nil, isChecking: Bool = false, now: Date) {
        self.statuses = statuses
        shown = (checked, isChecking, now)
        withoutAnimation {
            for resident in residents { resident.show(statuses[resident.pet.agent] ?? AgentStatus(), now: now) }
            if isOpen { fill() }
            layOut()
        }
        setAccessibilityLabel(residents.map { "\($0.pet.agent.name) \(Words.state($0.status, now: now))" }.joined(separator: ", "))
    }

    private func fill() { panel.show(statuses, preferences, checkedAt: shown.checked, isChecking: shown.isChecking, now: shown.now) }

    public func setOpen(_ open: Bool) {
        guard open != isOpen else { return }
        isOpen = open
        if open {
            panel.forgetChosen()
            fill()
            panel.isHidden = false
        } else {
            setPinned(false)
        }
        move(open ? 0.32 : 0.24) { layOut() }
        // The words wait until there is room for them, and leave at once.
        panel.layer?.removeAnimation(forKey: "opacity")
        if open {
            let appear = CABasicAnimation(keyPath: "opacity")
            appear.fromValue = 0
            appear.beginTime = CACurrentMediaTime() + 0.14
            appear.duration = 0.16
            appear.fillMode = .backwards
            panel.layer?.add(appear, forKey: "opacity")
        } else {
            panel.isHidden = true
        }
    }

    /// Shows more about one agent, like a click on its card.
    public func choose(_ agent: Agent) { panel.choose(agent) }

    public func setPinned(_ pinned: Bool) {
        isPinned = pinned
        panel.setPinned(pinned)
    }

    public func setScale(_ scale: CGFloat) {
        self.scale = scale
        shape.contentsScale = scale
        for resident in residents { resident.setScale(scale) }
    }

    /// For people who asked their Mac for less motion.
    public func setStill(_ still: Bool) {
        isStill = still
        for resident in residents { resident.setMotion(still ? .still : preferences.motion) }
    }

    /// While the screen is off, nothing moves.
    public func setAsleep(_ asleep: Bool) { for resident in residents { resident.setAsleep(asleep) } }

    // MARK: Layout

    /// The black area.
    public var body: CGRect {
        if isOpen { return CGRect(x: notch.midX - panel.size.width / 2, y: bounds.maxY - panel.size.height, width: panel.size.width, height: panel.size.height) }
        let left = Self.wing(preferences.pets(on: .left).count), right = Self.wing(preferences.pets(on: .right).count)
        return CGRect(x: notch.minX - left, y: notch.minY, width: left + notch.width + right, height: notch.height)
    }

    private func layOut() {
        let body = body
        shape.path = Self.outline(body, radius: isOpen ? 26 : 10, shoulder: isOpen ? 10 : 0)
        shape.shadowPath = shape.path
        shape.shadowOpacity = isOpen ? 0.45 : 0
        shape.strokeColor = CGColor(gray: 1, alpha: isOpen ? 0.1 : 0)
        if isOpen {
            panel.frame = body
            panel.layOut()
            for resident in residents {
                guard let place = panel.place(for: resident.pet.agent) else { continue }
                resident.layOut(open: CGRect(x: body.minX + place.minX, y: body.maxY - place.maxY, width: place.width, height: place.height))
            }
        } else {
            for (side, edge) in [(Preferences.Side.left, body.minX), (.right, notch.maxX)] {
                for (i, resident) in residents.filter({ $0.pet.side == side }).enumerated() {
                    resident.layOut(closed: CGRect(x: edge + Self.margin + Self.slot * CGFloat(i), y: notch.minY, width: Self.slot, height: notch.height))
                }
            }
        }
    }

    private func move(_ duration: Double, _ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1))
        let old = shape.presentation()?.path ?? shape.path
        change()
        for key in ["path", "shadowPath"] {
            let grow = CABasicAnimation(keyPath: key)
            grow.fromValue = old
            shape.add(grow, forKey: key)
        }
        CATransaction.commit()
    }

    /// Round at the bottom, like the notch. The open panel also has shoulders, with which it flows out of the edge of the screen. It is not closed, so that no line shows up there.
    private static func outline(_ rect: CGRect, radius: CGFloat, shoulder: CGFloat) -> CGPath {
        let path = CGMutablePath(), k: CGFloat = 0.5523
        path.move(to: CGPoint(x: rect.minX - shoulder, y: rect.maxY))
        // Always the same curves, even without shoulders. Otherwise one outline could not turn into the other.
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.maxY - shoulder), control1: CGPoint(x: rect.minX - shoulder * (1 - k), y: rect.maxY), control2: CGPoint(x: rect.minX, y: rect.maxY - shoulder * (1 - k)))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY), control1: CGPoint(x: rect.minX, y: rect.minY + radius * (1 - k)), control2: CGPoint(x: rect.minX + radius * (1 - k), y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + radius), control1: CGPoint(x: rect.maxX - radius * (1 - k), y: rect.minY), control2: CGPoint(x: rect.maxX, y: rect.minY + radius * (1 - k)))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - shoulder))
        path.addCurve(to: CGPoint(x: rect.maxX + shoulder, y: rect.maxY), control1: CGPoint(x: rect.maxX, y: rect.maxY - shoulder * (1 - k)), control2: CGPoint(x: rect.maxX + shoulder * (1 - k), y: rect.maxY))
        return path
    }
}

@MainActor
private func withoutAnimation(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
}
