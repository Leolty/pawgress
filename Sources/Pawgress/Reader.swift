import Foundation
import PawgressCore

/// Runs the watcher every two seconds, and asks for the limits now and then, all away from the main thread.
final class Reader: @unchecked Sendable {
    private let queue = DispatchQueue(label: "reader", qos: .utility)
    private let watcher = Watcher()
    private let asking = DispatchQueue(label: "asking", qos: .utility, attributes: .concurrent)
    private var rhythm = Rhythm()
    private var running: Set<Agent> = []
    private var asked: [Agent] = []
    private var isLooking = false
    private var timer: DispatchSourceTimer?
    private var report: @MainActor ([Agent: AgentStatus]) -> Void = { _ in }
    private var isPaused = false

    func start(_ report: @escaping @MainActor ([Agent: AgentStatus]) -> Void) {
        self.report = report
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 2, leeway: .milliseconds(300))
        timer.setEventHandler { [weak self] in self?.read() }
        timer.resume()
        self.timer = timer
    }

    /// Looks at everything again, also at what seems to be unchanged.
    func refresh(_ done: @escaping @MainActor () -> Void) {
        queue.async {
            self.watcher.forget()
            let group = DispatchGroup()
            self.read(.pressed, group)
            group.notify(queue: .main) { MainActor.assumeIsolated { done() } }
        }
    }

    /// Who may be asked for its limits, and whether somebody is looking at them right now.
    func set(asked: [Agent]? = nil, isLooking: Bool? = nil) {
        queue.async {
            if let asked { self.asked = asked }
            if let isLooking { self.isLooking = isLooking }
            if isLooking == true { self.read() }
        }
    }

    private func read(_ reason: Rhythm.Reason? = nil, _ group: DispatchGroup? = nil) {
        let now = Date(), statuses = autoreleasepool { watcher.read(now: now) }, report = report
        DispatchQueue.main.async { MainActor.assumeIsolated { report(statuses) } }
        for agent in asked where !running.contains(agent) && rhythm.isDue(agent, statuses[agent] ?? AgentStatus(), reason ?? (isLooking ? .looking : .background), now: now) {
            running.insert(agent)
            group?.enter()
            asking.async {
                let limits = Asker().ask(agent)
                self.queue.async {
                    self.running.remove(agent)
                    self.rhythm.note(agent, answered: limits != nil, now: Date())
                    if let limits { self.watcher.note(limits, for: agent) }
                    self.read()
                    group?.leave()
                }
            }
        }
    }

    func pause() {
        guard !isPaused else { return }
        isPaused = true
        timer?.suspend()
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        timer?.resume()
    }
}
