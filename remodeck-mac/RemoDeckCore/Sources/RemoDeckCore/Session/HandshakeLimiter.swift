import Foundation

/// PROTOCOL.md §2: caps on unconfirmed handshakes (8 total, 2 per source IP, 5s deadline).
/// Pure logic; the caller closes the connections returned for eviction/expiry.
public final class HandshakeLimiter {
    public static let maxTotal = 8
    public static let maxPerIP = 2
    public static let deadline: TimeInterval = 5

    private struct Entry { let id: UUID; let ip: String; let acceptedAt: TimeInterval }
    private var entries: [Entry] = []   // oldest first
    private let lock = NSLock()

    public init() {}

    /// Registers a new unconfirmed handshake; returns the ids of older ones to close silently.
    /// `now` is monotonic seconds (`MonotonicClock.now()`), never the wall clock.
    public func accept(id: UUID, ip: String, now: TimeInterval) -> [UUID] {
        lock.lock(); defer { lock.unlock() }
        var evict: [UUID] = []
        while entries.filter({ $0.ip == ip }).count >= Self.maxPerIP,
              let i = entries.firstIndex(where: { $0.ip == ip }) {
            evict.append(entries.remove(at: i).id)
        }
        while entries.count >= Self.maxTotal {
            evict.append(entries.removeFirst().id)
        }
        entries.append(Entry(id: id, ip: ip, acceptedAt: now))
        return evict
    }

    public func confirmed(id: UUID) { closed(id: id) }

    public func closed(id: UUID) {
        lock.lock(); defer { lock.unlock() }
        entries.removeAll { $0.id == id }
    }

    /// Handshakes unconfirmed for >= 5s. They stay tracked until `closed(id:)`.
    public func expired(now: TimeInterval) -> [UUID] {
        lock.lock(); defer { lock.unlock() }
        return entries.filter { now - $0.acceptedAt >= Self.deadline }.map(\.id)
    }
}
