// rdclient: a command-line iPhone stand-in for manual testing (PROTOCOL.md §8.2, iPhone role).
//
//   rdclient pair <host:port> [--name Test]
//   rdclient move <host:port> <dx> <dy>          [--takeover]
//   rdclient type <host:port> <text>             [--takeover]
//   rdclient key  <host:port> <key> [<key>...]   [--takeover]   (one key → key_press, several → key_combo)
//   rdclient media <host:port> <action>          [--takeover]   (play_pause, next, previous, volume_up, volume_down, mute)
//   rdclient listen <host:port> [seconds]        [--takeover]   (prints received clipboard_sync LENGTHS, never contents)
//   (listen: set RDCLIENT_SEND=text to send a clipboard_sync first, to check there is no echo)
//   rdclient clip <host:port> <text>             [--takeover]   (sends clipboard_sync to the Mac)
//
// State (own static key + pinned Macs) lives in ~/.rdclient.json.
import Foundation
import CryptoKit
import Network
import RemoDeckCore

// MARK: - Errors / output

struct Failure: Error, CustomStringConvertible { let description: String }
func fail(_ s: String) -> Failure { Failure(description: s) }

// MARK: - Config (~/.rdclient.json)

struct PinnedMac: Codable {
    var id: String; var name: String; var publicKey: String
    /// host:port the Mac was paired at (absent in configs written before this field existed).
    var address: String?
}

struct Config: Codable {
    var staticKey: String              // base64 of the X25519 private key (raw 32 bytes)
    var name: String
    var macs: [PinnedMac]

    static let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".rdclient.json")

    static func load() throws -> Config {
        if let data = try? Data(contentsOf: url) { return try JSONDecoder().decode(Config.self, from: data) }
        let key = Curve25519.KeyAgreement.PrivateKey()
        return Config(staticKey: key.rawRepresentation.base64EncodedString(), name: "rdclient", macs: [])
    }

    func save() throws {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try enc.encode(self).write(to: Self.url, options: .atomic)
        chmod(Self.url.path, 0o600)
    }

    func privateKey() throws -> Curve25519.KeyAgreement.PrivateKey {
        guard let raw = Data(base64Encoded: staticKey) else { throw fail("corrupt staticKey in \(Self.url.path)") }
        return try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: raw)
    }
}

// MARK: - Blocking WebSocket over Network.framework

enum Frame { case text(String), binary(Data) }

final class WebSocket {
    private let conn: NWConnection
    private let queue = DispatchQueue(label: "rdclient.ws")

    init(host: String, port: UInt16, timeout: TimeInterval = 5) throws {
        let params = NWParameters.tcp
        let ws = NWProtocolWebSocket.Options()
        ws.autoReplyPing = true
        ws.maximumMessageSize = 65_536
        params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        guard let url = URL(string: "ws://\(host):\(port)/") else { throw fail("bad address") }
        conn = NWConnection(to: .url(url), using: params)

        let ready = DispatchSemaphore(value: 0)
        var err: Error?
        conn.stateUpdateHandler = { state in
            switch state {
            case .ready: ready.signal()
            case .failed(let e), .waiting(let e): err = e; ready.signal()
            default: break
            }
        }
        conn.start(queue: queue)
        guard ready.wait(timeout: .now() + timeout) == .success, err == nil else {
            conn.cancel()
            throw fail("unreachable: \(err.map { "\($0)" } ?? "timeout")")
        }
        conn.stateUpdateHandler = nil
    }

    func send(_ frame: Frame) throws {
        let opcode: NWProtocolWebSocket.Opcode
        let data: Data
        switch frame {
        case .text(let s): opcode = .text; data = Data(s.utf8)
        case .binary(let d): opcode = .binary; data = d
        }
        let ctx = NWConnection.ContentContext(identifier: "msg",
                                              metadata: [NWProtocolWebSocket.Metadata(opcode: opcode)])
        let done = DispatchSemaphore(value: 0)
        var err: Error?
        conn.send(content: data, contentContext: ctx, isComplete: true,
                  completion: .contentProcessed { e in err = e; done.signal() })
        done.wait()
        if let err { throw fail("send failed: \(err)") }
    }

