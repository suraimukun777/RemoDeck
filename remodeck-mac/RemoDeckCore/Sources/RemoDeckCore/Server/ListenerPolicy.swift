import Foundation

/// Network-free mirror of `NWListener.State`, so the restart decision is testable in Core.
public enum NWListenerStateLike: Equatable {
    public enum Failure: Equatable { case addressInUse, other(String) }
    case setup
    case waiting(Failure)
    case ready
    case failed(Failure)
    case cancelled
}

public enum ListenerAction: Equatable {
    case none
    case restart(after: TimeInterval)
    case fallbackToAnyPort
}

/// What the WebSocket server does when its listener changes state (PROTOCOL.md §2: port 8765, else any port).
public enum ListenerPolicy {
    public static let defaultPort: UInt16 = 8765
    public static let maxBackoff: TimeInterval = 30

    /// - Parameters:
    ///   - port: the port that was requested (nil = system-chosen).
    ///   - consecutiveFailures: restarts since the listener was last `.ready` (0 for the first failure).
    public static func nextAction(after state: NWListenerStateLike, port: UInt16?,
                                  consecutiveFailures: Int = 0) -> ListenerAction {
        switch state {
        case .setup, .ready, .cancelled:
            return .none
        case .waiting(let f), .failed(let f):
            if f == .addressInUse, port == defaultPort { return .fallbackToAnyPort }
            let exp = min(max(consecutiveFailures, 0), 5)
            return .restart(after: min(pow(2, Double(exp)), maxBackoff))
        }
    }
}
