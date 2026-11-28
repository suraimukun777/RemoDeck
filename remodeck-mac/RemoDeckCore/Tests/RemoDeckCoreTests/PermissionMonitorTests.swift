import XCTest
@testable import RemoDeckCore

final class PermissionMonitorTests: XCTestCase {
    func test_permissionLossFlipsStatus() {
        var granted = true
        let m = PermissionMonitor(check: { granted })
        var calls: [Bool] = []
        m.onChange = { calls.append($0) }
        XCTAssertTrue(m.isGranted)
        granted = false
        m.poll()
        m.poll()
        XCTAssertEqual(calls, [false])
        XCTAssertFalse(m.isGranted)
        granted = true
        m.poll()
        XCTAssertEqual(calls, [false, true])
        XCTAssertTrue(m.isGranted)
    }

    func test_noCallbackWhenUnchanged() {
        let m = PermissionMonitor(check: { false })
        var calls = 0
        m.onChange = { _ in calls += 1 }
        m.poll(); m.poll(); m.poll()
        XCTAssertEqual(calls, 0)
        XCTAssertFalse(m.isGranted)
    }

    func test_defaultIntervalIsTwoSeconds() {
        XCTAssertEqual(PermissionMonitor(check: { true }).interval, 2)
        XCTAssertEqual(PermissionMonitor(check: { true }, interval: 5).interval, 5)
    }
}
