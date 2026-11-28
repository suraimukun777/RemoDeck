import Foundation
import CryptoKit
import RemoDeckCore

// Emits protocol/test-vectors.json. Case 0 is PROTOCOL.md §9; cases 1-2 are extra fixed keys.
// `negative_cases` (§9.5) are inputs every implementation must reject, each with the reason in `expect`.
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
    let reveal = "{\"type\":\"reveal\",\"s\":\(js(b64(si.publicKey.rawRepresentation))),\"e\":\(js(b64(ei.publicKey.rawRepresentation)))}"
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
        "mac_id": Handshake.macId(staticPublicKey: sm.publicKey),
        "reveal": reveal,
        "th": b64(th),
        "i2r_key": b64(raw(k.initiatorToResponder)),
        "r2i_key": b64(raw(k.responderToInitiator)),
        "sas": k.sas,
        "frames": frames,
    ])
}
// MARK: - Negative cases (all derived from case 0 unless noted)

func revealText(s: String, e: String) -> String { "{\"type\":\"reveal\",\"s\":\(js(s)),\"e\":\(js(e))}" }
func hexData(_ h: String) -> Data {
    var d = Data(); var i = h.startIndex
    while i < h.endIndex { let j = h.index(i, offsetBy: 2); d.append(UInt8(h[i..<j], radix: 16)!); i = j }
    return d
}
let c0 = cases[0]
let siPub0 = c0["initiator_static_pub"] as! String, eiPub0 = c0["initiator_eph_pub"] as! String
var negatives: [[String: Any]] = []

