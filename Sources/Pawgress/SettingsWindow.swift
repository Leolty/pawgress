import AppKit
import PawgressArt
import PawgressCore
import ServiceManagement
import SwiftUI

@MainActor
final class SettingsWindow {
    private let store: Store
    private var window: NSWindow?
    var quit: () -> Void = {}

    init(_ store: Store) { self.store = store }

    func show() {
        if window == nil {
            let new = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 580, height: 720), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            new.title = "Pawgress"
            new.titlebarAppearsTransparent = true
            new.isReleasedWhenClosed = false
            new.contentMinSize = CGSize(width: 580, height: 420)
            new.contentMaxSize = CGSize(width: 580, height: 1400)
            new.contentView = NSHostingView(rootView: SettingsView(store: store, login: Login(), quit: { [weak self] in self?.quit() }))
            new.setContentSize(CGSize(width: 580, height: min(720, (NSScreen.main?.visibleFrame.height ?? 800) - 60)))
            new.center()
            window = new
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Whether the app opens at login. macOS keeps this, and people can also change it in System Settings.
@MainActor
final class Login: ObservableObject {
    @Published var problem: String?

    var isOn: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
            objectWillChange.send()
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store
    @ObservedObject var login: Login
    var quit: () -> Void

    private static let sounds = ((try? FileManager.default.contentsOfDirectory(atPath: "/System/Library/Sounds")) ?? []).filter { $0.hasSuffix(".aiff") }.map { String($0.dropLast(5)) }.sorted()

    var body: some View {
        VStack(spacing: 0) {
            NotchPreview(preferences: store.preferences)
                .frame(height: 104)
            Form {
                if CommandLine.arguments.contains(SettingsProcess.welcome) {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Your creatures are at the top of the screen").font(.headline)
                            Text("They already know what your agents are doing, there is nothing to set up. Point at them for more. To come back to this window, open Pawgress again or click the gear in the panel.").foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section {
                    ForEach(store.preferences.pets, id: \.agent) { pet in
                        PetRow(preferences: $store.preferences, agent: pet.agent)
                    }
                } header: {
                    HStack {
                        Text("Creatures")
                        Spacer()
                        Menu("Same Style for All") {
                            ForEach(Style.allCases, id: \.self) { style in
                                Button(style.name) { for agent in Agent.allCases { store.preferences[agent].style = style } }
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
                Section("Beside the Notch") {
                    Toggle("Time since an agent finished", isOn: $store.preferences.showsAge)
                    Toggle("Number of chats, when several are working", isOn: $store.preferences.showsCount)
                    Picker("Movement", selection: $store.preferences.motion) {
                        Text("Lively").tag(Preferences.Motion.lively)
                        Text("Calm").tag(Preferences.Motion.calm)
                        Text("None").tag(Preferences.Motion.still)
                    }
                    Text(motionNote).font(.callout).foregroundStyle(.secondary)
                    Toggle("Stay visible over full-screen apps", isOn: $store.preferences.showsInFullScreen)
                }
                Section("When You Point at It") {
                    Picker("Detail", selection: $store.preferences.detail) {
                        Text("Compact").tag(Preferences.Detail.compact)
                        Text("Standard").tag(Preferences.Detail.standard)
                        Text("Everything").tag(Preferences.Detail.full)
                    }
                    .pickerStyle(.segmented)
                    Text(detailNote).font(.callout).foregroundStyle(.secondary)
                    Toggle("Names of chats", isOn: $store.preferences.showsTitles)
                    Toggle("Usage limits", isOn: $store.preferences.showsLimits)
                    if store.preferences.showsLimits {
                        Picker("Show limits as", selection: $store.preferences.countsUsed) {
                            Text("What is left").tag(false)
                            Text("What is used").tag(true)
                        }
                        Toggle("Keep limits up to date", isOn: $store.preferences.asksForLimits)
                        Text("Now and then, Pawgress asks Claude Code, Codex and Antigravity for the numbers. That starts no chat and uses none of your limits.").font(.callout).foregroundStyle(.secondary)
                    }
                    Picker("Open", selection: $store.preferences.openDelay) {
                        Text("Right away").tag(0.12)
                        Text("After a moment").tag(0.35)
                        Text("After a second").tag(1.0)
                    }
                }
                Section("Sounds") {
                    sound("When an agent finishes", $store.preferences.doneSound)
                    sound("When an agent waits for you", $store.preferences.waitingSound)
                }
                Section("App") {
                    Toggle("Open at login", isOn: $login.isOn)
                    if let problem = login.problem { Text(problem).font(.callout).foregroundStyle(.red) }
                    HStack {
                        Text("Pawgress \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")").foregroundStyle(.secondary)
                        Spacer()
                        Button("Reset Settings") { store.preferences = Preferences() }
                        Button("Quit", action: quit)
                    }
                }
            }
            .formStyle(.grouped)
        }
        .ignoresSafeArea()
    }

    private var motionNote: String {
        switch store.preferences.motion {
        case .lively: "Everybody moves, and whoever works moves the most."
        case .calm: "Only creatures that work or wait for you keep moving."
        case .still: "Nobody moves. A blue dot shows who is working."
        }
    }

    private var detailNote: String {
        switch store.preferences.detail {
        case .compact: "Only what each agent is doing."
        case .standard: "Also the name of the chat, the limits and when they reset. Click a creature for its last chats and the exact times."
        case .full: "The last chats and limits of every agent, all at once."
        }
    }

    private func sound(_ title: String, _ choice: Binding<String>) -> some View {
        Picker(title, selection: Binding(get: { choice.wrappedValue }, set: { name in
            choice.wrappedValue = name
            if !name.isEmpty { NSSound(named: name)?.play() }
        })) {
            Text("None").tag("")
            Divider()
            ForEach(Self.sounds, id: \.self) { Text($0).tag($0) }
        }
    }
}

/// One creature: where it stands, and all its styles to choose from.
private struct PetRow: View {
    @Binding var preferences: Preferences
    let agent: Agent

    private var isLast: Bool { preferences.visible.map(\.agent) == [agent] }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(agent.name).font(.headline)
                Spacer()
                step("chevron.up", -1, "Move \(agent.name) to the left")
                step("chevron.down", 1, "Move \(agent.name) to the right")
                Picker("Place of \(agent.name)", selection: $preferences[agent].side) {
                    Text("Left").tag(Preferences.Side.left)
                    Text("Right").tag(Preferences.Side.right)
                    if !isLast { Text("Hidden").tag(Preferences.Side.hidden) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .help(isLast ? "One creature always stays" : "Which side of the notch it stands on")
            }
            if preferences[agent].side != .hidden {
                HStack(spacing: 6) {
                    ForEach(Style.allCases, id: \.self) { style in choice(style) }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func step(_ symbol: String, _ distance: Int, _ label: String) -> some View {
        let at = preferences.pets.firstIndex { $0.agent == agent } ?? 0
        return Button { preferences.move(agent, by: distance) } label: { Image(systemName: symbol) }
            .buttonStyle(.borderless)
            .disabled(!preferences.pets.indices.contains(at + distance))
            .help(label)
            .accessibilityLabel(label)
    }

    private func choice(_ style: Style) -> some View {
        let isChosen = preferences[agent].style == style
        return Button { preferences[agent].style = style } label: {
            VStack(spacing: 3) {
                if let image = Sheet.samples[agent]?[style] {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit).frame(height: 56)
                }
                Text(style.name).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(isChosen ? 1 : 0.6)).lineLimit(1)
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(Color(white: 0.07), in: RoundedRectangle(cornerRadius: 11))
            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(isChosen ? Color.accentColor : .clear, lineWidth: 2.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(agent.name) in \(style.name)")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// The top of a make-believe screen, with the creatures as they are set up.
private struct NotchPreview: NSViewRepresentable {
    var preferences: Preferences

    final class Desk: NSView {
        let notch: NotchView
        private let sky = CAGradientLayer()

        init(_ preferences: Preferences) {
            let size = CGSize(width: 150, height: 32)
            notch = NotchView(notch: size, preferences: preferences, height: size.height)
            super.init(frame: .zero)
            wantsLayer = true
            sky.colors = [CGColor(red: 0.98, green: 0.76, blue: 0.6, alpha: 1), CGColor(red: 0.74, green: 0.72, blue: 0.95, alpha: 1)]
            sky.startPoint = CGPoint(x: 0, y: 0)
            sky.endPoint = CGPoint(x: 1, y: 1)
            layer!.addSublayer(sky)
            addSubview(notch)
        }

        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            sky.frame = bounds
            notch.setFrameOrigin(CGPoint(x: (bounds.width - notch.frame.width) / 2, y: bounds.height - 28 - notch.frame.height))
        }
    }

    func makeNSView(context: Context) -> Desk { Desk(preferences) }

    func updateNSView(_ desk: Desk, context: Context) {
        desk.notch.setPreferences(preferences)
        let now = Date(), states: [Chat.State] = [.working(since: now - 60), .ended(at: now - 250, failed: false), .ended(at: now - 4000, failed: false)]
        var statuses: [Agent: AgentStatus] = [:]
        for (pet, state) in zip(preferences.visible, states) { statuses[pet.agent] = AgentStatus(chats: [Chat(id: "", title: "", state: state)]) }
        desk.notch.show(statuses, now: now)
    }
}
