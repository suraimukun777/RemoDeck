import Foundation
import CryptoKit

/// What the transport hands to a `Session`.
public enum Inbound {
    case text(String)
    /// A text frame exactly as received (preferred by the server: `th` must hash these very bytes).
    case textBytes(Data)
    case binary(Data)
    case closed
}

/// What a `Session` asks its owner (server / app) to do, in order.
public enum Outbound: Equatable {
    case sendText(String)
    case sendBinary(Data)
    /// Close the WebSocket. Always the last transport action of a session.
    case close
    /// `confirm` decrypted (§4.4): the server removes this connection from the unconfirmed-handshake limiter.
    case confirmed
    case requestApproval(deviceName: String, sas: String)
    /// Close the approval dialog without a user decision (timeout, phone disconnected, protocol violation).
    case cancelApproval
    case input([InputCommand])
    case deviceConnected(name: String)
    case deviceDisconnected
    /// Takeover (§4.8), or the same device reconnecting over its own stale session (§4.7): the server
    /// must call `takenOver()` on the session with this id.
    case kickSession(UUID)
    case clipboardFromPhone(String)
    /// The user approved a pairing but the trusted-device list could not be saved; tell the user on the Mac.
    case pairingStoreFailed
}

/// Per-connection Mac state machine, PROTOCOL.md §8.1. Pure logic: no networking, clock injected.
/// Not thread-safe; the owner serializes calls per session. Never throws: every violation becomes outputs.
/// The 5s accept→confirm deadline is the server's (HandshakeLimiter); `tick()` handles the 60s approval/busy timeouts.
public final class Session {
    public static let approvalTimeout: TimeInterval = 60
    public static let busyTimeout: TimeInterval = 60
    public static let maxHandshakeTextBytes = 4096
    public static let supportedVersion = 1

    private enum State {
        case waitHello
        case waitReveal(Hello, helloBytes: Data, helloAckBytes: Data, ephemeral: Curve25519.KeyAgreement.PrivateKey)
        case waitConfirm(Hello, remoteStatic: Data, sas: String)
        case awaitApproval(Hello, remoteStatic: Data, since: TimeInterval)
        case busy(deviceName: String, remoteStatic: Data, since: TimeInterval)
        case active(deviceName: String)
        case closed
    }

    public let id: UUID
    /// `TrustedDevice.id` once the peer is known to be trusted (resume confirmed, or pairing approved).
    public private(set) var deviceId: String?
    private let macName: String
    private let identity: Curve25519.KeyAgreement.PrivateKey
    private let trust: TrustStore
    private let arbiter: Arbiter
    /// Wall clock: only for timestamps stored with a device (pairedAt, lastSeen).
    private let now: () -> Date
    /// Monotonic seconds for timeouts, so a wall-clock jump cannot stretch or cut them.
    private let uptime: () -> TimeInterval
    private let permissionGranted: () -> Bool

    private var state: State = .waitHello
    private var cipher: FrameCipher?
    private var pairingToken: Arbiter.PairingToken?
    /// The phone was sent `mac_permission_missing` and not yet `mac_permission_ok` (§6.1).
    private var phoneToldPermissionMissing = false

    public init(id: UUID = UUID(), macName: String, identity: Curve25519.KeyAgreement.PrivateKey,
                trust: TrustStore, arbiter: Arbiter, now: @escaping () -> Date = Date.init,
                uptime: @escaping () -> TimeInterval = MonotonicClock.now,
                permissionGranted: @escaping () -> Bool = { true }) {
        self.id = id; self.macName = macName; self.identity = identity
        self.trust = trust; self.arbiter = arbiter; self.now = now; self.uptime = uptime
        self.permissionGranted = permissionGranted
    }

    // MARK: - Public API

