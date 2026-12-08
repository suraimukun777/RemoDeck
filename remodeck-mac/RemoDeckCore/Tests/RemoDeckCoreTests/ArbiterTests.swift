import XCTest
@testable import RemoDeckCore

final class ArbiterTests: XCTestCase {
    private var t: TimeInterval = 10_000   // monotonic seconds
    private func make() -> Arbiter { Arbiter(now: { [unowned self] in self.t }) }

    func test_secondDeviceIsBusyUntilTakeover() {
        let a = make(); let ia = UUID(), ib = UUID()
        XCTAssertEqual(a.requestActive(sessionId: ia, deviceId: "da", deviceName: "A"), .admit)
        XCTAssertEqual(a.requestActive(sessionId: ib, deviceId: "db", deviceName: "B"), .busy(holder: "A"))
        XCTAssertEqual(a.takeover(sessionId: ib, deviceId: "db", deviceName: "B"), ia)
        XCTAssertEqual(a.activeDeviceName, "B")
    }

    func test_sameDeviceReplacesItsOwnStaleSession() {
        let a = make(); let old = UUID(), new = UUID()
        XCTAssertEqual(a.requestActive(sessionId: old, deviceId: "da", deviceName: "A"), .admit)
        XCTAssertEqual(a.requestActive(sessionId: new, deviceId: "da", deviceName: "A"), .replaced(old))
        XCTAssertEqual(a.activeDeviceName, "A")
        a.release(sessionId: old)   // the kicked session never frees the new holder's slot
        XCTAssertEqual(a.requestActive(sessionId: UUID(), deviceId: "db", deviceName: "B"), .busy(holder: "A"))
        a.release(sessionId: new)
        XCTAssertNil(a.activeDeviceName)
    }

    func test_releaseFreesSlot() {
        let a = make(); let ia = UUID()
        _ = a.requestActive(sessionId: ia, deviceId: "da", deviceName: "A")
        a.release(sessionId: UUID())
        XCTAssertEqual(a.activeDeviceName, "A")
        a.release(sessionId: ia)
        XCTAssertNil(a.activeDeviceName)
        XCTAssertEqual(a.requestActive(sessionId: UUID(), deviceId: "db", deviceName: "B"), .admit)
    }

    private func admit(_ a: Arbiter) -> Arbiter.PairingToken? {
        if case .admit(let tok) = a.beginPairing() { return tok }
        return nil
    }

    func test_onlyOnePairInFlight() {
        let a = make()
        let tok = admit(a)
        XCTAssertNotNil(tok)
        XCTAssertEqual(a.beginPairing(), .busyPairing)
        a.endPairing(tok!)
        XCTAssertNotNil(admit(a))
    }

    func test_endPairingIsIdempotentAndOwnerOnly() {
        let a = make()
        let first = admit(a)!
        a.endPairing(first)
        let second = admit(a)!
        a.endPairing(first) // duplicate / stale: must not free second's slot
        XCTAssertEqual(a.beginPairing(), .busyPairing)
        a.endPairing(second)
        XCTAssertNotNil(admit(a))
    }

    func test_pairingBudgetCountsAtHelloAck() {
        let a = make()
        for _ in 0..<10 { a.endPairing(admit(a)!); t += 1 }
        XCTAssertEqual(a.beginPairing(), .pairingLimited)
        t += 51
        XCTAssertNotNil(admit(a))
    }

    func test_pairingWindowBoundaryAtExactly60s() {
        let a = make()
        for _ in 0..<10 { a.endPairing(admit(a)!) } // all at t0
        t += 59.9
        XCTAssertEqual(a.beginPairing(), .pairingLimited)
        t += 0.1 // exactly 60s
        XCTAssertNotNil(admit(a))
    }

    func test_busyPairingDoesNotConsumeBudget() {
        let a = make()
        let tok = admit(a)! // 1 used
        for _ in 0..<20 { XCTAssertEqual(a.beginPairing(), .busyPairing) }
        a.endPairing(tok)
        for _ in 0..<9 { a.endPairing(admit(a)!) } // 9 more = 10 total, still admitted
        XCTAssertEqual(a.beginPairing(), .pairingLimited)
    }

    func test_evictedPairFreesSlotButNotBudget() {
        let a = make()
        for _ in 0..<10 { a.endPairing(admit(a)!) }
        XCTAssertEqual(a.beginPairing(), .pairingLimited)
    }