    func receive(timeout: TimeInterval) throws -> Frame {
        let done = DispatchSemaphore(value: 0)
        var result: Result<Frame, Failure> = .failure(fail("timeout"))
        conn.receiveMessage { content, ctx, _, error in
            if let error { result = .failure(fail("receive failed: \(error)")) }
            else if let meta = ctx?.protocolMetadata(definition: NWProtocolWebSocket.definition)
                        as? NWProtocolWebSocket.Metadata {
                let data = content ?? Data()
                switch meta.opcode {
                case .text: result = .success(.text(String(decoding: data, as: UTF8.self)))
                case .binary: result = .success(.binary(data))
                case .close: result = .failure(fail("connection closed by Mac"))
                default: result = .failure(fail("unexpected opcode \(meta.opcode)"))
                }
            } else {
                result = .failure(fail("connection closed by Mac"))
            }
            done.signal()
        }
        guard done.wait(timeout: .now() + timeout) == .success else { close(); throw fail("timeout") }
        return try result.get()
    }

    func close() { conn.cancel() }
}

// MARK: - iPhone role (§4, §8.2)

final class PhoneSession {
    let ws: WebSocket
    let cipher: FrameCipher
    let ack: HelloAck
    let sas: String

    /// hello(commit) → hello_ack checks → reveal → derive → confirm.
    init(host: String, port: UInt16, mode: Hello.Mode, name: String,
         staticKey: Curve25519.KeyAgreement.PrivateKey, pinned: [PinnedMac]) throws {
        let eph = Curve25519.KeyAgreement.PrivateKey()   // fresh, fixed before hello
        ws = try WebSocket(host: host, port: port)

        let commit = Handshake.commitment(staticPublicKey: staticKey.publicKey, ephemeralPublicKey: eph.publicKey)
        let helloBytes = try Hello(v: 1, mode: mode, name: name, commit: commit).encode()
        try ws.send(.text(String(decoding: helloBytes, as: UTF8.self)))

        guard case .text(let ackText) = try ws.receive(timeout: 5) else { ws.close(); throw fail("expected hello_ack text frame") }
        let ackBytes = Data(ackText.utf8)
        if let err = try? MacMessage.decode(ackBytes), case let .error(code, min) = err {
            ws.close()
            throw fail("Mac refused (plaintext, unauthenticated): \(code)" + (min.map { " min=\($0)" } ?? ""))
        }
        guard let ack = try? HelloAck.decode(ackBytes), ack.v == 1,
              Handshake.isCanonical(ack.s), Handshake.isCanonical(ack.e),
              let macStatic = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: ack.s),
              let macEph = try? Curve25519.KeyAgreement.PublicKey(rawRepresentation: ack.e),
              ack.id == Handshake.macId(staticPublicKey: macStatic)
        else { ws.close(); throw fail("invalid hello_ack") }
        if mode == .resume {
            let address = "\(host):\(port)"
            // A different key at an address we paired with: the Mac's identity changed (or someone is
            // impersonating it). Refuse instead of reporting a plain "not paired".
            let pinAtAddress = pinned.first(where: { $0.address == address })
            if let p = pinAtAddress, p.publicKey != ack.s.base64EncodedString() {
                ws.close()
                throw fail("Mac の識別情報が変わりました / Mac identity changed: \(address) was paired as \(p.name) (\(p.id)), now presents \(ack.id). Refusing. Remove it from ~/.rdclient.json and pair again if this is expected.")
            }
            guard let pin = pinned.first(where: { $0.id == ack.id }) else {
                ws.close(); throw fail("not paired with Mac \(ack.id) (\(ack.name)); run `rdclient pair` first")
            }
            guard pin.publicKey == ack.s.base64EncodedString() else {
                ws.close(); throw fail("Mac の識別情報が変わりました / Mac identity changed: key differs from the pinned key. Remove it from ~/.rdclient.json and pair again.")
            }
        }
        let keys: SessionKeys
        do {
            keys = try Handshake.derive(isInitiator: true, localStatic: staticKey, localEphemeral: eph,
                                        remoteStatic: macStatic, remoteEphemeral: macEph,
                                        helloBytes: helloBytes, helloAckBytes: ackBytes)
        } catch { ws.close(); throw fail("handshake failed: \(error)") }

