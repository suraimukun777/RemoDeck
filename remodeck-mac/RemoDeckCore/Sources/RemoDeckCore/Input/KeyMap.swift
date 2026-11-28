import Foundation

/// US-layout (ANSI) macOS virtual key codes. Names per PROTOCOL.md §6.3.
public enum KeyMap {
    private static let chars: [Character: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
        "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44,
        "n": 45, "m": 46, ".": 47, "`": 50,
    ]

    private static let named: [String: UInt16] = [
        "enter": 36, "tab": 48, "space": 49, "backspace": 51, "esc": 53, "escape": 53,
        "delete": 117, "home": 115, "end": 119, "page_up": 116, "page_down": 121,
        "left": 123, "right": 124, "down": 125, "up": 126,
        "cmd": 55, "super": 55, "shift": 56, "alt": 58, "opt": 58, "ctrl": 59, "fn": 63,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100,
        "f9": 101, "f10": 109, "f11": 103, "f12": 111,
    ]

    private static let modifiers: [String: ModifierFlags] = [
        "cmd": .command, "super": .command, "alt": .option, "opt": .option,
        "ctrl": .control, "shift": .shift, "fn": .function,
    ]

    public static func keyCode(for name: String) -> UInt16? {
        if name.count == 1, let c = name.lowercased().first { return chars[c] }
        return named[name]
    }

    public static func modifier(for name: String) -> ModifierFlags? { modifiers[name] }

    /// Left/right/down/up. A real keyboard sends these with the fn and numeric-pad flags set;
    /// system shortcuts such as Ctrl+Left ("move left a space") only match with those flags.
    public static func isArrowKey(_ code: UInt16) -> Bool { (123...126).contains(code) }

    /// Keys a real keyboard reports with the fn flag: arrows, navigation keys, forward delete, F-keys.
    public static func isFunctionKey(_ code: UInt16) -> Bool {
        isArrowKey(code) || functionKeys.contains(code)
    }

    private static let functionKeys: Set<UInt16> = [
        115, 119, 116, 121, 117,                                   // home end pgup pgdn fwd-delete
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111,   // F1–F12
    ]

    /// Virtual key codes of the modifier keys in `flags`, in the order they are pressed
    /// (released in reverse). Some system shortcuts ignore a stroke whose modifier was never
    /// seen going down, so the injector presses these around the stroke.
    public static func modifierKeyCodes(for flags: ModifierFlags) -> [UInt16] {
        var out: [UInt16] = []
        if flags.contains(.control) { out.append(59) }
        if flags.contains(.option) { out.append(58) }
        if flags.contains(.shift) { out.append(56) }
        if flags.contains(.command) { out.append(55) }
        if flags.contains(.function) { out.append(63) }
        return out
    }
}
