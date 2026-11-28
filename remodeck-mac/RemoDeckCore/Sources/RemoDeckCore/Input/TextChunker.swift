import Foundation

public enum TextChunker {
    /// Splits on grapheme boundaries; each chunk is <= maxUTF16 UTF-16 units,
    /// except an oversized single grapheme, which goes alone.
    public static func chunks(_ text: String, maxUTF16: Int = 20) -> [String] {
        var out: [String] = []
        var cur = ""
        var curLen = 0
        for ch in text {
            let n = String(ch).utf16.count
            if curLen + n > maxUTF16, !cur.isEmpty {
                out.append(cur); cur = ""; curLen = 0
            }
            cur.append(ch); curLen += n
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}
