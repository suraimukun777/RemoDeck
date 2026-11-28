import XCTest
@testable import RemoDeckCore

final class WireTests: XCTestCase {
    private func dec(_ s: String) throws -> ControlMessage { try ControlMessage.decode(Data(s.utf8)) }
    private func b64(_ b: UInt8, count: Int = 32) -> String { Data(repeating: b, count: count).base64EncodedString() }
    private func obj(_ d: Data) -> [String: Any] { try! JSONSerialization.jsonObject(with: d) as! [String: Any] }

    func test_decodesAllV1ControlMessages() throws {
        XCTAssertEqual(try dec(#"{"type":"confirm"}"#), .confirm)
        XCTAssertEqual(try dec(#"{"type":"takeover"}"#), .takeover)
        XCTAssertEqual(try dec(#"{"type":"ping"}"#), .ping)
        XCTAssertEqual(try dec(#"{"type":"mouse_move","dx":12.5,"dy":-3.2}"#), .mouseMove(dx: 12.5, dy: -3.2))
        XCTAssertEqual(try dec(#"{"type":"mouse_move","dx":1,"dy":-2}"#), .mouseMove(dx: 1, dy: -2))
        XCTAssertEqual(try dec(#"{"type":"mouse_click","button":"left"}"#), .mouseClick(.left))
        XCTAssertEqual(try dec(#"{"type":"mouse_double_click","button":"right"}"#), .mouseDoubleClick(.right))
        XCTAssertEqual(try dec(#"{"type":"mouse_down","button":"middle"}"#), .mouseDown(.middle))
        XCTAssertEqual(try dec(#"{"type":"mouse_up","button":"left"}"#), .mouseUp(.left))
        XCTAssertEqual(try dec(#"{"type":"scroll","dx":0,"dy":-4.5}"#), .scroll(dx: 0, dy: -4.5))
        XCTAssertEqual(try dec(#"{"type":"key_press","key":"enter"}"#), .keyPress("enter"))
        XCTAssertEqual(try dec(#"{"type":"key_combo","keys":["cmd","shift","4"]}"#), .keyCombo(["cmd", "shift", "4"]))
        XCTAssertEqual(try dec(#"{"type":"text_input","text":"こんにちは"}"#), .textInput("こんにちは"))
        XCTAssertEqual(try dec(#"{"type":"clipboard_sync","text":"hi"}"#), .clipboardSync("hi"))
        let actions: [(String, MediaAction)] = [("play_pause", .playPause), ("next", .next), ("previous", .previous),
            ("volume_up", .volumeUp), ("volume_down", .volumeDown), ("mute", .mute)]
        for (s, a) in actions {
            XCTAssertEqual(try dec(#"{"type":"media","action":"\#(s)"}"#), .media(a))
        }
    }

    func test_ignoresUnknownFields() throws {
        XCTAssertEqual(try dec(#"{"type":"ping","extra":1}"#), .ping)
    }

    func test_unknownTypeThrowsWithoutCrash() {
        XCTAssertThrowsError(try dec(#"{"type":"nope"}"#))
        XCTAssertThrowsError(try dec(#"{"type":"auth","token":"x"}"#))
    }

    func test_malformedControlMessagesThrow() {
        for s in ["", "not json", "[]", "{}", #"{"type":5}"#, #"{"type":"mouse_move","dx":1}"#,
                  #"{"type":"mouse_click","button":"fourth"}"#, #"{"type":"media","action":"eject"}"#,
                  #"{"type":"key_combo","keys":"cmd"}"#, #"{"type":"text_input"}"#] {
            XCTAssertThrowsError(try dec(s), s)
        }
    }

    func test_encodesMacMessagesPerSpec() {
        XCTAssertEqual(MacMessage.connected(name: "MacBook Pro", os: "macos").encode(),
                       Data(#"{"type":"connected","name":"MacBook Pro","os":"macos"}"#.utf8))
        XCTAssertEqual(MacMessage.pairResult(approved: false, reason: "denied").encode(),
                       Data(#"{"type":"pair_result","approved":false,"reason":"denied"}"#.utf8))
        XCTAssertEqual(MacMessage.pairResult(approved: true, reason: nil).encode(),
                       Data(#"{"type":"pair_result","approved":true,"reason":null}"#.utf8))
        XCTAssertEqual(MacMessage.busy(holder: "iPhone 15 Pro").encode(),
                       Data(#"{"type":"busy","holder":"iPhone 15 Pro"}"#.utf8))
        XCTAssertEqual(MacMessage.pong.encode(), Data(#"{"type":"pong"}"#.utf8))
        XCTAssertEqual(MacMessage.clipboardSync("a").encode(), Data(#"{"type":"clipboard_sync","text":"a"}"#.utf8))
        XCTAssertEqual(MacMessage.error(code: "not_paired").encode(), Data(#"{"type":"error","code":"not_paired"}"#.utf8))
        XCTAssertEqual(MacMessage.error(code: "version_mismatch", min: 1).encode(),
                       Data(#"{"type":"error","code":"version_mismatch","min":1}"#.utf8))
    }

    func test_errorCodesMatchSpec() {
        XCTAssertEqual(ErrorCode.versionMismatch, "version_mismatch")
        XCTAssertEqual(ErrorCode.protocolError, "protocol_error")
        XCTAssertEqual(ErrorCode.busyPairing, "busy_pairing")
        XCTAssertEqual(ErrorCode.pairingLimited, "pairing_limited")
        XCTAssertEqual(ErrorCode.notPaired, "not_paired")
        XCTAssertEqual(ErrorCode.takenOver, "taken_over")
        XCTAssertEqual(ErrorCode.macPermissionMissing, "mac_permission_missing")
    }

    func test_macMessageEscapesStrings() {
        let d = MacMessage.busy(holder: "a\"b\\c/\n").encode()
        XCTAssertEqual(obj(d)["holder"] as? String, "a\"b\\c/\n")
    }

    func test_helloRoundTripAndStrictness() throws {
        let h = Hello(v: 1, mode: .pair, name: "iPhone", commit: Data(repeating: 7, count: 32))
        let o = obj(try h.encode())
        XCTAssertEqual(o["type"] as? String, "hello")
        XCTAssertEqual(o["commit"] as? String, b64(7))
        XCTAssertNil(o["s"]); XCTAssertNil(o["e"])
        XCTAssertEqual(try Hello.decode(try h.encode()), h)
        let ok = #"{"type":"hello","v":1,"mode":"resume","name":"x","commit":"\#(b64(1))"}"#
        XCTAssertEqual(try Hello.decode(Data(ok.utf8)).mode, .resume)
        for bad in [
            #"{"type":"hello","v":1,"mode":"other","name":"x","commit":"\#(b64(1))"}"#,
            #"{"type":"hello","v":1,"mode":"pair","name":"x","commit":"\#(b64(1, count: 31))"}"#,
            #"{"type":"hello_ack","v":1,"mode":"pair","name":"x","commit":"\#(b64(1))"}"#,
            #"{"type":"hello","v":1,"mode":"pair","commit":"\#(b64(1))"}"#,
        ] { XCTAssertThrowsError(try Hello.decode(Data(bad.utf8)), bad) }
    }

    func test_revealStrictBase64() throws {
        let ok = #"{"type":"reveal","s":"\#(b64(1))","e":"\#(b64(2))"}"#
        let r = try Reveal.decode(Data(ok.utf8))
        XCTAssertEqual(r.s, Data(repeating: 1, count: 32)); XCTAssertEqual(r.e, Data(repeating: 2, count: 32))
        // non-canonical trailing bits: last char of a 32-byte value must have low 2 bits clear
        var chars = Array(b64(1)); chars[42] = "B"   // 'Q' (16) -> 'B' (1): decodes but re-encodes differently
        let nonCanon = #"{"type":"reveal","s":"\#(String(chars))","e":"\#(b64(2))"}"#
        for bad in [
            nonCanon,
            #"{"type":"reveal","s":"\#(b64(1, count: 33))","e":"\#(b64(2))"}"#,
            #"{"type":"reveal","s":"!!!","e":"\#(b64(2))"}"#,
            #"{"type":"reveal","s":"\#(b64(1))"}"#,
            #"{"type":"hello","s":"\#(b64(1))","e":"\#(b64(2))"}"#,
            #"{"type":"reveal","s":"\#(b64(1).replacingOccurrences(of: "+", with: "-"))\#n","e":"\#(b64(2))"}"#,
        ] { XCTAssertThrowsError(try Reveal.decode(Data(bad.utf8)), bad) }
        // URL-safe alphabet: bytes that produce '-'/'_'
        let urlSafe = Data(repeating: 0xfb, count: 32).base64EncodedString()   // contains '+' and '/'
        XCTAssertNoThrow(try Reveal.decode(Data(#"{"type":"reveal","s":"\#(urlSafe)","e":"\#(b64(2))"}"#.utf8)))
        let swapped = urlSafe.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
        XCTAssertThrowsError(try Reveal.decode(Data(#"{"type":"reveal","s":"\#(swapped)","e":"\#(b64(2))"}"#.utf8)))
    }

    func test_helloAckDecodeAndEncode() throws {
        let a = HelloAck(v: 1, name: "MacBook Pro", os: "macos", id: "19bd195f8fa9ecb9",
                         s: Data(repeating: 3, count: 32), e: Data(repeating: 4, count: 32))
        let o = obj(try a.encode())
        XCTAssertEqual(o["type"] as? String, "hello_ack")
        XCTAssertEqual(o["id"] as? String, "19bd195f8fa9ecb9")
        XCTAssertEqual(try HelloAck.decode(try a.encode()), a)
        let bad = #"{"type":"hello_ack","v":1,"name":"m","os":"macos","id":"x","s":"\#(b64(1, count: 31))","e":"\#(b64(2))"}"#
        XCTAssertThrowsError(try HelloAck.decode(Data(bad.utf8)))
    }

    func test_controlMessageEncodeRoundTrips() throws {
        let all: [ControlMessage] = [.confirm, .takeover, .ping, .mouseMove(dx: 12.5, dy: -3), .mouseClick(.left),
            .mouseDoubleClick(.right), .mouseDown(.middle), .mouseUp(.left), .scroll(dx: 0, dy: -4.5),
            .keyPress("enter"), .keyCombo(["cmd", "c"]), .textInput("こんにちは"), .media(.volumeUp), .clipboardSync("x")]
        for m in all { XCTAssertEqual(try ControlMessage.decode(try m.encode()), m) }
    }

    func test_macMessageDecodeRoundTrips() throws {
        let all: [MacMessage] = [.connected(name: "M", os: "macos"), .pairResult(approved: true, reason: nil),
            .pairResult(approved: false, reason: "denied"), .busy(holder: "A"), .error(code: "not_paired"),
            .error(code: "version_mismatch", min: 1), .pong, .clipboardSync("t")]
        for m in all { XCTAssertEqual(try MacMessage.decode(m.encode()), m) }
        XCTAssertThrowsError(try MacMessage.decode(Data(#"{"type":"pair_result","approved":1}"#.utf8)))
    }
}
