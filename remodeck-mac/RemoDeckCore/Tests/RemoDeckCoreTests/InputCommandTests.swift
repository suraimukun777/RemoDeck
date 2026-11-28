import XCTest
@testable import RemoDeckCore

final class InputCommandTests: XCTestCase {
    func test_keyComboCmdC() throws {
        XCTAssertEqual(try InputTranslator.translate(.keyCombo(["cmd", "c"])), [.key(KeyStroke(keyCode: 8, flags: .command))])
    }
    func test_keyPressEnterAndArrows() throws {
        for (n, c) in [("enter", 36), ("left", 123), ("right", 124), ("down", 125), ("up", 126)] as [(String, UInt16)] {
            XCTAssertEqual(try InputTranslator.translate(.keyPress(n)), [.key(KeyStroke(keyCode: c, flags: []))])
        }
    }
    func test_unknownKeyThrows() {
        XCTAssertThrowsError(try InputTranslator.translate(.keyPress("nokey")))
        XCTAssertThrowsError(try InputTranslator.translate(.keyCombo(["cmd", "nokey"])))
    }
    func test_doubleClickIsCountTwo() throws {
        XCTAssertEqual(try InputTranslator.translate(.mouseDoubleClick(.left)), [.click(.left, count: 2)])
        XCTAssertEqual(try InputTranslator.translate(.mouseClick(.right)), [.click(.right, count: 1)])
    }
    func test_mediaPassesThrough() throws {
        XCTAssertEqual(try InputTranslator.translate(.media(.volumeUp)), [.media(.volumeUp)])
    }
    func test_aliases() throws {
        XCTAssertEqual(try InputTranslator.translate(.keyCombo(["opt", "shift", "4"])),
                       [.key(KeyStroke(keyCode: 21, flags: [.option, .shift]))])
        XCTAssertEqual(try InputTranslator.translate(.keyCombo(["super", "esc"])),
                       try InputTranslator.translate(.keyCombo(["cmd", "escape"])))
        XCTAssertEqual(KeyMap.keyCode(for: "alt"), KeyMap.keyCode(for: "opt"))
    }
    func test_ctrlArrowIsNormalKeystroke() throws {
        XCTAssertEqual(try InputTranslator.translate(.keyCombo(["ctrl", "left"])),
                       [.key(KeyStroke(keyCode: 123, flags: .control))])
    }
    func test_missionControlAndAppSwitch() throws {
        XCTAssertEqual(try InputTranslator.translate(.keyPress("mission_control")), [.missionControl])
        XCTAssertEqual(try InputTranslator.translate(.keyCombo(["mission_control"])), [.missionControl])
        XCTAssertEqual(try InputTranslator.translate(.keyPress("app_switch")), [.appSwitch])
        XCTAssertThrowsError(try InputTranslator.translate(.keyCombo(["cmd", "app_switch"])))
    }
    func test_comboShapeErrors() {
        XCTAssertThrowsError(try InputTranslator.translate(.keyCombo(["cmd", "shift"])))
        XCTAssertThrowsError(try InputTranslator.translate(.keyCombo(["a", "b"])))
        XCTAssertThrowsError(try InputTranslator.translate(.keyCombo([])))
    }
    func test_noOpMessages() throws {
        for m in [ControlMessage.ping, .confirm, .takeover, .clipboardSync("x")] {
            XCTAssertEqual(try InputTranslator.translate(m), [])
        }
    }
    func test_rejectsNonFinite() {
        XCTAssertThrowsError(try InputTranslator.translate(.mouseMove(dx: .nan, dy: 0)))
        XCTAssertThrowsError(try InputTranslator.translate(.scroll(dx: 0, dy: .infinity)))
    }
    func test_clampsHugeDeltas() throws {
        XCTAssertEqual(try InputTranslator.translate(.mouseMove(dx: 1e9, dy: -1e9)), [.move(dx: 1000, dy: -1000)])
        XCTAssertEqual(try InputTranslator.translate(.scroll(dx: -5000, dy: 3)), [.scroll(dx: -1000, dy: 3)])
    }
}
