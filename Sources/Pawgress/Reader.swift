import Foundation
import PawgressCore

/// Runs the watcher every two seconds, away from the main thread.
final class Reader: @unchecked Sendable {
    private let queue = DispatchQueue(label: "reader", qos: .utility)
    private let watcher = Watcher()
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
            self.read()
            DispatchQueue.main.async { MainActor.assumeIsolated { done() } }
        }
    }

    private func read() {
        let statuses = autoreleasepool { watcher.read() }, report = report
        DispatchQueue.main.async { MainActor.assumeIsolated { report(statuses) } }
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