    public func receive(_ event: Inbound) -> [Outbound] {
        if case .closed = event { return transportClosed() }
        switch state {
        case .waitHello: return onHello(event)
        case let .waitReveal(hello, helloBytes, ackBytes, eph):
            return onReveal(event, hello: hello, helloBytes: helloBytes, helloAckBytes: ackBytes, ephemeral: eph)
        case let .waitConfirm(hello, remoteStatic, sas):
            return onConfirm(event, hello: hello, remoteStatic: remoteStatic, sas: sas)
        case .awaitApproval:
            // §6.2: nothing but confirm/takeover/ACTIVE messages exist; any frame here is a violation.
            return encryptedProtocolError(event)
        case let .busy(name, remoteStatic, _): return onBusy(event, deviceName: name, remoteStatic: remoteStatic)
        case let .active(name): return onActive(event, deviceName: name)
        case .closed: return []
        }
    }

    /// The user's answer in the approval dialog. Ignored unless a dialog is pending.
    public func approvalDecided(_ approved: Bool) -> [Outbound] {
        guard case let .awaitApproval(hello, remoteStatic, _) = state else { return [] }
        endPairing()
        var out: [Outbound] = []
        guard approved else {
            arbiter.recordDenial(publicKey: remoteStatic)
            send(.pairResult(approved: false, reason: PairFailureReason.denied), into: &out)
            return finish(out, cancelDialog: false)
        }
        let device = TrustedDevice(id: Self.trustedDeviceId(remoteStatic), name: hello.name,
                                   publicKey: remoteStatic, pairedAt: now())
        do {
            try trust.add(device)
        } catch {
            // No pair_result reason fits a local storage failure; close without claiming success (§7: the phone
            // treats a bare disconnect as a non-final failure and the user can retry).
            return finish(out + [.pairingStoreFailed], cancelDialog: false)
        }
        deviceId = device.id
        guard send(.pairResult(approved: true, reason: nil), into: &out) else { return out }
        return out + admit(deviceName: device.name, remoteStatic: remoteStatic)
    }

    /// Timeout checks; call periodically (e.g. every second).
    public func tick() -> [Outbound] {
        switch state {
        case let .awaitApproval(_, _, since) where uptime() - since >= Self.approvalTimeout:
            endPairing()
            var out: [Outbound] = [.cancelApproval]
            send(.pairResult(approved: false, reason: PairFailureReason.timeout), into: &out)
            return finish(out)
        case let .busy(_, _, since) where uptime() - since >= Self.busyTimeout:
            return finish([])
        default:
            return []
        }
    }

    /// Another session took over the slot (the server relays `.kickSession(id)` here). §4.8.
    /// The arbiter already belongs to the new holder, so this session does not release it.
    public func takenOver() -> [Outbound] {
        guard case .active = state else { return [] }
        var out: [Outbound] = []
        send(.error(code: ErrorCode.takenOver), into: &out)
        state = .closed
        return out.last == .close ? out : out + [.close]
    }

    /// The device was removed from the trusted list (§7 revocation). Releases the slot and closes;
    /// every later frame is ignored. The server executes this before closing the transport.
    public func revoked() -> [Outbound] {
        if case .closed = state { return [] }
        return finish([])
    }

    // MARK: - WAIT_HELLO (§4.2)

