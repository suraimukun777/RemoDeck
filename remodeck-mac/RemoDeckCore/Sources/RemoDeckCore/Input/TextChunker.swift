import Foundation

public enum TextChunker {
    /// Most UTF-16 units one key event's Unicode string carries (CGEventKeyboardSetUnicodeString
    /// does not reliably deliver more).
    public static let maxUTF16PerEvent = 20

    /// One chunk per grapheme cluster (Character), in order: each chunk becomes its own
    /// keyDown/keyUp pair, because many apps (Electron/Chromium, Java, some terminals) only take
    /// the first character of a multi-character key event. Emoji, surrogate pairs, combining
    /// sequences and CRLF stay intact inside one chunk. Only a pathological grapheme longer than
    /// `maxUTF16PerEvent` units (e.g. dozens of stacked combining marks) is split, at Unicode
    /// scalar boundaries, so that no part of it is dropped.
    public static func chunks(_ text: String) -> [String] {
        var out: [String] = []
        out.reserveCapacity(text.utf16.count)
        for ch in text {
            let s = String(ch)
            if s.utf16.count <= maxUTF16PerEvent {
                out.append(s)
                continue
            }
            var cur = String.UnicodeScalarView()
            var curLen = 0
            for u in ch.unicodeScalars {
                let n = UTF16.width(u)
                if curLen + n > maxUTF16PerEvent, curLen > 0 {
                    out.append(String(cur)); cur = String.UnicodeScalarView(); curLen = 0
                }
                cur.append(u); curLen += n
            }
            if curLen > 0 { out.append(String(cur)) }
        }
        return out
    }
}
