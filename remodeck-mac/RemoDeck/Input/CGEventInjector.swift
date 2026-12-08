import AppKit
import CoreGraphics
import RemoDeckCore

/// Replays input on this Mac with CGEvent (needs the Accessibility permission; without it macOS
/// silently drops posted events, which is why `Session` refuses input and tells the phone
/// `mac_permission_missing` while `PermissionMonitor` reports the permission as missing).
///
/// Called on the server's serial queue only, so the held-button state needs no locking.
/// Security: nothing here logs payloads (typed text, key codes, clipboard).
final class CGEventInjector: InputInjector {
    private let source = CGEventSource(stateID: .hidSystemState)
    /// Buttons currently held by `.down`; while one is held, moves become drag events.
    private var held: Set<MouseButton> = []

    func perform(_ commands: [InputCommand]) {
        for c in commands { perform(c) }
    }

    private func perform(_ c: InputCommand) {
        switch c {
        case let .move(dx, dy): move(dx: dx, dy: dy)
        case let .click(button, count): click(button, count: count)
        case let .down(button):
            held.insert(button)
            postMouse(Self.downType(button), button: button, at: cursor(), clickState: 1)
        case let .up(button):
            held.remove(button)
            postMouse(Self.upType(button), button: button, at: cursor(), clickState: 1)
        case let .scroll(dx, dy): scroll(dx: dx, dy: dy)
        case let .key(stroke): keyStroke(stroke.keyCode, modifiers: stroke.flags)
        case let .text(chunks): text(chunks)
        case let .media(action): media(action)
        case .missionControl:
            let url = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
            DispatchQueue.main.async { NSWorkspace.shared.open(url) }
        case .appSwitch:
            // Same path as other shortcuts: Command goes down, Tab, Command comes up.
            keyStroke(48 /* kVK_Tab */, modifiers: .command)
        }
    }

    func releaseAll() {
        guard !held.isEmpty else { return }
        let p = cursor()
        for b in [MouseButton.left, .right, .middle] where held.contains(b) {
            postMouse(Self.upType(b), button: b, at: p, clickState: 1)
        }
        held.removeAll()
    }

    // MARK: - Mouse