    private func onHello(_ event: Inbound) -> [Outbound] {
        guard let received = Self.textBytes(event) else { return plaintextError(ErrorCode.protocolError) }
        guard let bytes = received else { return finish([]) }   // invalid UTF-8 text frame
        guard bytes.count <= Self.maxHandshakeTextBytes else { return finish([]) }   // §2: oversize → close

        // 1. JSON, type, required fields with the right types.
        guard let o = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              o["type"] as? String == "hello",
              let vNum = o["v"] as? NSNumber, CFGetTypeID(vNum) != CFBooleanGetTypeID(),
              vNum.doubleValue == Double(vNum.intValue),
              o["mode"] is String, o["name"] is String, o["commit"] is String
        else { return plaintextError(ErrorCode.protocolError) }
        // 2. version
        guard vNum.intValue == Self.supportedVersion else {
            return plaintextError(ErrorCode.versionMismatch, min: Self.supportedVersion)
        }
        // 3. mode, commit (§3.2), name: 1...64 UTF-16 code units, not empty once sanitized (§4.1)
        guard let received = try? Hello.decode(bytes), DeviceName.isValidLength(received.name),
              case let name = DeviceName.sanitize(received.name), !name.isEmpty
        else { return plaintextError(ErrorCode.protocolError) }
        // Only the sanitized name is ever shown or stored; `th` uses `bytes`, which stay untouched.
        let hello = Hello(v: received.v, mode: received.mode, name: name, commit: received.commit)
        // 4. pairing budget, pair only. Consumed now, at hello_ack time.
        if hello.mode == .pair {
            switch arbiter.beginPairing() {
            case .admit(let token): pairingToken = token
            case .busyPairing: return plaintextError(ErrorCode.busyPairing)
            case .pairingLimited: return plaintextError(ErrorCode.pairingLimited)
            }
        }
        // 5. e_m, hello_ack
        let ephemeral = Curve25519.KeyAgreement.PrivateKey()
        let ack = HelloAck(v: Self.supportedVersion, name: macName, os: "macos",
                           id: Handshake.macId(staticPublicKey: identity.publicKey),
                           s: identity.publicKey.rawRepresentation, e: ephemeral.publicKey.rawRepresentation)
        guard let ackBytes = try? ack.encode() else { return finish([]) }
        state = .waitReveal(hello, helloBytes: bytes, helloAckBytes: ackBytes, ephemeral: ephemeral)
        return [.sendText(String(decoding: ackBytes, as: UTF8.self))]
    }

    // MARK: - WAIT_REVEAL (§4.3): every failure closes without a reply