        let reveal = try Reveal(s: staticKey.publicKey.rawRepresentation, e: eph.publicKey.rawRepresentation).encode()
        try ws.send(.text(String(decoding: reveal, as: UTF8.self)))
        cipher = FrameCipher(sendKey: keys.initiatorToResponder, receiveKey: keys.responderToInitiator)
        self.ack = ack
        sas = keys.sas
        try send(.confirm)
    }

    func send(_ m: ControlMessage) throws { try ws.send(.binary(try cipher.seal(try m.encode()))) }

    /// §6.1 notices that never close the connection. Returns true if `m` was one (and reports it).
    static func isPermissionNotice(_ m: MacMessage) -> Bool {
        switch m {
        case .error(ErrorCode.macPermissionMissing, _):
            FileHandle.standardError.write(Data("rdclient: Mac has no Accessibility permission; input is dropped until it is granted\n".utf8))
            return true
        case .macPermissionOk:
            FileHandle.standardError.write(Data("rdclient: Mac Accessibility permission is back\n".utf8))
            return true
        default:
            return false
        }
    }

    func receive(timeout: TimeInterval) throws -> MacMessage {
        guard case .binary(let frame) = try ws.receive(timeout: timeout) else {
            ws.close(); throw fail("text frame after handshake")
        }
        do { return try MacMessage.decode(try cipher.open(frame)) }
        catch { ws.close(); throw fail("bad encrypted frame: \(error)") }
    }

    /// After pair approval / resume: wait for connected (taking over on busy if allowed).
    func awaitConnected(takeover: Bool, timeout: TimeInterval) throws {
        switch try receive(timeout: timeout) {
        case .connected(let name, _): print("connected to \(name)")
        case .busy(let holder):
            guard takeover else { ws.close(); throw fail("busy: \(holder) is using this Mac (rerun with --takeover)") }
            print("busy (\(holder)); taking over")
            try send(.takeover)
            try awaitConnected(takeover: false, timeout: timeout)
        case .error(let code, _): ws.close(); throw fail("Mac error: \(code)")
        case let other: ws.close(); throw fail("unexpected \(other)")
        }
    }
}

// MARK: - Commands

func parseAddress(_ s: String) throws -> (String, UInt16) {
    guard let i = s.lastIndex(of: ":"), let port = UInt16(s[s.index(after: i)...]) else {
        throw fail("address must be host:port")
    }
    return (String(s[..<i]), port)
}

func pair(_ addr: String, name: String?) throws {
    var config = try Config.load()
    if let name { config.name = name }
    try config.save()
    let (host, port) = try parseAddress(addr)
    let s = try PhoneSession(host: host, port: port, mode: .pair, name: config.name,
                             staticKey: try config.privateKey(), pinned: config.macs)
    let sas = s.sas
    print("Mac: \(s.ack.name) (\(s.ack.id))")
    print("Confirmation code: \(sas.prefix(3)) \(sas.suffix(3))  — check it matches the Mac, then approve there.")
    switch try s.receive(timeout: 70) {
    case .pairResult(true, _):
        config.macs.removeAll { $0.id == s.ack.id || $0.address == addr }
        config.macs.append(PinnedMac(id: s.ack.id, name: s.ack.name, publicKey: s.ack.s.base64EncodedString(),
                                     address: addr))
        try config.save()
        print("paired; saved to \(Config.url.path)")
        try s.awaitConnected(takeover: false, timeout: 10)
        s.ws.close()
    case .pairResult(false, let reason): s.ws.close(); throw fail("pairing refused: \(reason ?? "unknown")")
    case let other: s.ws.close(); throw fail("unexpected \(other)")
    }
}

