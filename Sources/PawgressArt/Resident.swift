import AppKit
import PawgressCore

/// One creature at the notch, with the time below it.
@MainActor
final class Resident {
    let pet: Preferences.Pet
    let layer = CALayer()
    private(set) var status = AgentStatus()
    private(set) var mood: Mood?

    private let picture = CALayer()
    private let age = CATextLayer()
    private let badge = CATextLayer()
    private let small: CGImage?
    private var preferences: Preferences
    private var motion = Preferences.Motion.lively
    private var isOpen = false
    private var slot = CGRect.zero
    /// The height of the time below a creature, in points.
    private static let step: CGFloat = 5.5

    init(_ pet: Preferences.Pet, _ preferences: Preferences) {
        self.pet = pet
        self.preferences = preferences
        layer.zPosition = 1 // In front of its card.
        small = Sheet.image(pet, large: false)
        picture.contents = small
        picture.contentsRect = Sheet.part(Sheet.sleep.pictures[0])
        picture.minificationFilter = .linear
        picture.magnificationFilter = pet.style == .pixel ? .nearest : .linear
        age.alignmentMode = .center
        badge.alignmentMode = .center
        badge.cornerRadius = 5
        badge.isHidden = true
        for part in [picture, age, badge] { layer.addSublayer(part) }
    }

    func setScale(_ scale: CGFloat) { for text in [age, badge] { text.contentsScale = scale } }

    func setMotion(_ motion: Preferences.Motion) {
        guard motion != self.motion else { return }
        self.motion = motion
        pose(from: nil)
        mark()
    }

    func show(_ status: AgentStatus, now: Date) {
        let old = mood, mood = Mood(status.leading, now: now), news = status.news(since: self.status, now: now)
        self.status = status
        self.mood = mood
        if mood != old { pose(from: old) } else if mood == .working, news == .finished, motion != .still {
            // One of several is done. It jumps for joy, and goes back to work.
            play(Sheet.jump, "jump", after: 0, times: 1)
        }

        if case .ended(let at, _) = status.leading?.state, preferences.showsAge {
            set(age, NSAttributedString(string: shortAge(now.timeIntervalSince(at)), attributes: [.font: rounded(8.5, .bold), .foregroundColor: mood.color]))
        } else {
            set(age, nil)
        }
        mark()
    }

    /// A small sign for what the picture alone does not say.
    private func mark() {
        let count = status.workingCount, alsoWaits = mood == .working && status.waitingCount > 0
        let sign: String? = switch mood {
        case .working where alsoWaits: "!"
        case .working where preferences.showsCount && count > 1: count > 9 ? "+" : "\(count)"
        case .working where motion == .still: ""
        default: nil
        }
        badge.isHidden = sign == nil || (isOpen && !alsoWaits)
        guard let sign else { return }
        badge.backgroundColor = (alsoWaits ? .waiting : mood ?? .faded).color.cgColor
        set(badge, NSAttributedString(string: sign, attributes: [.font: rounded(8, .black), .foregroundColor: NSColor(white: 0, alpha: 0.85)]))
        place()
    }

    private func set(_ layer: CATextLayer, _ text: NSAttributedString?) {
        if layer.string as? NSAttributedString != text { layer.string = text }
    }

    /// The window server plays these on its own, so the app can sleep while a creature moves.
    private func pose(from old: Mood?) {
        picture.removeAllAnimations()
        age.removeAllAnimations()
        guard let mood else { return }
        picture.opacity = mood == .faded ? 0.5 : 1
        let clip = switch mood {
        case .working: Sheet.work
        case .waiting: Sheet.wait
        case .cheering: Sheet.done
        case .resting: Sheet.rest
        case .asleep, .faded: Sheet.sleep
        case .dizzy: Sheet.stopped
        }
        picture.contentsRect = Sheet.part(clip.pictures[0])
        guard motion != .still else { return }
        let jumps = old == .working && mood == .cheering
        if jumps {
            play(Sheet.jump, "jump", after: 0, times: 1)
            if !isOpen { stepUp(after: Sheet.jump.seconds) }
        }
        // Only who works or waits is always on the move. The others breathe if they may, and stand still once they have faded.
        let isBusy = mood == .working || mood == .waiting
        guard isBusy || (motion == .lively && mood != .faded) else { return }
        play(motion == .calm ? clip.calmer : clip, "loop", after: jumps ? Sheet.jump.seconds : 0, times: .infinity)
    }