    func test_denialsAgeOut() {
        let a = make(); let k = Data(repeating: 7, count: 32)
        a.recordDenial(publicKey: k); a.recordDenial(publicKey: k)
        t += 61
        a.recordDenial(publicKey: k)
        XCTAssertTrue(a.canRequestPairing(publicKey: k))
    }

    func test_rateLimitsRepeatedDenials() {
        let a = make(); let k = Data(repeating: 7, count: 32)
        XCTAssertTrue(a.canRequestPairing(publicKey: k))
        a.recordDenial(publicKey: k); a.recordDenial(publicKey: k)
        XCTAssertTrue(a.canRequestPairing(publicKey: k))
        a.recordDenial(publicKey: k)
        XCTAssertFalse(a.canRequestPairing(publicKey: k))
        XCTAssertTrue(a.canRequestPairing(publicKey: Data(repeating: 8, count: 32)))
        t += 61
        XCTAssertTrue(a.canRequestPairing(publicKey: k))
    }
}

final class MonotonicClockTests: XCTestCase {
    func test_neverGoesBackwards() {
        var last = MonotonicClock.now()
        for _ in 0..<1000 {
            let n = MonotonicClock.now()
            XCTAssertGreaterThanOrEqual(n, last)
            last = n
        }
    }

    func test_defaultArbiterUsesMonotonicClock() {
        // Smoke test: the default clock drives the windows (budget is spent, not refunded).
        let a = Arbiter()
        for _ in 0..<Arbiter.pairingBudget {
            guard case let .admit(tok) = a.beginPairing() else { return XCTFail("expected admit") }
            a.endPairing(tok)
        }
        XCTAssertEqual(a.beginPairing(), .pairingLimited)
    }
}

final class HandshakeLimiterTests: XCTestCase {
    private let t0: TimeInterval = 10_000   // monotonic seconds

    func test_capEvictsOldestGlobally() {
        let l = HandshakeLimiter()
        let ids = (0..<8).map { _ in UUID() }
        for (i, id) in ids.enumerated() { XCTAssertEqual(l.accept(id: id, ip: "10.0.0.\(i)", now: t0 + Double(i)), []) }
        let n = UUID()
        XCTAssertEqual(l.accept(id: n, ip: "10.0.0.99", now: t0 + 9), [ids[0]])
        XCTAssertEqual(l.accept(id: UUID(), ip: "10.0.0.98", now: t0 + 10), [ids[1]])
    }

    func test_capEvictsOldestPerIP() {
        let l = HandshakeLimiter()
        let a = UUID(), b = UUID(), c = UUID(), other = UUID()
        XCTAssertEqual(l.accept(id: a, ip: "1.1.1.1", now: t0), [])
        XCTAssertEqual(l.accept(id: other, ip: "2.2.2.2", now: t0 + 1), [])
        XCTAssertEqual(l.accept(id: b, ip: "1.1.1.1", now: t0 + 2), [])
        XCTAssertEqual(l.accept(id: c, ip: "1.1.1.1", now: t0 + 3), [a])
    }

    func test_confirmedConnectionsNotCounted() {
        let l = HandshakeLimiter()
        for i in 0..<20 {
            let id = UUID()
            XCTAssertEqual(l.accept(id: id, ip: "1.1.1.1", now: t0 + Double(i)), [])
            l.confirmed(id: id)
        }
        let id = UUID()
        l.closed(id: id) // unknown id is harmless
        XCTAssertEqual(l.accept(id: UUID(), ip: "1.1.1.1", now: t0 + 30), [])
    }

    func test_expiresAfter5s() {
        let l = HandshakeLimiter()
        let a = UUID(), b = UUID(), c = UUID()
        _ = l.accept(id: a, ip: "1.1.1.1", now: t0)
        _ = l.accept(id: b, ip: "1.1.1.2", now: t0 + 3)
        _ = l.accept(id: c, ip: "1.1.1.3", now: t0 + 1)
        l.confirmed(id: c)
        XCTAssertEqual(l.expired(now: t0 + 4.9), [])
        XCTAssertEqual(l.expired(now: t0 + 5), [a])
        l.closed(id: a)
        XCTAssertEqual(l.expired(now: t0 + 9), [b])
    }
}