func control(_ addr: String, _ message: ControlMessage, takeover: Bool) throws {
    let config = try Config.load()
    let (host, port) = try parseAddress(addr)
    let s = try PhoneSession(host: host, port: port, mode: .resume, name: config.name,
                             staticKey: try config.privateKey(), pinned: config.macs)
    try s.awaitConnected(takeover: takeover, timeout: 10)
    try s.send(message)
    // Round-trip a ping so the control message is known to be processed before closing.
    try s.send(.ping)
    while true {
        switch try s.receive(timeout: 5) {
        case .pong: s.ws.close(); print("sent"); return
        case let m where PhoneSession.isPermissionNotice(m): continue   // non-closing (§6.1)
        case .error(let code, _): s.ws.close(); throw fail("Mac error: \(code)")
        default: continue   // e.g. clipboard_sync
        }
    }
}

func listen(_ addr: String, seconds: Double, takeover: Bool) throws {
    let config = try Config.load()
    let (host, port) = try parseAddress(addr)
    let s = try PhoneSession(host: host, port: port, mode: .resume, name: config.name,
                             staticKey: try config.privateKey(), pinned: config.macs)
    try s.awaitConnected(takeover: takeover, timeout: 10)
    if let t = ProcessInfo.processInfo.environment["RDCLIENT_SEND"] { try s.send(.clipboardSync(t)); print("sent clipboard_sync: \(t.utf8.count) bytes") }
    print("listening for \(Int(seconds))s")
    fflush(stdout)
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        do {
            switch try s.receive(timeout: max(0.1, end.timeIntervalSinceNow)) {
            case .clipboardSync(let t):
                print("clipboard_sync received: \(t.utf8.count) bytes")   // lengths only
                fflush(stdout)
            case let m where PhoneSession.isPermissionNotice(m):
                break
            case .error(let code, _):
                s.ws.close(); throw fail("Mac error: \(code)")   // e.g. taken_over (final, §7)
            default:
                break
            }
        } catch let e as Failure where e.description == "timeout" {
            // receive() closes the socket on timeout: the listen window is over.
            break
        }
    }
    print("done"); s.ws.close()
}

func usage() -> Never {
    FileHandle.standardError.write(Data("""
    usage:
      rdclient pair <host:port> [--name Test]
      rdclient move <host:port> <dx> <dy> [--takeover]
      rdclient type <host:port> <text> [--takeover]
      rdclient key  <host:port> <key> [<key>...] [--takeover]
      rdclient media <host:port> <play_pause|next|previous|volume_up|volume_down|mute> [--takeover]
      rdclient listen <host:port> [seconds] [--takeover]
      rdclient clip <host:port> <text> [--takeover]

    """.utf8))
    exit(2)
}

var args = Array(CommandLine.arguments.dropFirst())
let takeover = args.contains("--takeover")
args.removeAll { $0 == "--takeover" }
var name: String?
if let i = args.firstIndex(of: "--name") {
    guard i + 1 < args.count else { usage() }
    name = args[i + 1]
    args.removeSubrange(i...(i + 1))
}
guard args.count >= 2 else { usage() }

do {
    let addr = args[1]
    switch args[0] {
    case "pair":
        try pair(addr, name: name)
    case "move":
        guard args.count == 4, let dx = Double(args[2]), let dy = Double(args[3]) else { usage() }
        try control(addr, .mouseMove(dx: dx, dy: dy), takeover: takeover)
    case "type":
        guard args.count == 3 else { usage() }
        try control(addr, .textInput(args[2]), takeover: takeover)
    case "key":
        let keys = Array(args.dropFirst(2))
        guard !keys.isEmpty else { usage() }
        try control(addr, keys.count == 1 ? .keyPress(keys[0]) : .keyCombo(keys), takeover: takeover)
    case "media":
        guard args.count == 3, let action = MediaAction(rawValue: args[2]) else { usage() }
        try control(addr, .media(action), takeover: takeover)
    case "listen":
        try listen(addr, seconds: args.count > 2 ? (Double(args[2]) ?? 10) : 10, takeover: takeover)
    case "clip":
        guard args.count == 3 else { usage() }
        try control(addr, .clipboardSync(args[2]), takeover: takeover)
    default:
        usage()
    }
} catch {
    FileHandle.standardError.write(Data("rdclient: \(error)\n".utf8))
    exit(1)
}
