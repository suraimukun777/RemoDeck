import XCTest
@testable import RemoDeckCore

final class KeyMapTests: XCTestCase {
    func testArrowKeysAreArrowAndFunctionKeys() {
        for name in ["left", "right", "up", "down"] {
            let code = KeyMap.keyCode(for: name)!
            XCTAssertTrue(KeyMap.isArrowKey(code), name)
            XCTAssertTrue(KeyMap.isFunctionKey(code), name)
        }
    }

    func testNavigationAndFKeysAreFunctionKeysButNotArrows() {
        for name in ["home", "end", "page_up", "page_down", "delete", "f1", "f12"] {
            let code = KeyMap.keyCode(for: name)!
            XCTAssertTrue(KeyMap.isFunctionKey(code), name)
            XCTAssertFalse(KeyMap.isArrowKey(code), name)
        }
    }

    func testLettersAreNeither() {
        let a = KeyMap.keyCode(for: "a")!
        XCTAssertFalse(KeyMap.isFunctionKey(a))
        XCTAssertFalse(KeyMap.isArrowKey(a))
    }

    /// Ctrl+Left (Mission Control "move left a space") only fires when the modifier key itself
    /// is seen going down first, so the injector presses the modifier keys around the stroke.
    func testModifierKeyCodesInPressOrder() {
        XCTAssertEqual(KeyMap.modifierKeyCodes(for: [.control]), [59])
        XCTAssertEqual(KeyMap.modifierKeyCodes(for: [.command, .shift]), [56, 55])
        XCTAssertEqual(KeyMap.modifierKeyCodes(for: [.control, .option, .shift, .command, .function]),
                       [59, 58, 56, 55, 63])
        XCTAssertEqual(KeyMap.modifierKeyCodes(for: []), [])
    }
}
