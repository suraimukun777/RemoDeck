import XCTest
import CryptoKit
@testable import RemoDeckCore

final class FrameCipherTests: XCTestCase {
    private func sk(_ b: UInt8) -> SymmetricKey { SymmetricKey(data: Data(repeating: b, count: 32)) }
    private func pair() -> (FrameCipher, FrameCipher) {
        (FrameCipher(sendKey: sk(1), receiveKey: sk(2)), FrameCipher(sendKey: sk(2), receiveKey: sk(1)))
    }
    private func hex(_ s: String) -> Data {
        var d = Data(); var i = s.startIndex
        while i < s.endIndex { let j = s.index(i, offsetBy: 2); d.append(UInt8(s[i..<j], radix: 16)!); i = j }
        return d
    }
    private func counter(_ frame: Data) -> UInt64 { frame.prefix(8).reduce(0) { ($0 << 8) | UInt64($1) } }

    func test_sealThenOpenRoundTrips() throws {
        let (a, b) = pair()
        for i in 0..<3 {
            let pt = Data("msg \(i)".utf8)
            let f = try a.seal(pt)
            XCTAssertEqual(counter(f), UInt64(i))
            XCTAssertEqual(f.count, 8 + pt.count + 16)
            XCTAssertEqual(try b.open(f), pt)
        }
        // other direction is independent and starts at 0
        let back = try b.seal(Data("x".utf8))
        XCTAssertEqual(counter(back), 0)
        XCTAssertEqual(try a.open(back), Data("x".utf8))
    }

    func test_rejectsReplayedCounter() throws {
        let (a, b) = pair()
        let f = try a.seal(Data("a".utf8))
        _ = try b.open(f)
        XCTAssertThrowsError(try b.open(f)) { XCTAssertEqual($0 as? FrameError, .replay) }
    }

    func test_rejectsSkippedCounter() throws {
        let (a, b) = pair()
        _ = try a.seal(Data("0".utf8))
        let second = try a.seal(Data("1".utf8))
        XCTAssertThrowsError(try b.open(second)) { XCTAssertEqual($0 as? FrameError, .replay) }
    }

    func test_rejectsFirstFrameWithNonZeroCounter() throws {
        let (a, b) = pair()
        _ = try a.seal(Data("0".utf8))
        let f1 = try a.seal(Data("1".utf8))
        XCTAssertThrowsError(try b.open(f1)) { XCTAssertEqual($0 as? FrameError, .replay) }
    }

    func test_rejectsTamperedFrame() throws {
        let (a, b) = pair()
        var f = try a.seal(Data("hello".utf8))
        f[10] ^= 0x01
        XCTAssertThrowsError(try b.open(f)) { XCTAssertEqual($0 as? FrameError, .authenticationFailed) }
    }

    func test_failedOpenDoesNotAdvanceCounter() throws {
        let (a, b) = pair()
        let f = try a.seal(Data("hello".utf8))
        var bad = f; bad[bad.count - 1] ^= 0x80
        XCTAssertThrowsError(try b.open(bad))
        XCTAssertEqual(try b.open(f), Data("hello".utf8))
    }

    func test_rejectsOversizedFrame() throws {
        let (_, b) = pair()
        XCTAssertThrowsError(try b.open(Data(repeating: 0, count: 65_537))) {
            XCTAssertEqual($0 as? FrameError, .tooLarge)
        }
        XCTAssertEqual(FrameCipher.maxFrameBytes, 65_536)
    }

    func test_exactlyMaxSizeFrameIsNotTooLarge() throws {
        let (a, b) = pair()
        let f = try a.seal(Data(repeating: 0x61, count: 65_512))
        XCTAssertEqual(f.count, 65_536)
        XCTAssertEqual(try b.open(f).count, 65_512)
    }

