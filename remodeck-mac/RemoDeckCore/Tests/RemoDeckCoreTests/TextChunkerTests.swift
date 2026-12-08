import XCTest
@testable import RemoDeckCore

final class TextChunkerTests: XCTestCase {
    func test_oneChunkPerCharacter() throws {
        let t = String(repeating: "a", count: 45)
        XCTAssertEqual(TextChunker.chunks(t), Array(repeating: "a", count: 45))
        XCTAssertEqual(try InputTranslator.translate(.textInput(t)), [.text(TextChunker.chunks(t))])
    }
    func test_emptyTextNoChunks() throws {
        XCTAssertEqual(TextChunker.chunks(""), [])
        XCTAssertEqual(try InputTranslator.translate(.textInput("")), [])
    }
    func test_emojiStayWhole() {
        let family = "👨‍👩‍👧‍👦"   // ZWJ sequence, 11 UTF-16 units
        let flag = "🇯🇵"          // regional-indicator pair, 4 units
        let thumbs = "👍🏽"        // emoji + skin tone modifier
        let smile = "😀"          // surrogate pair
        let t = "a" + family + flag + thumbs + smile + "b"
        XCTAssertEqual(TextChunker.chunks(t), ["a", family, flag, thumbs, smile, "b"])
    }
    func test_combiningMarksStayWithBase() {
        let e = "e\u{0301}"                 // e + combining acute
        let ga = "\u{304B}\u{3099}"         // か + combining dakuten = が (decomposed)
        let t = e + "x" + ga
        XCTAssertEqual(TextChunker.chunks(t), [e, "x", ga])
    }
    func test_japanese() {
        let t = "日本語のテキスト、こんにちは！"
        let cs = TextChunker.chunks(t)
        XCTAssertEqual(cs, t.map(String.init))
        XCTAssertEqual(cs.count, 15)
        XCTAssertEqual(cs.joined(), t)
    }
    func test_crlfAndNewlinesAndTabs() {
        let t = "a\r\nb\nc\td\re"
        // "\r\n" is a single grapheme and goes as one event, exactly as before.
        XCTAssertEqual(TextChunker.chunks(t), ["a", "\r\n", "b", "\n", "c", "\t", "d", "\r", "e"])
    }
    func test_orderAndContentPreserved() {
        let t = "日本語👨‍👩‍👧‍👦abc\r\ne\u{0301}🇯🇵"
        let cs = TextChunker.chunks(t)
        XCTAssertEqual(cs.joined(), t)
        XCTAssertEqual(cs.count, t.count)
        for c in cs { XCTAssertEqual(c.count, 1) }
    }
    func test_oversizedGraphemeSplitAtScalarsWithoutLoss() {
        let big = "e" + String(repeating: "\u{0301}", count: 30) // one grapheme, 31 units
        let cs = TextChunker.chunks("ab" + big + "cd")
        XCTAssertEqual(cs.first, "a")
        XCTAssertEqual(cs.last, "d")
        XCTAssertEqual(cs.joined(), "ab" + big + "cd")
        for c in cs { XCTAssertLessThanOrEqual(c.utf16.count, TextChunker.maxUTF16PerEvent) }
        XCTAssertEqual(cs.count, 2 + 2 + 2)   // a, b, 20+11 units, c, d
    }
    func test_largeInputIsFast() {
        let t = String(repeating: "あいうえお😀", count: 10_000)   // 60k graphemes
        measure { XCTAssertEqual(TextChunker.chunks(t).count, 60_000) }
    }
}
