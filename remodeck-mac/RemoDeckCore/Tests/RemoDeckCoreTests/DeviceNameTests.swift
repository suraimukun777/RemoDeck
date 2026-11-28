import XCTest
@testable import RemoDeckCore

final class DeviceNameTests: XCTestCase {
    func test_stripsControlAndFormatCharacters() {
        // Bidi overrides / isolates (Cf) could make "evil‮enohPi" render as a trusted name.
        XCTAssertEqual(DeviceName.sanitize("ev\u{202E}il\u{202A}\u{202B}\u{202C}\u{202D}"), "evil")
        XCTAssertEqual(DeviceName.sanitize("a\u{2066}b\u{2067}c\u{2068}d\u{2069}"), "abcd")
        XCTAssertEqual(DeviceName.sanitize("zero\u{200B}width\u{FEFF}\u{00AD}"), "zerowidth")
        XCTAssertEqual(DeviceName.sanitize("bell\u{07}del\u{7F}c1\u{85}"), "belldelc1")
    }

    func test_collapsesWhitespace() {
        XCTAssertEqual(DeviceName.sanitize("  Hikaru's \n\t iPhone\u{3000}\u{3000}15  "), "Hikaru's iPhone 15")
        XCTAssertEqual(DeviceName.sanitize("a\r\nb"), "a b")
    }

    func test_keepsOrdinaryNamesAndEmoji() {
        XCTAssertEqual(DeviceName.sanitize("太郎の iPhone 🍎"), "太郎の iPhone 🍎")
        XCTAssertEqual(DeviceName.sanitize("👨‍👩‍👧 family"), "👨‍👩‍👧 family", "ZWJ sequences stay joined")
        XCTAssertEqual(DeviceName.sanitize("e\u{301}"), "e\u{301}", "combining marks are not Cf")
    }

    func test_emptyAfterSanitizing() {
        XCTAssertEqual(DeviceName.sanitize("\u{202E}\u{200B} \n"), "")
    }

    func test_lengthIsCountedInUTF16CodeUnits() {
        XCTAssertTrue(DeviceName.isValidLength(String(repeating: "a", count: 64)))
        XCTAssertFalse(DeviceName.isValidLength(String(repeating: "a", count: 65)))
        XCTAssertFalse(DeviceName.isValidLength(""))
        XCTAssertTrue(DeviceName.isValidLength(String(repeating: "🍎", count: 32)))    // 64 code units
        XCTAssertFalse(DeviceName.isValidLength(String(repeating: "🍎", count: 33)))   // 33 graphemes, 66 units
    }
}
