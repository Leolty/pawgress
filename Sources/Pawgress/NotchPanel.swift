import AppKit
import PawgressArt

/// A see-through window at the top of the screen. It always has room for the open panel, and lets clicks through wherever there is nothing.
final class NotchPanel: NSPanel {
    let view: NotchView
    private let hasNotch: Bool
    private let middle: CGFloat

    init(screen: NSScreen, preferences: Preferences) {
        let frame = screen.frame
        hasNotch = screen.safeAreaInsets.top > 0
        var notch = CGSize(width: 0, height: max(22, frame.maxY - screen.visibleFrame.maxY - 1))
        if hasNotch, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            notch = CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
            middle = (left.maxX + right.minX) / 2
        } else {
            middle = frame.midX
        }
        view = NotchView(notch: notch, preferences: preferences)
        view.setScale(screen.backingScaleFactor)
        super.init(contentRect: CGRect(x: 0, y: frame.maxY - view.frame.height, width: view.frame.width, height: view.frame.height),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = view
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        allowsToolTipsWhenApplicationIsInactive = true
        animationBehavior = .none
        apply(preferences)
    }

    func apply(_ preferences: Preferences) {
        view.setPreferences(preferences)
        // Without a notch, the creatures stand in the middle of the menu bar.
        let shift = hasNotch ? 0 : (NotchView.wing(preferences.pets(on: .left).count) - NotchView.wing(preferences.pets(on: .right).count)) / 2
        setFrameOrigin(CGPoint(x: middle + shift - frame.width / 2, y: frame.minY))
        // Beside a notch, full-screen apps leave the space empty. On other screens, the creatures would be in their way.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, hasNotch && preferences.showsInFullScreen ? .fullScreenAuxiliary : .fullScreenNone]
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// Whether a point of the screen is over the black area.
    func contains(_ point: CGPoint) -> Bool {
        let area = view.body.offsetBy(dx: frame.minX, dy: frame.minY)
        // The pointer stops at the last row of the screen, which is just outside.
        return CGRect(x: area.minX, y: area.minY, width: area.width, height: area.height + 1).contains(point)
    }
}
