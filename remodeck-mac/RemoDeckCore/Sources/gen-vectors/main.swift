import Foundation
import CryptoKit
import RemoDeckCore

// Emits protocol/test-vectors.json. Case 0 is PROTOCOL.md §9; cases 1-2 are extra fixed keys.
func key(_ b: UInt8) -> Curve25519.KeyAgreement.PrivateKey {
    try! Curve25519.KeyAgreement.PrivateKey(rawRepresentation: Data(repeating: b, count: 32))
}
func b64(_ d: Data) -> String { d.base64EncodedString() }
func raw(_ k: SymmetricKey) -> Data { k.withUnsafeBytes { Data($0) } }
/// JSON string literal with correct escaping (hello/hello_ack keep the key order of PROTOCOL.md §9.2 byte for byte).
func js(_ s: String) -> String {
    let d = try! JSONSerialization.data(withJSONObject: s, options: [.fragmentsAllowed, .withoutEscapingSlashes])
    return String(decoding: d, as: UTF8.self)
}

struct Spec { let si, ei, sm, em: UInt8; let name: String; let mode: String; let mac: String }
let specs = [
    Spec(si: 0x11, ei: 0x22, sm: 0x33, em: 0x44, name: "iPhone 15 Pro", mode: "pair", mac: "MacBook Pro"),
    Spec(si: 0x55, ei: 0x66, sm: 0x77, em: 0x88, name: "Hikaru's iPhone", mode: "resume", mac: "Mac mini"),
    Spec(si: 0xa1, ei: 0xb2, sm: 0xc3, em: 0xd4, name: "iPhone", mode: "pair", mac: "iMac"),
]

var cases: [[String: Any]] = []
for s in specs {
    let si = key(s.si), ei = key(s.ei), sm = key(s.sm), em = key(s.em)
    let commit = Handshake.commitment(staticPublicKey: si.publicKey, ephemeralPublicKey: ei.publicKey)
    let hello = "{\"type\":\"hello\",\"v\":1,\"mode\":\(js(s.mode)),\"name\":\(js(s.name)),\"commit\":\(js(b64(commit)))}"
    let ack = "{\"type\":\"hello_ack\",\"v\":1,\"name\":\(js(s.mac)),\"os\":\"macos\",\"id\":\(js(Handshake.macId(staticPublicKey: sm.publicKey))),\"s\":\(js(b64(sm.publicKey.rawRepresentation))),\"e\":\(js(b64(em.publicKey.rawRepresentation)))}"
    let k = try! Handshake.derive(isInitiator: true, localStatic: si, localEphemeral: ei,
        remoteStatic: sm.publicKey, remoteEphemeral: em.publicKey,
        helloBytes: Data(hello.utf8), helloAckBytes: Data(ack.utf8))
    let th = Data(SHA256.hash(data: Data(hello.utf8) + Data(ack.utf8)
        + si.publicKey.rawRepresentation + ei.publicKey.rawRepresentation))
    // Two frames per direction (counters 0 and 1) with fixed plaintexts.
    let i2rPlain = ["{\"type\":\"confirm\"}", "{\"type\":\"text_input\",\"text\":\"こんにちは\"}"]
    let r2iPlain = [MacMessage.pairResult(approved: true, reason: nil).encode(),
                    MacMessage.connected(name: s.mac, os: "macos").encode()].map { String(decoding: $0, as: UTF8.self) }
    let toIphone = FrameCipher(sendKey: k.responderToInitiator, receiveKey: k.initiatorToResponder)
    let toMac = FrameCipher(sendKey: k.initiatorToResponder, receiveKey: k.responderToInitiator)
    var frames: [[String: Any]] = []
    for (dir, cipher, plains) in [("i2r", toMac, i2rPlain), ("r2i", toIphone, r2iPlain)] {
        for (n, pt) in plains.enumerated() {
            frames.append(["direction": dir, "counter": n, "plaintext": pt,
                           "frame": b64(try! cipher.seal(Data(pt.utf8)))])
        }
    }
    cases.append([
        "initiator_static_priv": b64(si.rawRepresentation),
        "initiator_eph_priv": b64(ei.rawRepresentation),
        "responder_static_priv": b64(sm.rawRepresentation),
        "responder_eph_priv": b64(em.rawRepresentation),
        "initiator_static_pub": b64(si.publicKey.rawRepresentation),
        "initiator_eph_pub": b64(ei.publicKey.rawRepresentation),
        "commit": b64(commit),
        "hello": hello,
        "hello_ack": ack,
        "th": b64(th),
        "i2r_key": b64(raw(k.initiatorToResponder)),
        "r2i_key": b64(raw(k.responderToInitiator)),
        "sas": k.sas,
        "frames": frames,
    ])
}
let data = try! JSONSerialization.data(withJSONObject: ["cases": cases],
    options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
print(String(data: data, encoding: .utf8)!)
