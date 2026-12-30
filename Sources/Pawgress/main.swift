import AppKit

// The settings run as a second, short-lived copy of the app. They need several times the memory of everything else, and this way it is free again when their window closes.
let app = NSApplication.shared
let delegate: any NSApplicationDelegate = MainActor.assumeIsolated {
    if CommandLine.arguments.contains(SettingsProcess.argument) { return SettingsDelegate() }
    return AppDelegate()
}
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
