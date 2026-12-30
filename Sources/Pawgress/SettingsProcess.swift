import AppKit

/// The app's side of the settings: starts them, and hears what they change.
@MainActor
final class SettingsProcess {
    static let argument = "--settings", welcome = "--welcome"
    static let changed = Notification.Name("io.github.leolty.pawgress.changed")
    static let quit = Notification.Name("io.github.leolty.pawgress.quit")

    private var process: Process?

    func show(welcome: Bool = false) {
        if let process, process.isRunning {
            NSRunningApplication(processIdentifier: process.processIdentifier)?.activate()
            return
        }
        guard let app = Bundle.main.executableURL else { return }
        let process = Process()
        process.executableURL = app
        process.arguments = [Self.argument] + (welcome ? [Self.welcome] : [])
        do { try process.run() } catch { return NSSound.beep() }
        self.process = process
    }

    func close() { if let process, process.isRunning { process.terminate() } }
}

/// The settings' side: one window, and the end when it closes.
@MainActor
final class SettingsDelegate: NSObject, NSApplicationDelegate {
    private let store = Store()
    private lazy var window = SettingsWindow(store)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = mainMenu()
        store.changed = { _ in DistributedNotificationCenter.default().postNotificationName(SettingsProcess.changed, object: nil, userInfo: nil, deliverImmediately: true) }
        window.quit = { [weak self] in self?.quitAll() }
        window.show()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Nobody sees this menu, but the shortcuts in the window come from it.
    private func mainMenu() -> NSMenu {
        let main = NSMenu(), menu = NSMenu()
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        menu.addItem(withTitle: "Quit Pawgress", action: #selector(quitAll), keyEquivalent: "q").target = self
        main.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = menu
        return main
    }

    @objc private func quitAll() {
        DistributedNotificationCenter.default().postNotificationName(SettingsProcess.quit, object: nil, userInfo: nil, deliverImmediately: true)
        NSApp.terminate(nil)
    }
}
