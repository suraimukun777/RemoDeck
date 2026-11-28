import Foundation

public struct ModifierFlags: OptionSet, Equatable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let command = ModifierFlags(rawValue: 1 << 0)
    public static let option = ModifierFlags(rawValue: 1 << 1)
    public static let control = ModifierFlags(rawValue: 1 << 2)
    public static let shift = ModifierFlags(rawValue: 1 << 3)
    public static let function = ModifierFlags(rawValue: 1 << 4)
}

public struct KeyStroke: Equatable {
    public let keyCode: UInt16
    public let flags: ModifierFlags
    public init(keyCode: UInt16, flags: ModifierFlags = []) { self.keyCode = keyCode; self.flags = flags }
}

public enum InputCommand: Equatable {
    case move(dx: Double, dy: Double)
    case click(MouseButton, count: Int)
    case down(MouseButton)
    case up(MouseButton)
    case scroll(dx: Double, dy: Double)
    case key(KeyStroke)
    case text([String])
    case media(MediaAction)
    case missionControl
    case appSwitch
}

public enum InputTranslator {
    /// Per-message cap on |dx| / |dy|.
    public static let maxDelta = 1000.0

    public static func translate(_ m: ControlMessage) throws -> [InputCommand] {
        switch m {
        case .confirm, .takeover, .ping, .clipboardSync: return []
        case let .mouseMove(dx, dy):
            let (x, y) = try clamped(dx, dy)
            return [.move(dx: x, dy: y)]
        case let .scroll(dx, dy):
            let (x, y) = try clamped(dx, dy)
            return [.scroll(dx: x, dy: y)]
        case let .mouseClick(b): return [.click(b, count: 1)]
        case let .mouseDoubleClick(b): return [.click(b, count: 2)]
        case let .mouseDown(b): return [.down(b)]
        case let .mouseUp(b): return [.up(b)]
        case let .media(a): return [.media(a)]
        case let .textInput(t): return t.isEmpty ? [] : [.text(TextChunker.chunks(t))]
        case let .keyPress(name):
            if let s = special(name) { return [s] }
            guard let code = KeyMap.keyCode(for: name) else { throw WireError.invalidValue }
            return [.key(KeyStroke(keyCode: code))]
        case let .keyCombo(names):
            var flags: ModifierFlags = []
            var keys: [String] = []
            for n in names {
                if let f = KeyMap.modifier(for: n) { flags.insert(f) } else { keys.append(n) }
            }
            guard keys.count == 1 else { throw WireError.invalidValue }
            if let s = special(keys[0]) {
                guard flags.isEmpty else { throw WireError.invalidValue }
                return [s]
            }
            guard let code = KeyMap.keyCode(for: keys[0]) else { throw WireError.invalidValue }
            return [.key(KeyStroke(keyCode: code, flags: flags))]
        }
    }

    private static func special(_ name: String) -> InputCommand? {
        switch name {
        case "mission_control": return .missionControl
        case "app_switch": return .appSwitch
        default: return nil
        }
    }

    private static func clamped(_ dx: Double, _ dy: Double) throws -> (Double, Double) {
        guard dx.isFinite, dy.isFinite else { throw WireError.invalidValue }
        let m = maxDelta
        return (min(max(dx, -m), m), min(max(dy, -m), m))
    }
}
