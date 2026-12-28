import Foundation
import Network
import os

/// Watches the network path and calls `onReconnect` each time it goes from not reachable to reachable.
/// The first report only sets the starting point, because launch and foreground already sync.
nonisolated final class Connectivity: Sendable {
    /// The app's one monitor: the app starts it at launch, and sign-in reads it.
    static let shared = Connectivity()

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "FitLog.connectivity")
    /// Whether the last path report was reachable; nil before the first report.
    private let lastSatisfied = OSAllocatedUnfairLock<Bool?>(initialState: nil)

    /// True when the last path report was reachable. Also true before the first report, so a sign-in
    /// right at launch isn't refused before the monitor has looked. Safe from any thread.
    var isSatisfied: Bool { lastSatisfied.withLock { $0 ?? true } }

    func start(onReconnect: @escaping @Sendable () -> Void) {
        monitor.pathUpdateHandler = { [lastSatisfied] path in
            let satisfied = path.status == .satisfied
            let before = lastSatisfied.withLock { state -> Bool? in
                let old = state
                state = satisfied
                return old
            }
            if satisfied && before == false { onReconnect() }
        }
        monitor.start(queue: queue)
    }
}