    private func onReveal(_ event: Inbound, hello: Hello, helloBytes: Data, helloAckBytes: Data,
                          ephemeral: Curve25519.KeyAgreement.PrivateKey) -> [Outbound] {
        guard let received = Self.textBytes(event), let bytes = received else { return finish([]) }
        guard bytes.count <= Self.maxHandshakeTextBytes,
              let reveal = try? Reveal.decode(bytes),
              Handshake.isCanonical(reveal.s), Handshake.isCanonical(reveal.e),
              let sI = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: reveal.s),
              let eI = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: reveal.e),
              Handshake.commitment(staticPublicKey: sI, ephemeralPublicKey: eI) == hello.commit,
              let keys = try? Handshake.derive(isInitiator: false, localStatic: identity, localEphemeral: ephemeral,
                                                remoteStatic: sI, remoteEphemeral: eI,
                                                helloBytes: helloBytes, helloAckBytes: helloAckBytes)
        else { return finish([]) }
        cipher = FrameCipher(sendKey: keys.responderToInitiator, receiveKey: keys.initiatorToResponder)
        // e_m is dropped with the old state value; only the SAS string is kept (§4.5).
        state = .waitConfirm(hello, remoteStatic: reveal.s, sas: keys.sas)
        return []
    }

    // MARK: - WAIT_CONFIRM (§4.4, §4.7)

    private func onConfirm(_ event: Inbound, hello: Hello, remoteStatic: Data, sas: String) -> [Outbound] {
        guard case let .binary(frame) = event,
              let plain = try? cipher?.open(frame),
              (try? ControlMessage.decode(plain)) == .confirm
        else { return finish([]) }
        var out: [Outbound] = [.confirmed]
        switch hello.mode {
        case .resume:
            guard let device = trust.device(publicKey: remoteStatic) else {
                send(.error(code: ErrorCode.notPaired), into: &out)
                return finish(out)
            }
            try? trust.touch(id: device.id, at: now())   // non-fatal
            deviceId = device.id
            // The name the user approved is shown, not whatever this hello claims. Names stored before
            // sanitizing existed are cleaned here too.
            return out + admit(deviceName: DeviceName.sanitize(device.name), remoteStatic: remoteStatic)
        case .pair:
            guard arbiter.canRequestPairing(publicKey: remoteStatic) else {
                endPairing()
                send(.pairResult(approved: false, reason: PairFailureReason.rateLimited), into: &out)
                return finish(out)
            }
            state = .awaitApproval(hello, remoteStatic: remoteStatic, since: uptime())   // 60s starts at the dialog
            return out + [.requestApproval(deviceName: hello.name, sas: sas)]
        }
    }

    /// "枠が空き？" in §8.1: connected (ACTIVE) or busy (BUSY). The same device replacing its own
    /// older session counts as free (§4.7): the old session is kicked silently, never `busy`.
    private func admit(deviceName: String, remoteStatic: Data) -> [Outbound] {
        var out: [Outbound] = []
        let device = deviceId ?? Self.trustedDeviceId(remoteStatic)
        switch arbiter.requestActive(sessionId: id, deviceId: device, deviceName: deviceName) {
        case .admit:
            return activate(deviceName: deviceName)
        case .replaced(let old):
            return [.kickSession(old)] + activate(deviceName: deviceName)
        case .busy(let holder):
            guard send(.busy(holder: holder), into: &out) else { return out }
            state = .busy(deviceName: deviceName, remoteStatic: remoteStatic, since: uptime())
            return out
        }
    }

    private func activate(deviceName: String) -> [Outbound] {
        var out: [Outbound] = []
        state = .active(deviceName: deviceName)
        guard send(.connected(name: macName, os: "macos"), into: &out) else { return out }
        out.append(.deviceConnected(name: deviceName))
        // §6.1: a phone that connects while Accessibility is off learns it right away, not on its first input.
        return out + permissionNotice(granted: permissionGranted())
    }

    // MARK: - BUSY (§4.8)

    private func onBusy(_ event: Inbound, deviceName: String, remoteStatic: Data) -> [Outbound] {
        guard case let .binary(frame) = event, let plain = try? cipher?.open(frame) else { return finish([]) }
        guard (try? ControlMessage.decode(plain)) == .takeover else {
            var out: [Outbound] = []
            send(.error(code: ErrorCode.protocolError), into: &out)
            return finish(out)
        }
        // Revoked while waiting in BUSY: no takeover (Task 6 review).
        guard trust.device(publicKey: remoteStatic) != nil else {
            var out: [Outbound] = []
            send(.error(code: ErrorCode.notPaired), into: &out)
            return finish(out)
        }
        let kicked = arbiter.takeover(sessionId: id, deviceId: deviceId ?? Self.trustedDeviceId(remoteStatic),
                                      deviceName: deviceName)
        let kick: [Outbound] = kicked.map { [.kickSession($0)] } ?? []
        return kick + activate(deviceName: deviceName)
    }

    // MARK: - ACTIVE (§6.2)

    private func onActive(_ event: Inbound, deviceName: String) -> [Outbound] {
        guard case let .binary(frame) = event, let plain = try? cipher?.open(frame) else { return finish([]) }
        // After successful decryption, unknown types / invalid values are ignored (§6.2), the connection stays.
        guard let msg = try? ControlMessage.decode(plain) else { return [] }
        var out: [Outbound] = []
        switch msg {
        case .confirm, .takeover:
            send(.error(code: ErrorCode.protocolError), into: &out)
            return finish(out)
        case .ping:
            send(.pong, into: &out)
            return out
        case .clipboardSync(let text):
            return [.clipboardFromPhone(text)]
        default:
            guard let commands = try? InputTranslator.translate(msg), !commands.isEmpty else { return [] }
            // Input is dropped while Accessibility is off; the phone hears about it once per change
            // (not once per message: mouse_move arrives at ~120 Hz).
            let granted = permissionGranted()
            let notice = permissionNotice(granted: granted)
            return granted ? notice + [.input(commands)] : notice
        }
    }

    // MARK: - Accessibility permission (§6.1)

    /// Accessibility changed on the Mac (the server relays the monitor's change to every session).
    /// ACTIVE only: tells the phone once per change, `error(mac_permission_missing)` or `mac_permission_ok`.
    public func permissionChanged(_ granted: Bool) -> [Outbound] {
        guard case .active = state else { return [] }
        return permissionNotice(granted: granted)
    }

    /// Sends a notice only when `granted` differs from what the phone was last told. Never closes.
    private func permissionNotice(granted: Bool) -> [Outbound] {
        guard granted == phoneToldPermissionMissing else { return [] }
        phoneToldPermissionMissing = !granted
        var out: [Outbound] = []
        send(granted ? .macPermissionOk : .error(code: ErrorCode.macPermissionMissing), into: &out)
        return out
    }

    // MARK: - Clipboard to the phone

    /// Mac clipboard text for the ACTIVE device only. Over-size text is skipped (never truncated, and
    /// never closes the connection); nothing is sent in any other state.
    public func sendClipboard(_ text: String) -> [Outbound] {
        guard case .active = state, ClipboardSync.fits(text) else { return [] }
        var out: [Outbound] = []
        send(.clipboardSync(text), into: &out)
        return out
    }

    // MARK: - Closing

    private func transportClosed() -> [Outbound] {
        let previous = state
        cleanup()
        switch previous {
        case .awaitApproval: return [.cancelApproval]
        case .active: return [.deviceDisconnected]
        default: return []
        }
    }

    /// Appends `.close` (plus dialog/slot side effects for the state being left) and moves to CLOSED.
    /// `cancelDialog: false` when the user's own decision already closed the dialog.
    private func finish(_ out: [Outbound], cancelDialog: Bool = true) -> [Outbound] {
        if case .closed = state { return out.last == .close ? out : out + [.close] }
        let previous = state
        cleanup()
        var result = out
        if cancelDialog, case .awaitApproval = previous, !result.contains(.cancelApproval) { result.append(.cancelApproval) }
        result.append(.close)
        if case .active = previous { result.append(.deviceDisconnected) }
        return result
    }

    private func cleanup() {
        if case .active = state { arbiter.release(sessionId: id) }
        endPairing()
        state = .closed
        cipher = nil
    }

    private func endPairing() {
        if let t = pairingToken { arbiter.endPairing(t); pairingToken = nil }
    }

    // MARK: - Sending

    /// Seals and appends. On failure (oversize / counter exhausted) closes instead and returns false.
    @discardableResult
    private func send(_ m: MacMessage, into out: inout [Outbound]) -> Bool {
        guard let cipher, let frame = try? cipher.seal(m.encode()) else {
            out = finish(out)
            return false
        }
        out.append(.sendBinary(frame))
        return true
    }

    private func encryptedProtocolError(_ event: Inbound) -> [Outbound] {
        guard case let .binary(frame) = event, (try? cipher?.open(frame)) != nil else { return finish([]) }
        var out: [Outbound] = []
        send(.error(code: ErrorCode.protocolError), into: &out)
        return finish(out)
    }

    /// nil: not a text frame. .some(nil): a text frame that is not valid UTF-8.
    private static func textBytes(_ event: Inbound) -> Data?? {
        switch event {
        case .text(let s): return .some(Data(s.utf8))
        case .textBytes(let d): return .some(String(data: d, encoding: .utf8) == nil ? nil : d)
        default: return nil
        }
    }

    private func plaintextError(_ code: String, min: Int? = nil) -> [Outbound] {
        finish([.sendText(String(decoding: MacMessage.error(code: code, min: min).encode(), as: UTF8.self))])
    }

    /// `TrustedDevice.id` = macId formula applied to s_i.pub (§3.3). Same bytes as `Handshake.macId`.
    private static func trustedDeviceId(_ publicKey: Data) -> String {
        guard let key = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: publicKey) else {
            return SHA256.hash(data: publicKey).prefix(8).map { String(format: "%02x", $0) }.joined()
        }
        return Handshake.macId(staticPublicKey: key)
    }
}