    private func play(_ clip: Sheet.Clip, _ key: String, after delay: Double, times: Float) {
        let animation = CAKeyframeAnimation(keyPath: "contentsRect"), count = clip.pictures.count
        animation.calculationMode = .discrete
        animation.values = clip.pictures.map { NSValue(rect: Sheet.part($0)) }
        animation.keyTimes = (0...count).map { NSNumber(value: Double($0) / Double(count)) }
        animation.duration = clip.seconds
        animation.repeatCount = times
        if delay > 0 { animation.beginTime = picture.convertTime(CACurrentMediaTime(), from: nil) + delay }
        let rate = Float(Double(count) / clip.seconds)
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: rate, maximum: rate * 2, preferred: rate)
        animation.isRemovedOnCompletion = times != .infinity
        picture.add(animation, forKey: key)
    }

    /// It jumps for joy where it worked, and then makes room for the time.
    private func stepUp(after seconds: Double) {
        guard preferences.showsAge else { return }
        let step = CAKeyframeAnimation(keyPath: "position.y")
        step.values = [-Self.step, -Self.step, 0]
        step.keyTimes = [0, 0.88, 1]
        step.duration = seconds
        step.isAdditive = true
        picture.add(step, forKey: "step")
        let appear = CAKeyframeAnimation(keyPath: "opacity")
        appear.values = [0, 0, 1]
        appear.keyTimes = [0, 0.88, 1]
        appear.duration = seconds
        age.add(appear, forKey: "step")
    }

    /// Stops everything while nobody can see it.
    func setAsleep(_ asleep: Bool) { if asleep { picture.removeAllAnimations() } else { pose(from: nil) } }

    // MARK: Places

    func layOut(closed slot: CGRect) {
        self.slot = slot
        isOpen = false
        picture.contents = small
        mark()
        place()
    }

    /// The panel has room for a larger picture. It is only kept while the panel is open.
    func layOut(open area: CGRect) {
        slot = area
        if !isOpen || picture.contents == nil { picture.contents = Sheet.image(pet, large: true) ?? small }
        isOpen = true
        mark()
        for part in [picture, age] { part.removeAnimation(forKey: "step") }
        place()
    }

    private func place() {
        layer.frame = slot
        age.opacity = isOpen ? 0 : 1
        if isOpen {
            picture.frame = CGRect(origin: .zero, size: slot.size)
            badge.frame = CGRect(x: slot.width, y: slot.height - 16, width: 10, height: 10)
            return
        }
        // Lower menu bars get smaller creatures. Everything sits on whole dots, so that nothing gets blurred.
        let factor = min(1, (slot.height - 1) / Sheet.size.height)
        let size = CGSize(width: Sheet.size.width * factor, height: Sheet.size.height * factor)
        // The time needs some room below a creature that does not work.
        let step = age.string == nil ? 0 : Self.step
        picture.frame = CGRect(x: ((slot.width - size.width)).rounded() / 2, y: ((slot.height - size.height) * 2).rounded(.down) / 2 + step, width: size.width, height: size.height)
        age.frame = CGRect(x: slot.width / 2 - 20, y: -2, width: 40, height: 11.5)
        badge.frame = CGRect(x: slot.width - 9, y: slot.height - 12, width: 10, height: 10)
    }
}

extension Mood {
    var color: NSColor {
        switch self {
        case .working: NSColor(red: 0.56, green: 0.78, blue: 1, alpha: 1)
        case .cheering: NSColor(red: 0.5, green: 0.89, blue: 0.69, alpha: 1)
        case .waiting: NSColor(red: 1, green: 0.83, blue: 0.36, alpha: 1)
        case .dizzy: NSColor(red: 1, green: 0.62, blue: 0.5, alpha: 1)
        case .resting: NSColor(white: 1, alpha: 0.9)
        case .asleep: NSColor(white: 1, alpha: 0.7)
        case .faded: NSColor(white: 1, alpha: 0.55)
        }
    }
}

func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
    let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
    return font.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? font
}