// §3.2 base64: each value is used as reveal.s; Mac closes without a reply.
let siRaw0 = Data(base64Encoded: siPub0)!
var nonZeroPadBits = siPub0; nonZeroPadBits.removeLast(2); nonZeroPadBits += "N="   // 'M' -> 'N': unused bits = 01
precondition(Data(base64Encoded: nonZeroPadBits) != nil && Data(base64Encoded: nonZeroPadBits)!.base64EncodedString() != nonZeroPadBits)
let badBase64: [(String, String, String)] = [
    ("base64_nonzero_padding_bits", nonZeroPadBits, "unused low bits of the last character are not zero (decodes, but re-encodes differently)"),
    ("base64_missing_padding", String(siPub0.dropLast()), "no '=' padding"),
    ("base64_url_safe_alphabet", siPub0.replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_"), "URL-safe alphabet (- _)"),
    ("base64_with_newline", String(siPub0.prefix(20)) + "\n" + String(siPub0.dropFirst(20)), "embedded line break"),
    ("base64_31_bytes", b64(siRaw0.prefix(31)), "decodes to 31 bytes"),
    ("base64_33_bytes", b64(siRaw0 + Data([0])), "decodes to 33 bytes"),
]
for (name, value, why) in badBase64 {
    negatives.append(["name": name, "description": why, "field": "reveal.s", "value": value,
                      "reveal": revealText(s: value, e: eiPub0), "expect": "reject_base64"])
}

// §3.1 non-canonical public keys (valid 32-byte base64; the key itself is rejected).
var siHigh = siRaw0; siHigh[31] |= 0x80
let nonCanonical: [(String, Data, String)] = [
    ("key_u_equals_p", hexData("ed" + String(repeating: "ff", count: 30) + "7f"), "u = p = 2^255 - 19"),
    ("key_u_equals_p_plus_1", hexData("ee" + String(repeating: "ff", count: 30) + "7f"), "u = p + 1"),
    ("key_all_ff", Data(repeating: 0xff, count: 32), "high bit set and u >= p"),
    ("key_high_bit_set", siHigh, "case 0 s_i.pub with byte[31] |= 0x80"),
]
for (name, key, why) in nonCanonical {
    precondition(!Handshake.isCanonical(key))
    negatives.append(["name": name, "description": why, "public_key": b64(key), "expect": "reject_non_canonical_key"])
}

// §4.3 step 3: canonical low-order points make a DH result all zero (Mac side, keys of case 0).
let lowOrder: [(String, String, String)] = [
    ("low_order_zero", String(repeating: "00", count: 32), "u = 0"),
    ("low_order_one", "01" + String(repeating: "00", count: 31), "u = 1"),
    ("low_order_p_minus_1", "ec" + String(repeating: "ff", count: 30) + "7f", "u = p - 1 (order 2)"),
    ("low_order_8a", "e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800", "order-8 point"),
    ("low_order_8b", "5f9c95bca3508c24b1d0b1559c83ef5b04445cc4581c8e86d8224eddd09f1157", "order-8 point"),
]
for (name, hex, why) in lowOrder {
    let point = hexData(hex)
    precondition(Handshake.isCanonical(point))
    let pub = try! Curve25519.KeyAgreement.PublicKey(rawRepresentation: point)
    precondition((try? Handshake.derive(isInitiator: false, localStatic: key(0x33), localEphemeral: key(0x44),
        remoteStatic: key(0x11).publicKey, remoteEphemeral: pub, helloBytes: Data(), helloAckBytes: Data())) == nil)
    negatives.append(["name": name, "description": "reveal.e is a low-order point: \(why)",
                      "responder_static_priv": c0["responder_static_priv"]!, "responder_eph_priv": c0["responder_eph_priv"]!,
                      "initiator_static_pub": siPub0, "initiator_eph_pub": b64(point), "expect": "reject_zero_shared_secret"])
}

// §4.3 step 2: reveal does not match hello.commit (e_i swapped for case 1's e_i.pub).
negatives.append(["name": "commit_mismatch", "description": "case 0 hello; reveal.e replaced by case 1 e_i.pub",
                  "hello": c0["hello"]!, "reveal": revealText(s: siPub0, e: cases[1]["initiator_eph_pub"] as! String),
                  "expect": "reject_commit_mismatch"])

// §5.2 / §4.4 frames, i2r key of case 0, receiver expects counter 0.
let k0 = SymmetricKey(data: Data(base64Encoded: c0["i2r_key"] as! String)!)
func sealer() -> FrameCipher { FrameCipher(sendKey: k0, receiveKey: SymmetricKey(size: .bits256)) }
let f0 = (c0["frames"] as! [[String: Any]]).filter { $0["direction"] as? String == "i2r" }.map { Data(base64Encoded: $0["frame"] as! String)! }
func frameCase(_ name: String, _ why: String, _ frames: [Data], _ expect: String) {
    negatives.append(["name": name, "description": why, "key": c0["i2r_key"]!, "expected_counter": 0,
                      "frames": frames.map(b64), "expect": expect])
}
frameCase("counter_1_first", "first frame carries counter 1 (case 0 i2r frame 1)", [f0[1]], "reject_counter")
var replayCounter = f0[0]; replayCounter[7] = 0x05
frameCase("counter_field_altered", "case 0 confirm frame with counter changed to 5", [replayCounter], "reject_counter")
var badTag = f0[0]; badTag[badTag.count - 1] ^= 0x01
frameCase("tag_altered", "case 0 confirm frame with the last tag byte flipped", [badTag], "reject_tag")
var badCt = f0[0]; badCt[8] ^= 0x01
frameCase("ciphertext_altered", "case 0 confirm frame with the first ciphertext byte flipped", [badCt], "reject_tag")
let s1 = sealer()
let pingFirst = [try! s1.seal(Data("{\"type\":\"ping\"}".utf8)), try! s1.seal(Data("{\"type\":\"confirm\"}".utf8))]
frameCase("confirm_not_at_counter_0", "an authentic ping at counter 0, then confirm at counter 1: the first frame is not confirm",
          pingFirst, "reject_first_frame_not_confirm")

let data = try! JSONSerialization.data(withJSONObject: ["cases": cases, "negative_cases": negatives],
    options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
print(String(data: data, encoding: .utf8)!)
