import XCTest
import CryptoKit
@testable import RemoDeckCore

/// The iPhone role of PROTOCOL.md (§4, §5, §8.2), built only from Handshake + FrameCipher + Wire.
/// Reference for the Dart client: hello(commit) -> check hello_ack -> reveal -> derive -> confirm.
final class FakePhone {
    let staticKey: Curve25519.KeyAgreement.PrivateKey
    let ephemeralKey = Curve25519.KeyAgreement.PrivateKey()   // fresh per connection, fixed before hello
    let name: String
    let mode: Hello.Mode
    private(set) var helloBytes = Data()
    private(set) var cipher: FrameCipher?
    private(set) var sas: String?
    private(set) var macStaticKey: Data?

    init(name: String = "iPhone 15 Pro", mode: Hello.Mode, staticKey: Curve25519.KeyAgreement.PrivateKey = .init()) {
        self.name = name; self.mode = mode; self.staticKey = staticKey
    }

    var publicKey: Data { staticKey.publicKey.rawRepresentation }

    /// ① hello. The exact bytes sent are kept for `th`.
    func hello(v: Int = 1) -> Inbound {
        let commit = Handshake.commitment(staticPublicKey: staticKey.publicKey,
                                          ephemeralPublicKey: ephemeralKey.publicKey)
        helloBytes = try! Hello(v: v, mode: mode, name: name, commit: commit).encode()
        return .text(String(decoding: helloBytes, as: UTF8.self))
    }

    /// ② check hello_ack (§4.3), ③ build reveal, derive keys (§4.5). Returns the reveal frame.
    func reveal(after helloAckText: String) throws -> Inbound {
        let ackBytes = Data(helloAckText.utf8)
        let ack = try HelloAck.decode(ackBytes)
        guard ack.v == 1, Handshake.isCanonical(ack.s), Handshake.isCanonical(ack.e) else { throw WireError.invalidValue }
        let macStatic = try Curve25519.KeyAgreement.PublicKey(rawRepresentation: ack.s)
        guard ack.id == Handshake.macId(staticPublicKey: macStatic) else { throw WireError.invalidValue }
        let keys = try Handshake.derive(
            isInitiator: true, localStatic: staticKey, localEphemeral: ephemeralKey,
            remoteStatic: macStatic,
            remoteEphemeral: try Curve25519.KeyAgreement.PublicKey(rawRepresentation: ack.e),
            helloBytes: helloBytes, helloAckBytes: ackBytes)
        cipher = FrameCipher(sendKey: keys.initiatorToResponder, receiveKey: keys.responderToInitiator)
        sas = keys.sas
        macStaticKey = ack.s
        let reveal = try Reveal(s: staticKey.publicKey.rawRepresentation, e: ephemeralKey.publicKey.rawRepresentation).encode()
        return .text(String(decoding: reveal, as: UTF8.self))
    }

    /// ④ and every later control message: encrypted binary frames (iPhone -> Mac).
    func send(_ m: ControlMessage) -> Inbound { .binary(try! cipher!.seal(m.encode())) }
    func confirm() -> Inbound { send(.confirm) }

    /// Decrypts a Mac -> iPhone frame.
    func open(_ frame: Data) throws -> MacMessage { try MacMessage.decode(try cipher!.open(frame)) }
}

extension Session {
    /// Sends one control message from `p` and decrypts the single reply frame (nil if none).
    func receive(p: FakePhone, _ m: ControlMessage) -> MacMessage? {
        let out = receive(p.send(m))
        guard let f = out.compactMap({ if case .sendBinary(let d) = $0 { return d } else { return nil } }).first
        else { return nil }
        return try? p.open(f)
    }
}

final class SessionTests: XCTestCase {
    /// Wall clock (pairedAt/lastSeen) and monotonic clock (timeouts, rate limits) move separately.
    private var t = Date(timeIntervalSince1970: 50_000)
    private var mono: TimeInterval = 50_000
    private func advance(_ s: TimeInterval) { t += s; mono += s }
    private var trust: InMemoryTrustStore!
    private var arbiter: Arbiter!
    private let macKey = Curve25519.KeyAgreement.PrivateKey()

    override func setUp() {
        trust = InMemoryTrustStore()
        arbiter = Arbiter(now: { [unowned self] in self.mono })
    }

    private func makeSession(permission: @escaping () -> Bool = { true }) -> Session {
        Session(macName: "MacBook Pro", identity: macKey, trust: trust, arbiter: arbiter,
                now: { [unowned self] in self.t }, uptime: { [unowned self] in self.mono },
                permissionGranted: permission)
    }

