import Foundation

/// iPhone display names (`hello.name`, PROTOCOL.md §4.1): length rule and sanitizing for display/storage.
public enum DeviceName {
    public static let maxUTF16 = 64

    /// §4.1: 1...64 UTF-16 code units (what Dart's `String.length` counts), checked on the name as received.
    public static func isValidLength(_ s: String) -> Bool { (1...maxUTF16).contains(s.utf16.count) }

    /// Removes Unicode Cc and Cf characters (control, bidi overrides U+202A–202E and isolates U+2066–2069,
    /// zero-width and soft-hyphen characters…) so a name cannot spoof the approval dialog or menu, and
    /// collapses whitespace runs (tab/newline/ideographic space…) into one ASCII space, trimmed.
    /// U+200D ZERO WIDTH JOINER is kept so emoji sequences such as 👨‍👩‍👧 stay intact.
    public static func sanitize(_ s: String) -> String {
        var scalars = String.UnicodeScalarView()
        var pendingSpace = false
        for u in s.unicodeScalars {
            switch u.properties.generalCategory {
            case .spaceSeparator, .lineSeparator, .paragraphSeparator:
                pendingSpace = true
            case .control where (0x09...0x0D).contains(u.value):
                pendingSpace = true
            case .control:
                continue
            case .format where u.value != 0x200D:
                continue
            default:
                if pendingSpace, !scalars.isEmpty { scalars.append(" ") }
                pendingSpace = false
                scalars.append(u)
            }
        }
        return String(scalars)
    }
}
