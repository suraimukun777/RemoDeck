import Foundation

public enum WireError: Error, Equatable {
    case malformed
    case unknownType
    case invalidValue
}

/// §3.2: standard base64, canonical (re-encodes identically), exactly 32 bytes.
func strictBase64Key(_ s: String) throws -> Data {
    guard let d = Data(base64Encoded: s), d.count == 32, d.base64EncodedString() == s else {
        throw WireError.invalidValue
    }
    return d
}

private func jsonObject(_ data: Data) throws -> [String: Any] {
    guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw WireError.malformed }
    return o
}

private func str(_ o: [String: Any], _ k: String) throws -> String {
    guard let s = o[k] as? String else { throw WireError.malformed }
    return s
}

/// Numbers only (not Bool, which NSNumber also bridges).
private func num(_ o: [String: Any], _ k: String) throws -> Double {
    guard let n = o[k] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { throw WireError.malformed }
    return n.doubleValue
}

/// A JSON string literal (quotes included) with correct escaping.
private func jsonString(_ s: String) -> String {
    let d = try! JSONSerialization.data(withJSONObject: s, options: [.fragmentsAllowed, .withoutEscapingSlashes])
    return String(decoding: d, as: UTF8.self)
}

private func encodeObject(_ o: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: o, options: [.withoutEscapingSlashes])
}

// MARK: - Handshake (plaintext text frames)

public struct Hello: Equatable {
    public enum Mode: String { case pair, resume }
    public let v: Int
    public let mode: Mode
    public let name: String
    public let commit: Data

    public init(v: Int, mode: Mode, name: String, commit: Data) {
        self.v = v; self.mode = mode; self.name = name; self.commit = commit
    }

    public func encode() throws -> Data {
        try encodeObject(["type": "hello", "v": v, "mode": mode.rawValue, "name": name,
                          "commit": commit.base64EncodedString()])
    }

    public static func decode(_ data: Data) throws -> Hello {
        let o = try jsonObject(data)
        guard try str(o, "type") == "hello" else { throw WireError.unknownType }
        guard let v = (o["v"] as? NSNumber).flatMap({ CFGetTypeID($0) == CFBooleanGetTypeID() ? nil : $0.intValue })
        else { throw WireError.malformed }
        guard let mode = Mode(rawValue: try str(o, "mode")) else { throw WireError.invalidValue }
        let name = try str(o, "name")
        return Hello(v: v, mode: mode, name: name, commit: try strictBase64Key(try str(o, "commit")))
    }
}

public struct HelloAck: Equatable {
    public let v: Int
    public let name: String
    public let os: String
    public let id: String
    public let s: Data
    public let e: Data

    public init(v: Int, name: String, os: String, id: String, s: Data, e: Data) {
        self.v = v; self.name = name; self.os = os; self.id = id; self.s = s; self.e = e
    }

    public func encode() throws -> Data {
        try encodeObject(["type": "hello_ack", "v": v, "name": name, "os": os, "id": id,
                          "s": s.base64EncodedString(), "e": e.base64EncodedString()])
    }

    public static func decode(_ data: Data) throws -> HelloAck {
        let o = try jsonObject(data)
        guard try str(o, "type") == "hello_ack" else { throw WireError.unknownType }
        guard let v = (o["v"] as? NSNumber).flatMap({ CFGetTypeID($0) == CFBooleanGetTypeID() ? nil : $0.intValue })
        else { throw WireError.malformed }
        return HelloAck(v: v, name: try str(o, "name"), os: try str(o, "os"), id: try str(o, "id"),
                        s: try strictBase64Key(try str(o, "s")), e: try strictBase64Key(try str(o, "e")))
    }
}

public struct Reveal: Equatable {
    public let s: Data
    public let e: Data

    public init(s: Data, e: Data) { self.s = s; self.e = e }

    public func encode() throws -> Data {
        try encodeObject(["type": "reveal", "s": s.base64EncodedString(), "e": e.base64EncodedString()])
    }

    public static func decode(_ data: Data) throws -> Reveal {
        let o = try jsonObject(data)
        guard try str(o, "type") == "reveal" else { throw WireError.unknownType }
        return Reveal(s: try strictBase64Key(try str(o, "s")), e: try strictBase64Key(try str(o, "e")))
    }
}

// MARK: - Encrypted messages

public enum MouseButton: String { case left, right, middle }

public enum MediaAction: String {
    case playPause = "play_pause", next, previous
    case volumeUp = "volume_up", volumeDown = "volume_down", mute
}

/// iPhone -> Mac (PROTOCOL.md §6.2).
public enum ControlMessage: Equatable {
    case confirm
    case takeover
    case mouseMove(dx: Double, dy: Double)
    case mouseClick(MouseButton)
    case mouseDoubleClick(MouseButton)
    case mouseDown(MouseButton)
    case mouseUp(MouseButton)
    case scroll(dx: Double, dy: Double)
    case keyPress(String)
    case keyCombo([String])
    case textInput(String)
    case media(MediaAction)
    case clipboardSync(String)
    case ping

