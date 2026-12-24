import Foundation

/// Hands results of background work to the main queue, and lets quitting run the ones still
/// waiting there: once the app is terminating, the main queue does not get to them any more.
final class MainQueueHandoff: @unchecked Sendable {
    private let lock = NSLock()
    private var waiting: [() -> Void] = []

    /// Runs `work` on the main queue, in the order of the calls. Callable from any thread.
    func send(_ work: @escaping () -> Void) {
        lock.lock()
        waiting.append(work)
        lock.unlock()
        DispatchQueue.main.async { self.runWaiting() }
    }

    /// Main queue only: runs what has been sent and has not run yet.
    func runWaiting() {
        lock.lock()
        let work = waiting
        waiting = []
        lock.unlock()
        for item in work {
            item()
        }
    }
}