    private func cursor() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }

    private func move(dx: Double, dy: Double) {
        let p = cursor()
        let target = Self.clamp(CGPoint(x: p.x + dx, y: p.y + dy), to: Self.desktopBounds())
        // A held button turns the move into a drag so apps see a drag gesture (selection, window move).
        let type: CGEventType
        let button: MouseButton
        if held.contains(.left) { type = .leftMouseDragged; button = .left }
        else if held.contains(.right) { type = .rightMouseDragged; button = .right }
        else if held.contains(.middle) { type = .otherMouseDragged; button = .middle }
        else { type = .mouseMoved; button = .left }
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: target,
                              mouseButton: Self.cgButton(button)) else { return }
        e.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx.rounded()))
        e.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy.rounded()))
        e.post(tap: .cghidEventTap)
    }

    private func click(_ button: MouseButton, count: Int) {
        let p = cursor()
        // A click while the same button is held (lost mouse_up) would nest down events: release first.
        if held.remove(button) != nil {
            postMouse(Self.upType(button), button: button, at: p, clickState: 1)
        }
        // Double-click: the second down/up pair carries clickState 2 so apps recognise it.
        for n in 1...max(1, min(count, 3)) {
            postMouse(Self.downType(button), button: button, at: p, clickState: Int64(n))
            postMouse(Self.upType(button), button: button, at: p, clickState: Int64(n))
        }
    }

    private func postMouse(_ type: CGEventType, button: MouseButton, at p: CGPoint, clickState: Int64) {
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: p,
                              mouseButton: Self.cgButton(button)) else { return }
        e.setIntegerValueField(.mouseEventClickState, value: clickState)
        e.post(tap: .cghidEventTap)
    }

    /// Scroll in pixels. Values are passed through unchanged, as v0.1 did (PROTOCOL.md §6.2
    /// "same meaning as v0.1"): wheel1 = dy, wheel2 = dx. A positive wheel value scrolls content
    /// the way a finger dragging down/right would with natural scrolling (content follows the
    /// finger: positive dy reveals what is above). Synthetic events are not inverted again by the
    /// system "natural scrolling" setting, so the phone decides the direction.
    private func scroll(dx: Double, dy: Double) {
        let w1 = Int32(max(min(dy.rounded(), Double(Int32.max)), Double(Int32.min)))
        let w2 = Int32(max(min(dx.rounded(), Double(Int32.max)), Double(Int32.min)))
        guard let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
                              wheel1: w1, wheel2: w2, wheel3: 0) else { return }
        e.post(tap: .cghidEventTap)
    }

    // MARK: - Keyboard

    /// A shortcut the way a real keyboard sends it: modifier keys go down, the key is pressed with
    /// the full flag set (arrows also carry fn + numeric pad, navigation/F-keys carry fn), then the
    /// modifiers come up in reverse. System shortcuts such as Ctrl+Left/Right (switch desktop)
    /// only fire with this sequence; a bare flagged keystroke is treated as a plain arrow.
    private func keyStroke(_ code: UInt16, modifiers: ModifierFlags) {
        let modifierCodes = KeyMap.modifierKeyCodes(for: modifiers)
        var held: CGEventFlags = []
        for (i, m) in modifierCodes.enumerated() {
            held.insert(Self.cgFlags(Self.flag(forModifierAt: i, of: modifiers)))
            postModifier(m, down: true, flags: held)
        }
        var flags = Self.cgFlags(modifiers)
        if KeyMap.isFunctionKey(code) { flags.insert(.maskSecondaryFn) }
        if KeyMap.isArrowKey(code) { flags.insert(.maskNumericPad) }
        key(code, flags: flags)
        for (i, m) in modifierCodes.enumerated().reversed() {
            held.remove(Self.cgFlags(Self.flag(forModifierAt: i, of: modifiers)))
            postModifier(m, down: false, flags: held)
        }
    }

    private func postModifier(_ code: UInt16, down: Bool, flags: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down) else { return }
        e.type = .flagsChanged
        e.flags = flags
        e.post(tap: .cghidEventTap)
    }

    /// The single modifier flag behind `KeyMap.modifierKeyCodes(for:)[index]` (same order).
    private static func flag(forModifierAt index: Int, of modifiers: ModifierFlags) -> ModifierFlags {
        let ordered: [ModifierFlags] = [.control, .option, .shift, .command, .function]
        return ordered.filter { modifiers.contains($0) }[index]
    }

    private func key(_ code: UInt16, flags: CGEventFlags) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(code), keyDown: down) else { return }
            e.flags = flags
            e.post(tap: .cghidEventTap)
        }
    }

    /// Each chunk is one grapheme cluster (see TextChunker) and is typed as its own keyDown/keyUp
    /// pair carrying the Unicode string: apps that read only the first character of a key event
    /// (Electron/Chromium, Java, some terminals) still get every character, and IME-free Japanese
    /// and emoji arrive intact. Posted back to back in order without delays, so even the largest
    /// message (~64 KB) takes only a short while on the server queue. The clipboard is never used.
    private func text(_ chunks: [String]) {
        for chunk in chunks {
            let units = Array(chunk.utf16)
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { return }
                e.flags = []   // do not inherit modifiers the user may be holding
                units.withUnsafeBufferPointer { buf in
                    e.keyboardSetUnicodeString(stringLength: buf.count, unicodeString: buf.baseAddress)
                }
                e.post(tap: .cghidEventTap)
            }
        }
    }

    // MARK: - Media keys

    private func media(_ action: MediaAction) {
        let keyType: Int
        switch action {
        case .playPause: keyType = 16    // NX_KEYTYPE_PLAY
        case .next: keyType = 17         // NX_KEYTYPE_NEXT
        case .previous: keyType = 18     // NX_KEYTYPE_PREVIOUS
        case .volumeUp: keyType = 0      // NX_KEYTYPE_SOUND_UP
        case .volumeDown: keyType = 1    // NX_KEYTYPE_SOUND_DOWN
        case .mute: keyType = 7          // NX_KEYTYPE_MUTE
        }
        // NSEvent is AppKit and not safe to build off the main thread (this runs on the server queue).
        // Down and up are posted together in one main-queue block, so their order is unchanged.
        DispatchQueue.main.async {
            for down in [true, false] {
                let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
                let e = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags,
                                           timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                           data1: (keyType << 16) | (down ? 0xA00 : 0xB00), data2: -1)
                e?.cgEvent?.post(tap: .cghidEventTap)
            }
        }
    }

    // MARK: - Mapping helpers

    static func cgFlags(_ f: ModifierFlags) -> CGEventFlags {
        var out: CGEventFlags = []
        if f.contains(.command) { out.insert(.maskCommand) }
        if f.contains(.option) { out.insert(.maskAlternate) }
        if f.contains(.control) { out.insert(.maskControl) }
        if f.contains(.shift) { out.insert(.maskShift) }
        if f.contains(.function) { out.insert(.maskSecondaryFn) }
        return out
    }

    private static func cgButton(_ b: MouseButton) -> CGMouseButton {
        switch b {
        case .left: return .left
        case .right: return .right
        case .middle: return .center
        }
    }

    private static func downType(_ b: MouseButton) -> CGEventType {
        switch b {
        case .left: return .leftMouseDown
        case .right: return .rightMouseDown
        case .middle: return .otherMouseDown
        }
    }

    private static func upType(_ b: MouseButton) -> CGEventType {
        switch b {
        case .left: return .leftMouseUp
        case .right: return .rightMouseUp
        case .middle: return .otherMouseUp
        }
    }

    /// Union of all active displays in global (top-left origin) coordinates, the space
    /// CGEvent locations use.
    static func desktopBounds() -> CGRect {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return CGDisplayBounds(CGMainDisplayID())
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else {
            return CGDisplayBounds(CGMainDisplayID())
        }
        return ids.prefix(Int(count)).map(CGDisplayBounds).reduce(CGRect.null) { $0.union($1) }
    }

    static func clamp(_ p: CGPoint, to r: CGRect) -> CGPoint {
        guard !r.isNull, !r.isEmpty else { return p }
        return CGPoint(x: min(max(p.x, r.minX), r.maxX - 1), y: min(max(p.y, r.minY), r.maxY - 1))
    }
}
