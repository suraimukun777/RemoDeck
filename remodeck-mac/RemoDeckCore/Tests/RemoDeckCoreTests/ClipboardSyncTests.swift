import XCTest
@testable import RemoDeckCore

final class ClipboardSyncTests: XCTestCase {
    func test_remoteWriteIsNotEchoedBack() {
        let c = ClipboardSync()
        XCTAssertEqual(c.remoteReceived(text: "a"), "a")
        XCTAssertNil(c.localChanged(text: "a"))
    }

    func test_genuineLocalChangeIsSent() {
        let c = ClipboardSync()
        XCTAssertEqual(c.localChanged(text: "b"), "b")
    }

    func test_localChangeAfterRemoteWriteIsSent() {
        let c = ClipboardSync()
        _ = c.remoteReceived(text: "a")
        XCTAssertEqual(c.localChanged(text: "b"), "b")
        XCTAssertEqual(c.localChanged(text: "a"), "a")   // user copied "a" themselves afterwards
    }

    func test_oversizeTextIsNeverSent() {
        let c = ClipboardSync()
        XCTAssertNil(c.localChanged(text: String(repeating: "x", count: 70_000)))
        XCTAssertNotNil(c.localChanged(text: String(repeating: "x", count: 60_000)))
    }

    func test_fitsAccountsForJSONEscapingAndMultibyte() {
        XCTAssertTrue(ClipboardSync.fits("あ"))
        // 30_000 quotes escape to 60_000 bytes + wrapper: fits; 33_000 do not.
        XCTAssertTrue(ClipboardSync.fits(String(repeating: "\"", count: 30_000)))
        XCTAssertFalse(ClipboardSync.fits(String(repeating: "\"", count: 33_000)))
    }
}

final class SendBacklogTests: XCTestCase {
    func test_acceptsUntilMessageCap() {
        var b = SendBacklog(maxBytes: 1_000_000, maxMessages: 3)
        XCTAssertTrue(b.reserve(1)); XCTAssertTrue(b.reserve(1)); XCTAssertTrue(b.reserve(1))
        XCTAssertFalse(b.reserve(1))
        b.completed(1)
        XCTAssertTrue(b.reserve(1))
    }

    func test_byteCap() {
        var b = SendBacklog(maxBytes: 100, maxMessages: 256)
        XCTAssertTrue(b.reserve(60))
        XCTAssertFalse(b.reserve(41))
        XCTAssertTrue(b.reserve(40))
    }

    func test_defaultsAreOneMiBAnd256() {
        let b = SendBacklog()
        XCTAssertEqual(b.maxBytes, 1_048_576)
        XCTAssertEqual(b.maxMessages, 256)
    }
}
