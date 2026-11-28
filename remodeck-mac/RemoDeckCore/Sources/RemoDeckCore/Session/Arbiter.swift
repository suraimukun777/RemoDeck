import Foundation

/// Single-active-device slot, takeover, pairing budget / in-flight slot and per-key denial limit.
/// Clock-injected, no networking. PROTOCOL.md §4.2, §4.7, §4.8.
public final class Arbiter {
    public enum Admission: Equatable { case admit, busy(holder: String) }
    public struct PairingToken: Equatable { fileprivate let id = UUID() }
    public enum PairingAdmission: Equatable { case admit(PairingToken), busyPairing, pairingLimited }

    public static let pairingBudget = 10
    public static let window: TimeInterval = 60
    public static let denialLimit = 3
    public static let blockDuration: TimeInterval = 60

    private let now: () -> Date
    private let lock = NSLock()
    private var active: (id: UUID, name: String)?
    private var pairingInFlight: PairingToken?
    private var pairingAdmits: [Date] = []
    private var denials: [Data: [Date]] = [:]
    private var blockedUntil: [Data: Date] = [:]

    public init(now: @escaping () -> Date = Date.init) { self.now = now }

    public var activeDeviceName: String? { lock.lock(); defer { lock.unlock() }; return active?.name }

    public func requestActive(sessionId: UUID, deviceName: String) -> Admission {
        lock.lock(); defer { lock.unlock() }
        if let a = active, a.id != sessionId { return .busy(holder: a.name) }
        active = (sessionId, deviceName)
        return .admit
    }

    /// Returns the session that was displaced (nil if the slot was free).
    public func takeover(sessionId: UUID, deviceName: String) -> UUID? {
        lock.lock(); defer { lock.unlock() }
        let old = active?.id
        active = (sessionId, deviceName)
        return old == sessionId ? nil : old
    }

    public func release(sessionId: UUID) {
        lock.lock(); defer { lock.unlock() }
        if active?.id == sessionId { active = nil }
    }

    // MARK: pairing

    /// Call when a `pair` hello is about to be answered with hello_ack. Consumes budget on `.admit`.
    public func beginPairing() -> PairingAdmission {
        lock.lock(); defer { lock.unlock() }
        if pairingInFlight != nil { return .busyPairing }
        let t = now()
        pairingAdmits.removeAll { t.timeIntervalSince($0) >= Self.window }
        if pairingAdmits.count >= Self.pairingBudget { return .pairingLimited }
        pairingAdmits.append(t)
        let token = PairingToken()
        pairingInFlight = token
        return .admit(token)
    }

    /// Frees the in-flight slot only if `token` owns it; duplicate calls are no-ops (approval ended or connection dropped). Never refunds budget.
    public func endPairing(_ token: PairingToken) {
        lock.lock(); defer { lock.unlock() }
        if pairingInFlight == token { pairingInFlight = nil }
    }

    public func canRequestPairing(publicKey: Data) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let until = blockedUntil[publicKey] else { return true }
        if now() >= until { blockedUntil[publicKey] = nil; return true }
        return false
    }

    public func recordDenial(publicKey: Data) {
        lock.lock(); defer { lock.unlock() }
        let t = now()
        var list = (denials[publicKey] ?? []).filter { t.timeIntervalSince($0) < Self.window }
        list.append(t)
        if list.count >= Self.denialLimit {
            blockedUntil[publicKey] = t + Self.blockDuration
            list = []
        }
        denials[publicKey] = list
    }
}
