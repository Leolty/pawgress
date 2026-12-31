import AppKit
import PawgressArt
import PawgressCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var preferences = Store.saved
    private let reader = Reader()
    private let settings = SettingsProcess()
    private var panel: NotchPanel?
    private var statuses: [Agent: AgentStatus]?
    private var shown = Date.distantPast
    private var checked: Date?
    private var isChecking = false
    private var isAsleep = false
    private var isMenuOpen = false
    private var pending: (open: Bool, work: DispatchWorkItem)?
    private var monitors: [Any] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        place()
        for (name, action) in [(SettingsProcess.changed, #selector(applyPreferences)), (SettingsProcess.quit, #selector(quit))] {
            DistributedNotificationCenter.default().addObserver(self, selector: action, name: name, object: nil, suspensionBehavior: .deliverImmediately)
        }
        let center = NotificationCenter.default, workspace = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(place), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        workspace.addObserver(self, selector: #selector(applyMotion), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(sleep), name: name, object: nil)
        }
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(wake), name: name, object: nil)
        }
        // Watching the pointer needs no permission, and costs nothing while it stands still.
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in MainActor.assumeIsolated { self?.pointerMoved() } } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .mouseExited]) { [weak self] event in
            MainActor.assumeIsolated { self?.pointerMoved() }
            return event
        } as Any)
        reader.set(asked: preferences.asked)
        reader.start { [weak self] in self?.receive($0) }
        // There is no window and no icon in the Dock, so somebody new has to be told where to look.
        if Store.isFirstLaunch() { settings.show(welcome: true) }
    }

    /// Opening the app again while it runs is a way to find the settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) { settings.close() }

    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func applyPreferences() {
        preferences = Store.saved
        panel?.apply(preferences)
        reader.set(asked: preferences.asked)
    }

    // MARK: Showing

    /// Puts the creatures beside the notch, or at the top of the main screen if there is none.
    @objc private func place() {
        panel?.close()
        panel = nil
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first else { return }
        let panel = NotchPanel(screen: screen, preferences: preferences)
        self.panel = panel
        panel.view.refresh = { [weak self] in self?.checkAgain() }
        panel.view.openSettings = { [weak self] in self?.openSettings() }
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Pawgress", action: #selector(NSApplication.terminate), keyEquivalent: "")
        panel.view.menu = menu
        applyMotion()
        refresh()
        if isAsleep { panel.view.setAsleep(true) } // Closing the lid can also change the screens.
        panel.orderFrontRegardless()
    }

    private func receive(_ new: [Agent: AgentStatus]) {
        let old = statuses
        checked = Date()
        statuses = new
        // The times only need another look now and then.
        if new != old || panel?.view.isOpen == true || Date().timeIntervalSince(shown) >= 10 { refresh() }
        if let old { play(old, new) }
    }

    private func refresh() {
        shown = Date()
        panel?.view.show(statuses ?? [:], checked: checked, isChecking: isChecking, now: shown)
    }

    private func checkAgain() {
        guard !isChecking else { return }
        isChecking = true
        refresh()
        let start = Date()
        reader.refresh { [weak self] in
            // It mostly takes a moment too short to see.
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, 0.7 - Date().timeIntervalSince(start))) {
                MainActor.assumeIsolated {
                    self?.isChecking = false
                    self?.refresh()
                }
            }
        }
    }

    /// Sounds are off unless somebody chose one.
    private func play(_ old: [Agent: AgentStatus], _ new: [Agent: AgentStatus]) {
        for agent in preferences.visible.map(\.agent) {
            let sound = switch new[agent]?.news(since: old[agent] ?? AgentStatus(), now: Date()) {
            case .waits: preferences.waitingSound
            case .finished: preferences.doneSound
            case nil: ""
            }
            if !sound.isEmpty { return _ = NSSound(named: sound)?.play() }
        }
    }

    @objc private func applyMotion() { panel?.view.setStill(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion) }

    @objc private func sleep() {
        guard !isAsleep else { return }
        isAsleep = true
        panel?.view.setAsleep(true)
        reader.pause()
    }

    @objc private func wake() {
        guard isAsleep else { return }
        isAsleep = false
        panel?.view.setAsleep(false)
        reader.resume()
    }

    // MARK: Hovering

    private func pointerMoved() {
        guard let panel, !isMenuOpen else { return }
        let isInside = panel.contains(NSEvent.mouseLocation)
        // Where there is nothing to see, clicks go through to what is below.
        panel.ignoresMouseEvents = !(panel.view.isOpen && isInside)
        if isInside == panel.view.isOpen || (panel.view.isOpen && panel.view.isPinned) {
            pending?.work.cancel()
            pending = nil
            return
        }
        guard pending?.open != isInside else { return }
        pending?.work.cancel()
        // A pointer that is only passing by should not open the panel.
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.pending = nil
                guard let panel = self?.panel, NSEvent.pressedMouseButtons == 0, panel.contains(NSEvent.mouseLocation) == isInside else { return }
                self?.setOpen(isInside)
            }
        }
        pending = (isInside, work)
        DispatchQueue.main.asyncAfter(deadline: .now() + (isInside ? preferences.openDelay : 0.2), execute: work)
    }

    private func setOpen(_ open: Bool) {
        if open { refresh() }
        panel?.view.setOpen(open)
        reader.set(isLooking: open)
        panel?.ignoresMouseEvents = !open
    }

    // MARK: Menus

    func menuWillOpen(_ menu: NSMenu) { isMenuOpen = true }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
        pointerMoved()
    }

    @objc private func openSettings() {
        setOpen(false)
        settings.show()
    }
}