    public static func decode(_ data: Data) throws -> ControlMessage {
        let o = try jsonObject(data)
        func button() throws -> MouseButton {
            guard let b = MouseButton(rawValue: try str(o, "button")) else { throw WireError.invalidValue }
            return b
        }
        switch try str(o, "type") {
        case "confirm": return .confirm
        case "takeover": return .takeover
        case "ping": return .ping
        case "mouse_move": return .mouseMove(dx: try num(o, "dx"), dy: try num(o, "dy"))
        case "mouse_click": return .mouseClick(try button())
        case "mouse_double_click": return .mouseDoubleClick(try button())
        case "mouse_down": return .mouseDown(try button())
        case "mouse_up": return .mouseUp(try button())
        case "scroll": return .scroll(dx: try num(o, "dx"), dy: try num(o, "dy"))
        case "key_press": return .keyPress(try str(o, "key"))
        case "key_combo":
            guard let keys = o["keys"] as? [String] else { throw WireError.malformed }
            return .keyCombo(keys)
        case "text_input": return .textInput(try str(o, "text"))
        case "media":
            guard let a = MediaAction(rawValue: try str(o, "action")) else { throw WireError.invalidValue }
            return .media(a)
        case "clipboard_sync": return .clipboardSync(try str(o, "text"))
        default: throw WireError.unknownType
        }
    }

    /// iPhone-side encoder (FakePhone in tests, rdclient).
    public func encode() throws -> Data {
        let o: [String: Any]
        switch self {
        case .confirm: o = ["type": "confirm"]
        case .takeover: o = ["type": "takeover"]
        case .ping: o = ["type": "ping"]
        case let .mouseMove(dx, dy): o = ["type": "mouse_move", "dx": dx, "dy": dy]
        case let .mouseClick(b): o = ["type": "mouse_click", "button": b.rawValue]
        case let .mouseDoubleClick(b): o = ["type": "mouse_double_click", "button": b.rawValue]
        case let .mouseDown(b): o = ["type": "mouse_down", "button": b.rawValue]
        case let .mouseUp(b): o = ["type": "mouse_up", "button": b.rawValue]
        case let .scroll(dx, dy): o = ["type": "scroll", "dx": dx, "dy": dy]
        case let .keyPress(k): o = ["type": "key_press", "key": k]
        case let .keyCombo(keys): o = ["type": "key_combo", "keys": keys]
        case let .textInput(t): o = ["type": "text_input", "text": t]
        case let .media(a): o = ["type": "media", "action": a.rawValue]
        case let .clipboardSync(t): o = ["type": "clipboard_sync", "text": t]
        }
        return try encodeObject(o)
    }
}

/// Error codes (PROTOCOL.md §7). `mac_permission_missing` is the one non-closing, non-final code (§6.1, §7).
public enum ErrorCode {
    public static let versionMismatch = "version_mismatch"
    public static let protocolError = "protocol_error"
    public static let busyPairing = "busy_pairing"
    public static let pairingLimited = "pairing_limited"
    public static let notPaired = "not_paired"
    public static let takenOver = "taken_over"
    public static let macPermissionMissing = "mac_permission_missing"
}

/// `pair_result.reason` values.
public enum PairFailureReason {
    public static let denied = "denied"
    public static let timeout = "timeout"
    public static let rateLimited = "rate_limited"
}

/// Mac -> iPhone (PROTOCOL.md §6.1, §7). `.error` is used both as a plaintext handshake error and as an encrypted message.
public enum MacMessage: Equatable {
    case connected(name: String, os: String)
    case pairResult(approved: Bool, reason: String?)
    case busy(holder: String)
    case error(code: String, min: Int? = nil)
    case pong
    case clipboardSync(String)
    /// Accessibility permission is back after `error(mac_permission_missing)` (§6.1). Non-closing.
    case macPermissionOk

    /// Hand-built so key order is the spec's and `reason` is an explicit `null` (§9.4 byte example).
    public func encode() -> Data {
        let s: String
        switch self {
        case let .connected(name, os):
            s = "{\"type\":\"connected\",\"name\":\(jsonString(name)),\"os\":\(jsonString(os))}"
        case let .pairResult(approved, reason):
            s = "{\"type\":\"pair_result\",\"approved\":\(approved),\"reason\":\(reason.map(jsonString) ?? "null")}"
        case let .busy(holder):
            s = "{\"type\":\"busy\",\"holder\":\(jsonString(holder))}"
        case let .error(code, min):
            s = "{\"type\":\"error\",\"code\":\(jsonString(code))" + (min.map { ",\"min\":\($0)" } ?? "") + "}"
        case .pong:
            s = "{\"type\":\"pong\"}"
        case let .clipboardSync(text):
            s = "{\"type\":\"clipboard_sync\",\"text\":\(jsonString(text))}"
        case .macPermissionOk:
            s = "{\"type\":\"mac_permission_ok\"}"
        }
        return Data(s.utf8)
    }

    /// iPhone-side decoder (FakePhone in tests, rdclient). Unknown fields are ignored.
    public static func decode(_ data: Data) throws -> MacMessage {
        let o = try jsonObject(data)
        switch try str(o, "type") {
        case "connected": return .connected(name: try str(o, "name"), os: try str(o, "os"))
        case "pair_result":
            guard let approved = o["approved"] as? NSNumber, CFGetTypeID(approved) == CFBooleanGetTypeID()
            else { throw WireError.malformed }
            let reason: String?
            switch o["reason"] {
            case nil, is NSNull: reason = nil
            case let r as String: reason = r
            default: throw WireError.malformed
            }
            return .pairResult(approved: approved.boolValue, reason: reason)
        case "busy": return .busy(holder: try str(o, "holder"))
        case "error":
            let min = (o["min"] as? NSNumber).flatMap { CFGetTypeID($0) == CFBooleanGetTypeID() ? nil : $0.intValue }
            return .error(code: try str(o, "code"), min: min)
        case "pong": return .pong
        case "clipboard_sync": return .clipboardSync(try str(o, "text"))
        case "mac_permission_ok": return .macPermissionOk
        default: throw WireError.unknownType
        }
    }
}
