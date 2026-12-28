import Foundation
import Network
import os

/// Watches the network path and calls `onReconnect` each time it goes from not reachable to reachable.
/// The first report only sets the starting point, because launch and foreground already sync.
nonisolated final class Connectivity: Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "FitLog.connectivity")
    private let wasSatisfied = OSAllocatedUnfairLock<Bool?>(initialState: nil)

    func start(onReconnect: @escaping @Sendable () -> Void) {
        monitor.pathUpdateHandler = { [wasSatisfied] path in
            let satisfied = path.status == .satisfied
            let before = wasSatisfied.withLock { state -> Bool? in
                let old = state
                state = satisfied
                return old
            }
            if satisfied && before == false { onReconnect() }
        }
        monitor.start(queue: queue)
    }
}
