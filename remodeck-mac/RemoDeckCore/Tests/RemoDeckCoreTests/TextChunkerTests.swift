import XCTest
@testable import RemoDeckCore

final class TextChunkerTests: XCTestCase {
    func test_textInputIsChunked() throws {
        let t = String(repeating: "a", count: 45)
        XCTAssertEqual(TextChunker.chunks(t).map { $0.utf16.count }, [20, 20, 5])
        XCTAssertEqual(try InputTranslator.translate(.textInput(t)), [.text(TextChunker.chunks(t))])
    }
    func test_emptyTextNoChunks() throws {
        XCTAssertEqual(TextChunker.chunks(""), [])
        XCTAssertEqual(try InputTranslator.translate(.textInput("")), [])
    }
    func test_chunksTextWithoutSplittingGraphemes() {
        let family = "👨‍👩‍👧‍👦" // 11 UTF-16 units
        let t = "日本語" + family + family + "こんにちは" + family + "abc"
        let cs = TextChunker.chunks(t)
        XCTAssertEqual(cs.joined(), t)
        for c in cs {
            XCTAssertLessThanOrEqual(c.utf16.count, 20)
            XCTAssertEqual(c.count, c.unicodeScalars.isEmpty ? 0 : c.count)
        }
        // total grapheme count preserved => no grapheme split across chunks
        XCTAssertEqual(cs.reduce(0) { $0 + $1.count }, t.count)
    }
    func test_oversizedGraphemeAlone() {
        let big = "e" + String(repeating: "\u{0301}", count: 30) // one grapheme, 31 units
        let cs = TextChunker.chunks("ab" + big + "cd")
        XCTAssertEqual(cs, ["ab", big, "cd"])
    }
}