    private func texts(_ out: [Outbound]) -> [String] {
        out.compactMap { if case .sendText(let s) = $0 { return s } else { return nil } }
    }
    private func binaries(_ out: [Outbound]) -> [Data] {
        out.compactMap { if case .sendBinary(let d) = $0 { return d } else { return nil } }
    }
    private func plaintextError(_ out: [Outbound]) -> [String: Any]? {
        guard let s = texts(out).first else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any]
    }

    /// hello -> hello_ack -> reveal. Returns the outputs of the reveal step.
    @discardableResult
    private func handshake(_ s: Session, _ p: FakePhone) throws -> [Outbound] {
        let ack = s.receive(p.hello())
        guard let ackText = texts(ack).first, ack.count == 1 else { XCTFail("no hello_ack: \(ack)"); return [] }
        return s.receive(try p.reveal(after: ackText))
    }

    private func pairDevice(_ p: FakePhone) throws {
        try trust.add(TrustedDevice(id: Handshake.macId(staticPublicKey: p.staticKey.publicKey),
                                    name: p.name, publicKey: p.publicKey, pairedAt: t))
    }

    /// Full resume to ACTIVE. Returns the session.
    private func connectedResume(_ p: FakePhone) throws -> Session {
        let s = makeSession()
        try handshake(s, p)
        let out = s.receive(p.confirm())
        XCTAssertEqual(try p.open(binaries(out)[0]), .connected(name: "MacBook Pro", os: "macos"))
        return s
    }

    func test_sendClipboardOnlyWhenActiveAndFits() throws {
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = makeSession()
        XCTAssertEqual(s.sendClipboard("x"), [], "not active yet")
        try handshake(s, p)
        _ = try p.open(binaries(s.receive(p.confirm()))[0])   // connected
        let out = s.sendClipboard("hello")
        XCTAssertEqual(try p.open(binaries(out)[0]), .clipboardSync("hello"))
        XCTAssertEqual(s.sendClipboard(String(repeating: "x", count: 70_000)), [], "over-size is skipped, not truncated")
        XCTAssertEqual(try p.open(binaries(s.sendClipboard("again"))[0]), .clipboardSync("again"), "still usable")
    }

    // MARK: pairing

    func test_pairApprovedThenConnected() throws {
        let s = makeSession(); let p = FakePhone(mode: .pair)
        XCTAssertEqual(try handshake(s, p), [])
        let out = s.receive(p.confirm())
        XCTAssertEqual(out, [.confirmed, .requestApproval(deviceName: "iPhone 15 Pro", sas: p.sas!)])
        let done = s.approvalDecided(true)
        let frames = binaries(done)
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(try p.open(frames[0]), .pairResult(approved: true, reason: nil))
        XCTAssertEqual(try p.open(frames[1]), .connected(name: "MacBook Pro", os: "macos"))
        XCTAssertTrue(done.contains(.deviceConnected(name: "iPhone 15 Pro")))
        XCTAssertFalse(done.contains(.close))
        let stored = trust.device(publicKey: p.publicKey)
        XCTAssertEqual(stored?.name, "iPhone 15 Pro")
        XCTAssertEqual(stored?.id, Handshake.macId(staticPublicKey: p.staticKey.publicKey))
        XCTAssertEqual(arbiter.activeDeviceName, "iPhone 15 Pro")
        XCTAssertEqual(s.deviceId, stored?.id)
        XCTAssertFalse(done.contains(.cancelApproval))
        // In-flight pairing slot is freed once the dialog closes.
        if case .admit(let tok) = arbiter.beginPairing() { arbiter.endPairing(tok) } else { XCTFail("pair slot not freed") }
    }

    func test_pairDeniedClosesAndRecordsDenial() throws {
        let s = makeSession(); let p = FakePhone(mode: .pair)
        try handshake(s, p)
        _ = s.receive(p.confirm())
        let out = s.approvalDecided(false)
        XCTAssertEqual(try p.open(binaries(out)[0]), .pairResult(approved: false, reason: "denied"))
        XCTAssertEqual(out.last, .close)
        XCTAssertFalse(out.contains(.cancelApproval), "the user already closed the dialog by deciding")
        XCTAssertNil(trust.device(publicKey: p.publicKey))
        XCTAssertNil(s.deviceId)
        arbiter.recordDenial(publicKey: p.publicKey)
        arbiter.recordDenial(publicKey: p.publicKey)
        XCTAssertFalse(arbiter.canRequestPairing(publicKey: p.publicKey), "session should have recorded the first denial")
    }

    func test_pairTimesOutAfter60s() throws {
        let s = makeSession(); let p = FakePhone(mode: .pair)
        try handshake(s, p)
        _ = s.receive(p.confirm())
        advance(61)
        let out = s.tick()
        XCTAssertEqual(try p.open(binaries(out)[0]), .pairResult(approved: false, reason: "timeout"))
        XCTAssertTrue(out.contains(.cancelApproval))
        XCTAssertEqual(out.last, .close)
        XCTAssertEqual(s.approvalDecided(true), [], "late decision after timeout is ignored")
    }

    func test_approvalTimeoutIgnoresWallClockJumps() throws {
        let s = makeSession(); let p = FakePhone(mode: .pair)
        try handshake(s, p)
        _ = s.receive(p.confirm())
        t += 3600   // wall clock jumps forward: no early timeout
        XCTAssertEqual(s.tick(), [])
        t -= 7200   // and backwards: the 60s still elapse
        mono += 60
        XCTAssertEqual(try p.open(binaries(s.tick())[0]), .pairResult(approved: false, reason: "timeout"))
    }

    func test_approvalTimeoutStartsAtDialog() throws {
        let s = makeSession(); let p = FakePhone(mode: .pair)
        try handshake(s, p)
        advance(50)   // slow handshake (server-side 5s limit is not Session's job)
        XCTAssertEqual(s.tick(), [])
        _ = s.receive(p.confirm())
        advance(59)
        XCTAssertEqual(s.tick(), [])
        advance(1)
        XCTAssertEqual(try p.open(binaries(s.tick())[0]), .pairResult(approved: false, reason: "timeout"))
    }

    func test_pairRateLimitedPerKey() throws {
        let p0 = FakePhone(mode: .pair)
        for _ in 0..<3 { arbiter.recordDenial(publicKey: p0.publicKey) }
        let s = makeSession(); let p = FakePhone(mode: .pair, staticKey: p0.staticKey)
        try handshake(s, p)
        let out = s.receive(p.confirm())
        XCTAssertEqual(try p.open(binaries(out)[0]), .pairResult(approved: false, reason: "rate_limited"))
        XCTAssertEqual(out.last, .close)
        XCTAssertFalse(out.contains { if case .requestApproval = $0 { return true } else { return false } })
    }

    func test_phoneDisconnectDuringApprovalCancelsDialog() throws {
        let s = makeSession(); let p = FakePhone(mode: .pair)
        try handshake(s, p)
        _ = s.receive(p.confirm())
        XCTAssertEqual(s.receive(.closed), [.cancelApproval])
        if case .admit = arbiter.beginPairing() {} else { XCTFail("pair slot not freed on disconnect") }
    }

    func test_trustStoreFailureDoesNotReportSuccess() throws {
        final class FailingStore: TrustStore {
            func device(publicKey: Data) -> TrustedDevice? { nil }
            func add(_ d: TrustedDevice) throws { throw NSError(domain: "test", code: 1) }
            func remove(id: String) throws {}
            func all() -> [TrustedDevice] { [] }
            func touch(id: String, at: Date) throws {}
        }
        let s = Session(macName: "MacBook Pro", identity: macKey, trust: FailingStore(), arbiter: arbiter,
                        now: { [unowned self] in self.t }, uptime: { [unowned self] in self.mono })
        let p = FakePhone(mode: .pair)
        try handshake(s, p)
        _ = s.receive(p.confirm())
        let out = s.approvalDecided(true)
        XCTAssertEqual(out.last, .close)
        XCTAssertFalse(out.contains(.cancelApproval))
        XCTAssertTrue(out.contains(.pairingStoreFailed), "the user must learn the approval was not saved")
        for f in binaries(out) {
            XCTAssertNotEqual(try p.open(f), .pairResult(approved: true, reason: nil))
        }
        XCTAssertNil(arbiter.activeDeviceName)
    }

    // MARK: pairing budget (§4.2 step 4)

    func test_busyPairingWhenAnotherPairInFlight() throws {
        let s1 = makeSession(); let p1 = FakePhone(mode: .pair)
        XCTAssertEqual(texts(s1.receive(p1.hello())).count, 1)
        let s2 = makeSession(); let p2 = FakePhone(mode: .pair)
        let out = s2.receive(p2.hello())
        XCTAssertEqual(plaintextError(out)?["code"] as? String, "busy_pairing")
        XCTAssertEqual(out.last, .close)
        // resume is not subject to the pairing budget
        let s3 = makeSession(); let p3 = FakePhone(mode: .resume)
        XCTAssertNotNil(try? HelloAck.decode(Data(texts(s3.receive(p3.hello()))[0].utf8)))
    }

    func test_pairingLimitedAfterBudget() throws {
        for _ in 0..<10 {
            let s = makeSession()
            XCTAssertNotNil(try? HelloAck.decode(Data(texts(s.receive(FakePhone(mode: .pair).hello()))[0].utf8)))
            XCTAssertEqual(s.receive(.closed), [])   // dropped before confirm: slot freed, budget spent
            advance(1)
        }
        let out = makeSession().receive(FakePhone(mode: .pair).hello())
        XCTAssertEqual(plaintextError(out)?["code"] as? String, "pairing_limited")
        XCTAssertEqual(out.last, .close)
    }

    // MARK: resume

    func test_resumeKnownDeviceConnectsWithoutApproval() throws {
        let p = FakePhone(mode: .resume)
        try pairDevice(p)
        let s = makeSession()
        try handshake(s, p)
        let out = s.receive(p.confirm())
        XCTAssertEqual(try p.open(binaries(out)[0]), .connected(name: "MacBook Pro", os: "macos"))
        XCTAssertEqual(out, [.confirmed, out[1], .deviceConnected(name: "iPhone 15 Pro")])
        XCTAssertNotNil(trust.device(publicKey: p.publicKey)?.lastSeen)
        XCTAssertEqual(arbiter.activeDeviceName, "iPhone 15 Pro")
    }

    func test_resumeUsesStoredName() throws {
        let p = FakePhone(name: "Renamed Phone", mode: .resume)
        try trust.add(TrustedDevice(id: Handshake.macId(staticPublicKey: p.staticKey.publicKey),
                                    name: "Stored Name", publicKey: p.publicKey, pairedAt: t))
        let s = makeSession()
        try handshake(s, p)
        let out = s.receive(p.confirm())
        XCTAssertTrue(out.contains(.deviceConnected(name: "Stored Name")), "\(out)")
        XCTAssertEqual(arbiter.activeDeviceName, "Stored Name")
        XCTAssertEqual(s.deviceId, Handshake.macId(staticPublicKey: p.staticKey.publicKey))
        // A second device sees the stored name as the busy holder.
        let pb = FakePhone(name: "iPhone B", mode: .resume); try pairDevice(pb)
        let sb = makeSession()
        try handshake(sb, pb)
        XCTAssertEqual(try pb.open(binaries(sb.receive(pb.confirm()))[0]), .busy(holder: "Stored Name"))
    }

    func test_resumeUnknownDeviceGetsNotPaired() throws {
        let p = FakePhone(mode: .resume)
        let s = makeSession()
        try handshake(s, p)
        let out = s.receive(p.confirm())
        XCTAssertEqual(try p.open(binaries(out)[0]), .error(code: "not_paired"))
        XCTAssertEqual(out.last, .close)
        XCTAssertNil(arbiter.activeDeviceName)
    }

    func test_revokedDeviceGetsNotPairedOnNextResume() throws {
        let p = FakePhone(mode: .resume)
        try pairDevice(p)
        let s1 = try connectedResume(p)
        XCTAssertEqual(s1.receive(.closed), [.deviceDisconnected])
        try trust.remove(id: Handshake.macId(staticPublicKey: p.staticKey.publicKey))
        let p2 = FakePhone(mode: .resume, staticKey: p.staticKey)
        let s2 = makeSession()
        try handshake(s2, p2)
        let out = s2.receive(p2.confirm())
        XCTAssertEqual(try p2.open(binaries(out)[0]), .error(code: "not_paired"))
        XCTAssertEqual(out.last, .close)
    }

    func test_busyThenTakeoverKicksPrevious() throws {
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let pb = FakePhone(name: "iPhone B", mode: .resume); try pairDevice(pb)
        let sa = try connectedResume(pa)
        let sb = makeSession()
        try handshake(sb, pb)
        let busy = sb.receive(pb.confirm())
        XCTAssertEqual(try pb.open(binaries(busy)[0]), .busy(holder: "iPhone A"))
        XCTAssertFalse(busy.contains(.close))
        let out = sb.receive(pb.send(.takeover))
        XCTAssertEqual(out.first, .kickSession(sa.id))
        XCTAssertEqual(try pb.open(binaries(out)[0]), .connected(name: "MacBook Pro", os: "macos"))
        XCTAssertTrue(out.contains(.deviceConnected(name: "iPhone B")))
        XCTAssertEqual(arbiter.activeDeviceName, "iPhone B")
        // The server relays the kick to A's session.
        let kicked = sa.takenOver()
        XCTAssertEqual(try pa.open(binaries(kicked)[0]), .error(code: "taken_over"))
        XCTAssertEqual(kicked.last, .close)
        XCTAssertEqual(sa.receive(.closed), [])
        XCTAssertEqual(arbiter.activeDeviceName, "iPhone B", "kicked session must not release the new holder's slot")
    }

    func test_sameDeviceReconnectTakesOverSilently() throws {
        // §4.7/§4.8: the phone lost Wi-Fi; its old ACTIVE session still holds the slot when it resumes.
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let stale = try connectedResume(pa)
        let again = FakePhone(name: "iPhone A", mode: .resume, staticKey: pa.staticKey)
        let s2 = makeSession()
        try handshake(s2, again)
        let out = s2.receive(again.confirm())
        XCTAssertEqual(out.first, .confirmed)
        XCTAssertTrue(out.contains(.kickSession(stale.id)), "\(out)")
        let frames = binaries(out)
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(try again.open(frames[0]), .connected(name: "MacBook Pro", os: "macos"), "never busy")
        XCTAssertTrue(out.contains(.deviceConnected(name: "iPhone A")))
        XCTAssertFalse(out.contains(.close))
        // The server relays the kick: the stale session gets taken_over + close, and no .deviceDisconnected.
        let kicked = stale.takenOver()
        XCTAssertEqual(try pa.open(binaries(kicked)[0]), .error(code: "taken_over"))
        XCTAssertEqual(kicked.last, .close)
        XCTAssertFalse(kicked.contains(.deviceDisconnected))
        XCTAssertEqual(stale.receive(.closed), [])
        XCTAssertEqual(arbiter.activeDeviceName, "iPhone A")
        // The new session owns the slot: a different device is busy, and closing it frees the slot.
        let pb = FakePhone(name: "iPhone B", mode: .resume); try pairDevice(pb)
        let sb = makeSession(); try handshake(sb, pb)
        XCTAssertEqual(try pb.open(binaries(sb.receive(pb.confirm()))[0]), .busy(holder: "iPhone A"))
        XCTAssertEqual(s2.receive(.closed), [.deviceDisconnected])
        XCTAssertNil(arbiter.activeDeviceName)
    }

    func test_differentDeviceStillGetsBusy() throws {
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let pb = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pb)   // same name, different key
        let sa = try connectedResume(pa)
        let sb = makeSession(); try handshake(sb, pb)
        let out = sb.receive(pb.confirm())
        XCTAssertEqual(try pb.open(binaries(out)[0]), .busy(holder: "iPhone A"))
        XCTAssertFalse(out.contains { if case .kickSession = $0 { return true } else { return false } })
        XCTAssertFalse(out.contains { if case .deviceConnected = $0 { return true } else { return false } })
        XCTAssertEqual(sa.receive(p: pa, .ping), .pong, "the holder is untouched")
    }

    func test_samePhonePairingAgainWhileActiveTakesOverSilently() throws {
        // Re-pairing an already trusted phone (same key) while its old session is ACTIVE: no busy either.
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let stale = try connectedResume(pa)
        let p2 = FakePhone(name: "iPhone A", mode: .pair, staticKey: pa.staticKey)
        let s2 = makeSession(); try handshake(s2, p2)
        _ = s2.receive(p2.confirm())
        let out = s2.approvalDecided(true)
        XCTAssertTrue(out.contains(.kickSession(stale.id)))
        let frames = binaries(out)
        XCTAssertEqual(try p2.open(frames[0]), .pairResult(approved: true, reason: nil))
        XCTAssertEqual(try p2.open(frames[1]), .connected(name: "MacBook Pro", os: "macos"))
    }

    func test_revokedWhileBusyCannotTakeOver() throws {
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let pb = FakePhone(name: "iPhone B", mode: .resume); try pairDevice(pb)
        _ = try connectedResume(pa)
        let sb = makeSession()
        try handshake(sb, pb)
        XCTAssertEqual(try pb.open(binaries(sb.receive(pb.confirm()))[0]), .busy(holder: "iPhone A"))
        try trust.remove(id: Handshake.macId(staticPublicKey: pb.staticKey.publicKey))
        let out = sb.receive(pb.send(.takeover))
        XCTAssertEqual(try pb.open(binaries(out)[0]), .error(code: "not_paired"))
        XCTAssertEqual(out.last, .close)
        XCTAssertFalse(out.contains { if case .kickSession = $0 { return true } else { return false } })
        XCTAssertEqual(arbiter.activeDeviceName, "iPhone A")
    }

    func test_revokedClosesActiveSessionAndFreesSlot() throws {
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = try connectedResume(p)
        XCTAssertEqual(s.revoked(), [.close, .deviceDisconnected])
        XCTAssertNil(arbiter.activeDeviceName)
        XCTAssertEqual(s.receive(p.send(.mouseMove(dx: 1, dy: 1))), [])
        XCTAssertEqual(s.receive(.closed), [])
        XCTAssertEqual(s.revoked(), [])
    }

    func test_busyTimesOutAfter60s() throws {
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let pb = FakePhone(name: "iPhone B", mode: .resume); try pairDevice(pb)
        _ = try connectedResume(pa)
        let sb = makeSession()
        try handshake(sb, pb)
        _ = sb.receive(pb.confirm())
        advance(59)
        XCTAssertEqual(sb.tick(), [])
        advance(1)
        XCTAssertEqual(sb.tick(), [.close])
    }

    func test_busyNonTakeoverMessageCloses() throws {
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let pb = FakePhone(name: "iPhone B", mode: .resume); try pairDevice(pb)
        _ = try connectedResume(pa)
        let sb = makeSession()
        try handshake(sb, pb)
        _ = sb.receive(pb.confirm())
        let out = sb.receive(pb.send(.mouseMove(dx: 1, dy: 1)))
        XCTAssertEqual(out.last, .close)
        XCTAssertFalse(out.contains { if case .input = $0 { return true } else { return false } })
        XCTAssertEqual(arbiter.activeDeviceName, "iPhone A")
    }

    func test_appLevelPingBeforeConnectedIsProtocolError() throws {
        // §6.2/§8.2: only WebSocket-level ping is allowed before `connected`.
        let s = makeSession(); let p = FakePhone(mode: .pair)
        try handshake(s, p); _ = s.receive(p.confirm())   // AWAIT_APPROVAL
        let out = s.receive(p.send(.ping))
        XCTAssertEqual(try p.open(binaries(out)[0]), .error(code: "protocol_error"))
        XCTAssertEqual(out.last, .close)
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let pb = FakePhone(name: "iPhone B", mode: .resume); try pairDevice(pb)
        _ = try connectedResume(pa)
        let sb = makeSession(); try handshake(sb, pb)
        _ = try pb.open(binaries(sb.receive(pb.confirm()))[0])   // busy
        let busyOut = sb.receive(pb.send(.ping))
        XCTAssertEqual(try pb.open(binaries(busyOut)[0]), .error(code: "protocol_error"))
        XCTAssertEqual(busyOut.last, .close)
    }

    // MARK: ACTIVE

    func test_controlMessageBecomesInput() throws {
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = try connectedResume(p)
        XCTAssertEqual(s.receive(p.send(.mouseMove(dx: 3, dy: -4))), [.input([.move(dx: 3, dy: -4)])])
        let pong = s.receive(p.send(.ping))
        XCTAssertEqual(try p.open(binaries(pong)[0]), .pong)
        XCTAssertEqual(s.receive(p.send(.clipboardSync("hi"))), [.clipboardFromPhone("hi")])
        // §6.2: in ACTIVE an invalid value is ignored, connection stays open
        XCTAssertEqual(s.receive(p.send(.keyPress("no_such_key"))), [])
        XCTAssertEqual(s.receive(p.send(.mouseClick(.left))), [.input([.click(.left, count: 1)])])
    }

    func test_permissionMissingSentOnceRightAfterConnected() throws {
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = makeSession(permission: { false })
        try handshake(s, p)
        let out = s.receive(p.confirm())
        let frames = binaries(out)
        XCTAssertEqual(frames.count, 2)
        XCTAssertEqual(try p.open(frames[0]), .connected(name: "MacBook Pro", os: "macos"))
        XCTAssertEqual(try p.open(frames[1]), .error(code: "mac_permission_missing"))
        XCTAssertFalse(out.contains(.close), "non-closing")
        // Already told: 120 Hz input is dropped silently, not answered once per message.
        for _ in 0..<5 { XCTAssertEqual(s.receive(p.send(.mouseMove(dx: 1, dy: 1))), []) }
        XCTAssertEqual(s.receive(p: p, .ping), .pong, "still open")
    }

    func test_permissionMissingSentOncePerChange() throws {
        var granted = true
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = makeSession(permission: { granted })
        try handshake(s, p)
        let connected = binaries(s.receive(p.confirm()))
        XCTAssertEqual(connected.count, 1, "connected only")
        XCTAssertEqual(try p.open(connected[0]), .connected(name: "MacBook Pro", os: "macos"))
        // Lost: input arriving before the server relays the change still tells the phone, once.
        granted = false
        let first = s.receive(p.send(.mouseMove(dx: 1, dy: 1)))
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(try p.open(binaries(first)[0]), .error(code: "mac_permission_missing"))
        XCTAssertEqual(s.permissionChanged(false), [], "already notified for this change")
        XCTAssertEqual(s.receive(p.send(.mouseMove(dx: 1, dy: 1))), [])
        // Back: one mac_permission_ok, then input flows again.
        granted = true
        let ok = s.permissionChanged(true)
        XCTAssertEqual(ok.count, 1)
        XCTAssertEqual(try p.open(binaries(ok)[0]), .macPermissionOk)
        XCTAssertEqual(s.permissionChanged(true), [])
        XCTAssertEqual(s.receive(p.send(.mouseMove(dx: 2, dy: 2))), [.input([.move(dx: 2, dy: 2)])])
        // Lost again, relayed by the server first: one missing, then silence.
        granted = false
        let missing = s.permissionChanged(false)
        XCTAssertEqual(try p.open(binaries(missing)[0]), .error(code: "mac_permission_missing"))
        XCTAssertFalse(missing.contains(.close))
        XCTAssertEqual(s.receive(p.send(.mouseMove(dx: 1, dy: 1))), [])
        XCTAssertEqual(s.permissionChanged(false), [])
    }

    func test_permissionChangedOnlyMattersWhenActive() throws {
        let s = makeSession(permission: { false })
        XCTAssertEqual(s.permissionChanged(false), [])
        XCTAssertEqual(s.permissionChanged(true), [])
        let pa = FakePhone(name: "iPhone A", mode: .resume); try pairDevice(pa)
        let pb = FakePhone(name: "iPhone B", mode: .resume); try pairDevice(pb)
        _ = try connectedResume(pa)
        let sb = makeSession(permission: { false })
        try handshake(sb, pb)
        XCTAssertEqual(binaries(sb.receive(pb.confirm())).count, 1, "busy only, no permission notice before ACTIVE")
        XCTAssertEqual(sb.permissionChanged(false), [])
    }

    func test_activeConfirmAgainIsProtocolError() throws {
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = try connectedResume(p)
        let out = s.receive(p.send(.confirm))
        XCTAssertEqual(try p.open(binaries(out)[0]), .error(code: "protocol_error"))
        XCTAssertEqual(Array(out.suffix(2)), [.close, .deviceDisconnected])
        XCTAssertNil(arbiter.activeDeviceName)
    }

    func test_textFrameAfterHandshakeCloses() throws {
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = try connectedResume(p)
        XCTAssertEqual(s.receive(.text("{\"type\":\"ping\"}")), [.close, .deviceDisconnected])
        XCTAssertNil(arbiter.activeDeviceName)
    }

    func test_replayedFrameCloses() throws {
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = try connectedResume(p)
        let frame = p.send(.ping)
        _ = s.receive(frame)
        XCTAssertEqual(s.receive(frame), [.close, .deviceDisconnected])
    }

    // MARK: handshake rejection

    func test_versionMismatchIsRejectedInPlaintext() {
        let out = makeSession().receive(FakePhone(mode: .pair).hello(v: 2))
        let e = plaintextError(out)
        XCTAssertEqual(e?["type"] as? String, "error")
        XCTAssertEqual(e?["code"] as? String, "version_mismatch")
        XCTAssertEqual(e?["min"] as? Int, 1)
        XCTAssertEqual(out.last, .close)
    }

    func test_garbageBeforeHandshakeCloses() {
        for garbage: Inbound in [.text("not json"), .text("{\"type\":\"reveal\"}"), .binary(Data([1, 2, 3])),
                                 .text(#"{"type":"hello","v":1,"mode":"pair","name":"","commit":"x"}"#)] {
            let out = makeSession().receive(garbage)
            XCTAssertEqual(plaintextError(out)?["code"] as? String, "protocol_error", "\(garbage)")
            XCTAssertEqual(out.last, .close)
        }
    }

    func test_helloNameLengthIsUTF16() {
        // §4.1: 1..64 UTF-16 code units (Dart String.length), not graphemes.
        let ok = makeSession().receive(FakePhone(name: String(repeating: "🍎", count: 32), mode: .resume).hello())
        XCTAssertNotNil(try? HelloAck.decode(Data(texts(ok)[0].utf8)))
        let long = makeSession().receive(FakePhone(name: String(repeating: "🍎", count: 33), mode: .resume).hello())
        XCTAssertEqual(plaintextError(long)?["code"] as? String, "protocol_error")
        XCTAssertEqual(long.last, .close)
    }

    func test_helloNameThatSanitizesToEmptyIsProtocolError() {
        let out = makeSession().receive(FakePhone(name: "\u{202E}\u{200B}", mode: .pair).hello())
        XCTAssertEqual(plaintextError(out)?["code"] as? String, "protocol_error")
    }

    func test_deviceNameIsSanitizedForDialogStorageAndBusy() throws {
        let s = makeSession(); let p = FakePhone(name: "Evil\u{202E}  \nPhone", mode: .pair)
        try handshake(s, p)
        let out = s.receive(p.confirm())
        XCTAssertEqual(out, [.confirmed, .requestApproval(deviceName: "Evil Phone", sas: p.sas!)])
        _ = s.approvalDecided(true)
        XCTAssertEqual(trust.device(publicKey: p.publicKey)?.name, "Evil Phone")
        XCTAssertEqual(arbiter.activeDeviceName, "Evil Phone")
    }

    func test_storedUnsanitizedNameIsSanitizedOnResume() throws {
        // Names stored before sanitizing existed are cleaned before display and before `busy.holder`.
        let p = FakePhone(mode: .resume)
        try trust.add(TrustedDevice(id: Handshake.macId(staticPublicKey: p.staticKey.publicKey),
                                    name: "Old\u{2066}Name", publicKey: p.publicKey, pairedAt: t))
        let s = makeSession(); try handshake(s, p)
        XCTAssertTrue(s.receive(p.confirm()).contains(.deviceConnected(name: "OldName")))
        XCTAssertEqual(arbiter.activeDeviceName, "OldName")
    }

    func test_commitmentMismatchClosesSilently() throws {
        let s = makeSession(); let p = FakePhone(mode: .pair)
        let ack = texts(s.receive(p.hello()))[0]
        _ = try p.reveal(after: ack)
        let other = Curve25519.KeyAgreement.PrivateKey().publicKey.rawRepresentation
        let forged = try Reveal(s: p.publicKey, e: other).encode()
        XCTAssertEqual(s.receive(.text(String(decoding: forged, as: UTF8.self))), [.close])
    }

    func test_nonCanonicalKeyCloses() throws {
        // u >= p: byte[0] >= 0xed, bytes 1..30 = 0xff, byte[31] = 0x7f. Commitment matches, so only §3.1 rejects it.
        let s = makeSession()
        let sKey = Curve25519.KeyAgreement.PrivateKey().publicKey.rawRepresentation
        let bad = Data([0xee] + [UInt8](repeating: 0xff, count: 30) + [0x7f])
        let commit = Data(SHA256.hash(data: sKey + bad))
        let hello = try Hello(v: 1, mode: .resume, name: "x", commit: commit).encode()
        XCTAssertEqual(texts(s.receive(.text(String(decoding: hello, as: UTF8.self)))).count, 1)
        let reveal = try Reveal(s: sKey, e: bad).encode()
        XCTAssertEqual(s.receive(.text(String(decoding: reveal, as: UTF8.self))), [.close])
    }

    func test_badConfirmClosesSilently() throws {
        let p = FakePhone(mode: .resume); try pairDevice(p)
        let s = makeSession()
        try handshake(s, p)
        XCTAssertEqual(s.receive(p.send(.ping)), [.close])  // decrypts, but not confirm
        XCTAssertNil(arbiter.activeDeviceName)
    }

    func test_textBytesHandshakeUsesExactReceivedBytes() throws {
        let p = FakePhone(name: "太郎の iPhone 🍎", mode: .pair)
        guard case .text(let helloText) = p.hello() else { return XCTFail() }
        let s = makeSession()
        let ack = s.receive(.textBytes(Data(helloText.utf8)))
        let ackText = try XCTUnwrap(texts(ack).first)
        guard case .text(let revealText) = try p.reveal(after: ackText) else { return XCTFail() }
        XCTAssertEqual(s.receive(.textBytes(Data(revealText.utf8))), [])
        // Same transcript on both sides, so confirm decrypts.
        XCTAssertEqual(s.receive(p.confirm()).first, .confirmed)
    }

    func test_invalidUTF8TextBytesCloses() {
        let s = makeSession()
        XCTAssertEqual(s.receive(.textBytes(Data([0x7b, 0xff, 0xfe, 0x7d]))), [.close])
    }

    func test_nothingVisibleBeforeConfirm() throws {
        // pair: no dialog until confirm
        let s = makeSession(); let p = FakePhone(mode: .pair)
        XCTAssertEqual(try handshake(s, p), [])
        XCTAssertEqual(s.receive(.closed), [])     // dropped before confirm: nothing to cancel
        // resume: no slot taken until confirm
        let pr = FakePhone(mode: .resume); try pairDevice(pr)
        let s2 = makeSession()
        XCTAssertEqual(try handshake(s2, pr), [])
        XCTAssertNil(arbiter.activeDeviceName)
        XCTAssertNil(trust.device(publicKey: pr.publicKey)?.lastSeen)
        XCTAssertEqual(s2.receive(.binary(Data(count: 40))), [.close])   // wrong confirm
        XCTAssertNil(arbiter.activeDeviceName)
    }
}