    func test_sealRejectsOversizedPlaintext() throws {
        let (a, _) = pair()
        XCTAssertThrowsError(try a.seal(Data(repeating: 0, count: 65_513))) {
            XCTAssertEqual($0 as? FrameError, .tooLarge)
        }
    }

    func test_rejectsTooShortFrame() throws {
        let (_, b) = pair()
        XCTAssertThrowsError(try b.open(Data(repeating: 0, count: 23))) {
            XCTAssertEqual($0 as? FrameError, .tooShort)
        }
    }

    func test_reflectedFrameFailsToDecrypt() throws {
        let (a, _) = pair()
        let f = try a.seal(Data("x".utf8))
        XCTAssertThrowsError(try a.open(f)) { XCTAssertEqual($0 as? FrameError, .authenticationFailed) }
    }

    // PROTOCOL.md §9.4, byte for byte.
    func test_matchesProtocolSection94Examples() throws {
        let i2r = SymmetricKey(data: hex("0aba982d3ce36a999ccea2da874d7993975ab92674ee075503b6c063e66d583a"))
        let r2i = SymmetricKey(data: hex("3073a125dc6638635f195017787968d444c8410103a0083defa23bb553e91900"))
        let iphone = FrameCipher(sendKey: i2r, receiveKey: r2i)
        let mac = FrameCipher(sendKey: r2i, receiveKey: i2r)

        let confirm = Data(#"{"type":"confirm"}"#.utf8)
        XCTAssertEqual(confirm.count, 18)
        let f1 = try iphone.seal(confirm)
        XCTAssertEqual(f1, hex("0000000000000000" + "b2fe527664ca2d2e756f173e2a8cb7a6c588" + "9698fc3956fba0d6b5de7a73b63d47b6"))
        XCTAssertEqual(f1.count, 42)
        XCTAssertEqual(try mac.open(f1), confirm)

        let pr = MacMessage.pairResult(approved: true, reason: nil).encode()
        XCTAssertEqual(pr, Data(#"{"type":"pair_result","approved":true,"reason":null}"#.utf8))
        XCTAssertEqual(pr.count, 52)
        let f2 = try mac.seal(pr)
        XCTAssertEqual(f2, hex("0000000000000000"
            + "e4422b37ff8ace02b79aef790818e4ccf6b848922b6aabb7" + "1c468f8f1171214dd5d4e3e0212a0bf60001e396a5c113c9" + "f69c6cb7"
            + "3f7e5800082a045afd7cde28d0be589c"))
        XCTAssertEqual(f2.count, 76)
        XCTAssertEqual(try iphone.open(f2), pr)
    }

    func test_matchesCommittedFrameVectors() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("protocol/test-vectors.json")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let cases = json["cases"] as! [[String: Any]]
        XCTAssertGreaterThanOrEqual(cases.count, 3)
        for c in cases {
            let i2r = SymmetricKey(data: Data(base64Encoded: c["i2r_key"] as! String)!)
            let r2i = SymmetricKey(data: Data(base64Encoded: c["r2i_key"] as! String)!)
            let frames = c["frames"] as! [[String: Any]]
            XCTAssertEqual(frames.count, 4)
            // Fresh ciphers per direction, in vector order.
            let openers = ["i2r": FrameCipher(sendKey: r2i, receiveKey: i2r),
                           "r2i": FrameCipher(sendKey: i2r, receiveKey: r2i)]
            let sealers = ["i2r": FrameCipher(sendKey: i2r, receiveKey: r2i),
                           "r2i": FrameCipher(sendKey: r2i, receiveKey: i2r)]
            for f in frames {
                let dir = f["direction"] as! String
                let pt = Data((f["plaintext"] as! String).utf8)
                let frame = Data(base64Encoded: f["frame"] as! String)!
                XCTAssertEqual(counter(frame), UInt64(f["counter"] as! Int))
                XCTAssertEqual(try openers[dir]!.open(frame), pt)
                XCTAssertEqual(try sealers[dir]!.seal(pt), frame)
            }
        }
    }
}
