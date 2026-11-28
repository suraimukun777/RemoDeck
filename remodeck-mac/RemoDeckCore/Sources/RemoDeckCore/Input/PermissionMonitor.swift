import Foundation

/// Tracks a permission that can change while the app runs (Accessibility can be revoked in
/// System Settings at any time). The owner calls `poll()` every `interval` seconds; `onChange`
/// fires only when the value actually flips. `isGranted` is safe to read from any thread
/// (the server queue reads it for every input message).
/// `@unchecked Sendable`: `granted` is lock-protected; `onChange` is set once before polling starts and
/// `poll()` is called from one thread (the main run loop timer).
public final class PermissionMonitor: @unchecked Sendable {
    public let interval: TimeInterval
    /// Called from whichever thread calls `poll()`.
    public var onChange: ((Bool) -> Void)?

    private let check: () -> Bool
    private let lock = NSLock()
    private var granted: Bool

    public init(check: @escaping () -> Bool, interval: TimeInterval = 2) {
        self.check = check
        self.interval = interval
        self.granted = check()
    }

    public var isGranted: Bool {
        lock.lock(); defer { lock.unlock() }
        return granted
    }

    public func poll() {
        let now = check()
        lock.lock()
        let changed = now != granted
        granted = now
        lock.unlock()
        if changed { onChange?(now) }
    }
}
