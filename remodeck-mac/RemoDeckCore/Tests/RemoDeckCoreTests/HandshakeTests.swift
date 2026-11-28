import XCTest
import CryptoKit
@testable import RemoDeckCore

final class HandshakeTests: XCTestCase {
    private func key(_ b: UInt8) throws -> Curve25519.KeyAgreement.PrivateKey {
        try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: Data(repeating: b, count: 32))
    }
    private func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }
    private func raw(_ k: SymmetricKey) -> Data { k.withUnsafeBytes { Data($0) } }
    private func fromHex(_ s: String) -> Data {
        var d = Data(); var i = s.startIndex
        while i < s.endIndex { let j = s.index(i, offsetBy: 2); d.append(UInt8(s[i..<j], radix: 16)!); i = j }
        return d
    }

    func test_initiatorAndResponderDeriveSameKeysAndSAS() throws {
        let si = Curve25519.KeyAgreement.PrivateKey(), ei = Curve25519.KeyAgreement.PrivateKey()
        let sm = Curve25519.KeyAgreement.PrivateKey(), em = Curve25519.KeyAgreement.PrivateKey()
        let hello = Data("hello".utf8), ack = Data("ack".utf8)
        let a = try Handshake.derive(isInitiator: true, localStatic: si, localEphemeral: ei,
            remoteStatic: sm.publicKey, remoteEphemeral: em.publicKey, helloBytes: hello, helloAckBytes: ack)
        let b = try Handshake.derive(isInitiator: false, localStatic: sm, localEphemeral: em,
            remoteStatic: si.publicKey, remoteEphemeral: ei.publicKey, helloBytes: hello, helloAckBytes: ack)
        XCTAssertEqual(raw(a.initiatorToResponder), raw(b.initiatorToResponder))
        XCTAssertEqual(raw(a.responderToInitiator), raw(b.responderToInitiator))
        XCTAssertEqual(a.sas, b.sas)
        XCTAssertNotNil(a.sas.range(of: "^[0-9]{6}$", options: .regularExpression))
    }

    func test_differentTranscriptGivesDifferentKeys() throws {
        let si = Curve25519.KeyAgreement.PrivateKey(), ei = Curve25519.KeyAgreement.PrivateKey()
        let sm = Curve25519.KeyAgreement.PrivateKey(), em = Curve25519.KeyAgreement.PrivateKey()
        let hello = Data("hello".utf8)
        func go(_ ack: Data) throws -> SessionKeys {
            try Handshake.derive(isInitiator: true, localStatic: si, localEphemeral: ei,
                remoteStatic: sm.publicKey, remoteEphemeral: em.publicKey, helloBytes: hello, helloAckBytes: ack)
        }
        let a = try go(Data("ack1".utf8)), b = try go(Data("ack2".utf8))
        XCTAssertNotEqual(raw(a.initiatorToResponder), raw(b.initiatorToResponder))
        XCTAssertNotEqual(a.sas, b.sas)
    }

    func test_matchesProtocolWorkedExample() throws {
        let si = try key(0x11), ei = try key(0x22), sm = try key(0x33), em = try key(0x44)
        XCTAssertEqual(hex(si.publicKey.rawRepresentation), "7b4e909bbe7ffe44c465a220037d608ee35897d31ef972f07f74892cb0f73f13")
        XCTAssertEqual(hex(ei.publicKey.rawRepresentation), "0faa684ed28867b97f4a6a2dee5df8ce974e76b7018e3f22a1c4cf2678570f20")
        XCTAssertEqual(hex(sm.publicKey.rawRepresentation), "7b0d47d93427f8311160781c7c733fd89f88970aef490d8aa0ee19a4cb8a1b14")
        XCTAssertEqual(hex(em.publicKey.rawRepresentation), "ff2ee45601ec1b67310c7790404585ae697331eee1c1f8cf2419731c1fff3e6b")
        XCTAssertEqual(Handshake.macId(staticPublicKey: sm.publicKey), "19bd195f8fa9ecb9")
        XCTAssertEqual(hex(Handshake.commitment(staticPublicKey: si.publicKey, ephemeralPublicKey: ei.publicKey)),
                       "a466717dbbb423bdb1ea50d0ab2fbe84adf1d00ced9d63a3a8f5f9012e2b9cdf")
        let hello = Data(#"{"type":"hello","v":1,"mode":"pair","name":"iPhone 15 Pro","commit":"pGZxfbu0I72x6lDQqy++hK3x0AztnWOjqPX5AS4rnN8="}"#.utf8)
        let ack = Data(#"{"type":"hello_ack","v":1,"name":"MacBook Pro","os":"macos","id":"19bd195f8fa9ecb9","s":"ew1H2TQn+DERYHgcfHM/2J+IlwrvSQ2KoO4ZpMuKGxQ=","e":"/y7kVgHsG2cxDHeQQEWFrmlzMe7hwfjPJBlzHB//Pms="}"#.utf8)
        XCTAssertEqual(hello.count, 115); XCTAssertEqual(ack.count, 186)
        for initiator in [true, false] {
            let k = try Handshake.derive(isInitiator: initiator,
                localStatic: initiator ? si : sm, localEphemeral: initiator ? ei : em,
                remoteStatic: initiator ? sm.publicKey : si.publicKey,
                remoteEphemeral: initiator ? em.publicKey : ei.publicKey,
                helloBytes: hello, helloAckBytes: ack)
            XCTAssertEqual(hex(raw(k.initiatorToResponder)), "0aba982d3ce36a999ccea2da874d7993975ab92674ee075503b6c063e66d583a")
            XCTAssertEqual(hex(raw(k.responderToInitiator)), "3073a125dc6638635f195017787968d444c8410103a0083defa23bb553e91900")
            XCTAssertEqual(k.sas, "967236")
        }
        let th = Data(SHA256.hash(data: hello + ack + si.publicKey.rawRepresentation + ei.publicKey.rawRepresentation))
        XCTAssertEqual(hex(th), "6287f5a527e7c8d367d3b6e77e847d231f1f7f68c79fb99d55a3a58c5282366b")
    }

    func test_isCanonical() {
        var d = Data(repeating: 0, count: 32)
        XCTAssertTrue(Handshake.isCanonical(d))
        XCTAssertFalse(Handshake.isCanonical(Data(repeating: 0, count: 31)))
        d[31] = 0x80; XCTAssertFalse(Handshake.isCanonical(d))
        var p = Data(repeating: 0xff, count: 32); p[31] = 0x7f
        p[0] = 0xed; XCTAssertFalse(Handshake.isCanonical(p))   // u == p
        p[0] = 0xec; XCTAssertTrue(Handshake.isCanonical(p))    // u == p-1
        p[0] = 0xff; XCTAssertFalse(Handshake.isCanonical(p))
        p[0] = 0xed; p[5] = 0xfe; XCTAssertTrue(Handshake.isCanonical(p))
    }

    func test_zeroPointRejected() throws {
        let s = Curve25519.KeyAgreement.PrivateKey(), e = Curve25519.KeyAgreement.PrivateKey()
        let zero = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: Data(repeating: 0, count: 32))
        XCTAssertThrowsError(try Handshake.derive(isInitiator: true, localStatic: s, localEphemeral: e,
            remoteStatic: zero, remoteEphemeral: zero, helloBytes: Data(), helloAckBytes: Data()))
    }

    private func vectors() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("protocol/test-vectors.json")
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }

    func test_matchesCommittedTestVectors() throws {
        let json = try vectors()
        let cases = json["cases"] as! [[String: Any]]
        XCTAssertGreaterThanOrEqual(cases.count, 3)
        func b64(_ c: [String: Any], _ k: String) -> Data { Data(base64Encoded: c[k] as! String)! }
        func priv(_ c: [String: Any], _ k: String) throws -> Curve25519.KeyAgreement.PrivateKey {
            try .init(rawRepresentation: b64(c, k))
        }
        for c in cases {
            let si = try priv(c, "initiator_static_priv"), ei = try priv(c, "initiator_eph_priv")
            let sm = try priv(c, "responder_static_priv"), em = try priv(c, "responder_eph_priv")
            XCTAssertEqual(b64(c, "initiator_static_pub"), si.publicKey.rawRepresentation)
            XCTAssertEqual(b64(c, "initiator_eph_pub"), ei.publicKey.rawRepresentation)
            XCTAssertEqual(b64(c, "commit"),
                Handshake.commitment(staticPublicKey: si.publicKey, ephemeralPublicKey: ei.publicKey))
            let hello = Data((c["hello"] as! String).utf8), ack = Data((c["hello_ack"] as! String).utf8)
            let th = Data(SHA256.hash(data: hello + ack + si.publicKey.rawRepresentation + ei.publicKey.rawRepresentation))
            XCTAssertEqual(b64(c, "th"), th)
            XCTAssertEqual(c["mac_id"] as? String, Handshake.macId(staticPublicKey: sm.publicKey))
            let reveal = try Reveal.decode(Data((c["reveal"] as! String).utf8))
            XCTAssertEqual(reveal, Reveal(s: si.publicKey.rawRepresentation, e: ei.publicKey.rawRepresentation))
            XCTAssertEqual(try HelloAck.decode(ack).id, c["mac_id"] as? String)
            for initiator in [true, false] {
                let k = try Handshake.derive(isInitiator: initiator,
                    localStatic: initiator ? si : sm, localEphemeral: initiator ? ei : em,
                    remoteStatic: initiator ? sm.publicKey : si.publicKey,
                    remoteEphemeral: initiator ? em.publicKey : ei.publicKey,
                    helloBytes: hello, helloAckBytes: ack)
                XCTAssertEqual(raw(k.initiatorToResponder), b64(c, "i2r_key"))
                XCTAssertEqual(raw(k.responderToInitiator), b64(c, "r2i_key"))
                XCTAssertEqual(k.sas, c["sas"] as? String)
            }
        }
    }

    /// §9 `negative_cases`: every input must be rejected for the named reason.
    func test_negativeVectorsAreRejected() throws {
        let negatives = try XCTUnwrap(try vectors()["negative_cases"] as? [[String: Any]])
        var seen = Set<String>()
        for c in negatives {
            let name = c["name"] as! String, expect = c["expect"] as! String
            seen.insert(expect)
            func b64(_ k: String) -> Data { Data(base64Encoded: c[k] as! String)! }
            switch expect {
            case "reject_base64":
                // Both Wire's strict decoder and a full reveal decode must refuse it.
                XCTAssertThrowsError(try strictBase64Key(c["value"] as! String), name)
                XCTAssertThrowsError(try Reveal.decode(Data((c["reveal"] as! String).utf8)), name)
            case "reject_non_canonical_key":
                let raw = Data(base64Encoded: c["public_key"] as! String)!
                XCTAssertEqual(raw.count, 32, name)
                XCTAssertFalse(Handshake.isCanonical(raw), name)
            case "reject_zero_shared_secret":
                let sm = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: b64("responder_static_priv"))
                let em = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: b64("responder_eph_priv"))
                let si = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: b64("initiator_static_pub"))
                let ei = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: b64("initiator_eph_pub"))
                XCTAssertTrue(Handshake.isCanonical(ei.rawRepresentation), "\(name): canonical, so only the DH check rejects it")
                XCTAssertThrowsError(try Handshake.derive(isInitiator: false, localStatic: sm, localEphemeral: em,
                    remoteStatic: si, remoteEphemeral: ei, helloBytes: Data(), helloAckBytes: Data()), name) {
                    XCTAssertEqual($0 as? HandshakeError, .zeroSharedSecret)
                }
            case "reject_commit_mismatch":
                let hello = try Hello.decode(Data((c["hello"] as! String).utf8))
                let reveal = try Reveal.decode(Data((c["reveal"] as! String).utf8))
                XCTAssertTrue(Handshake.isCanonical(reveal.s) && Handshake.isCanonical(reveal.e), name)
                XCTAssertNotEqual(Data(SHA256.hash(data: reveal.s + reveal.e)), hello.commit, name)
                // And through the Mac state machine: closed without a reply.
                let session = Session(macName: "Mac", identity: .init(), trust: InMemoryTrustStore(), arbiter: Arbiter())
                XCTAssertEqual(session.receive(.text(c["hello"] as! String)).count, 1, name)
                XCTAssertEqual(session.receive(.text(c["reveal"] as! String)), [.close], name)
            case "reject_counter", "reject_tag", "reject_first_frame_not_confirm":
                let key = SymmetricKey(data: b64("key"))
                let receiver = FrameCipher(sendKey: SymmetricKey(size: .bits256), receiveKey: key)
                let frames = (c["frames"] as! [String]).map { Data(base64Encoded: $0)! }
                XCTAssertEqual(c["expected_counter"] as? Int, 0, name)
                if expect == "reject_first_frame_not_confirm" {
                    // Authentic frame at counter 0, but not a confirm: the Mac closes (§4.4).
                    let plain = try receiver.open(frames[0])
                    XCTAssertNotEqual(try? ControlMessage.decode(plain), .confirm, name)
                } else {
                    XCTAssertThrowsError(try receiver.open(frames[0]), name) {
                        XCTAssertEqual($0 as? FrameError, expect == "reject_counter" ? .replay : .authenticationFailed, name)
                    }
                }
            default:
                XCTFail("unknown expectation \(expect) in \(name)")
            }
        }
        XCTAssertEqual(seen, ["reject_base64", "reject_non_canonical_key", "reject_zero_shared_secret",
                              "reject_commit_mismatch", "reject_counter", "reject_tag", "reject_first_frame_not_confirm"])
    }
}
