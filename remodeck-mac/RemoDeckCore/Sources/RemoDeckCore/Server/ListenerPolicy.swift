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

    /// §2 liveness: TCP keepalive on every accepted connection. A silent peer is dropped after
    /// idle + interval × count = 5 + 2 × 3 = 11 s.
    public static let keepaliveIdle = 5
    public static let keepaliveInterval = 2
    public static let keepaliveCount = 3

    /// After wake: only a listener that is not `.ready` (or does not exist) is restarted. NWListener's
    /// cancel is asynchronous, so restarting a healthy one makes the new bind on 8765 fail with
    /// EADDRINUSE and fall back to a random port, invalidating QR codes and cached endpoints.
    public static func shouldRestartOnWake(_ state: NWListenerStateLike?) -> Bool {
        state != .ready
    }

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
