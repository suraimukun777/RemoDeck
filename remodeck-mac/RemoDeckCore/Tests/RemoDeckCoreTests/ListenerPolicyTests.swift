import XCTest
@testable import RemoDeckCore

final class ListenerPolicyTests: XCTestCase {
    func test_failedListenerRestartsAfterBackoff() {
        let delays = (0..<8).map {
            ListenerPolicy.nextAction(after: .failed(.other("boom")), port: 8765, consecutiveFailures: $0)
        }
        XCTAssertEqual(delays, [.restart(after: 1), .restart(after: 2), .restart(after: 4), .restart(after: 8),
                                .restart(after: 16), .restart(after: 30), .restart(after: 30), .restart(after: 30)])
        XCTAssertEqual(ListenerPolicy.nextAction(after: .failed(.other("x")), port: 8765), .restart(after: 1))
        XCTAssertEqual(ListenerPolicy.nextAction(after: .failed(.other("x")), port: nil, consecutiveFailures: 100),
                       .restart(after: 30))
    }

    func test_addressInUseFallsBackToAnyPort() {
        XCTAssertEqual(ListenerPolicy.nextAction(after: .failed(.addressInUse), port: 8765), .fallbackToAnyPort)
        XCTAssertEqual(ListenerPolicy.nextAction(after: .waiting(.addressInUse), port: 8765), .fallbackToAnyPort)
        // Already on a system-chosen port: plain backoff.
        XCTAssertEqual(ListenerPolicy.nextAction(after: .failed(.addressInUse), port: nil), .restart(after: 1))
        XCTAssertEqual(ListenerPolicy.nextAction(after: .failed(.addressInUse), port: 50123, consecutiveFailures: 1),
                       .restart(after: 2))
    }

    func test_listenerRestartsAfterFailure() {
        // Anything that stops the listener other than our own cancel (sleep/wake, Wi-Fi change) restarts it.
        XCTAssertEqual(ListenerPolicy.nextAction(after: .waiting(.other("network down")), port: 8765), .restart(after: 1))
        XCTAssertEqual(ListenerPolicy.nextAction(after: .cancelled, port: 8765), ListenerAction.none)
        XCTAssertEqual(ListenerPolicy.nextAction(after: .ready, port: 8765), ListenerAction.none)
        XCTAssertEqual(ListenerPolicy.nextAction(after: .setup, port: 8765), ListenerAction.none)
    }

    func test_wakeRestartsOnlyAListenerThatIsNotReady() {
        // Cancel is asynchronous: restarting a healthy listener races 8765 into EADDRINUSE and a random port.
        XCTAssertFalse(ListenerPolicy.shouldRestartOnWake(.ready))
        XCTAssertTrue(ListenerPolicy.shouldRestartOnWake(nil))
        XCTAssertTrue(ListenerPolicy.shouldRestartOnWake(.setup))
        XCTAssertTrue(ListenerPolicy.shouldRestartOnWake(.waiting(.other("x"))))
        XCTAssertTrue(ListenerPolicy.shouldRestartOnWake(.failed(.addressInUse)))
        XCTAssertTrue(ListenerPolicy.shouldRestartOnWake(.cancelled))
    }

    func test_keepaliveDetectsDeadPeerWithinAbout11s() {
        let total = ListenerPolicy.keepaliveIdle + ListenerPolicy.keepaliveInterval * ListenerPolicy.keepaliveCount
        XCTAssertEqual(total, 11)
    }
}
