/// iPhone display names (PROTOCOL.md §4.1); mirrors Swift `DeviceName`.
library;

const int deviceNameMaxUtf16 = 64;

/// 1..64 UTF-16 code units.
bool isValidDeviceNameLength(String s) =>
    s.isNotEmpty && s.length <= deviceNameMaxUtf16;

bool _isSpace(int c) =>
    c == 0x20 ||
    c == 0xA0 ||
    c == 0x1680 ||
    (c >= 0x2000 && c <= 0x200A) ||
    c == 0x2028 ||
    c == 0x2029 ||
    c == 0x202F ||
    c == 0x205F ||
    c == 0x3000 ||
    (c >= 0x09 && c <= 0x0D);

bool _isCc(int c) => c <= 0x1F || (c >= 0x7F && c <= 0x9F);

bool _isCf(int c) {
  if (c == 0x200D) return false; // ZWJ kept
  return c == 0x00AD ||
      (c >= 0x0600 && c <= 0x0605) ||
      c == 0x061C ||
      c == 0x06DD ||
      c == 0x070F ||
      c == 0x0890 ||
      c == 0x0891 ||
      c == 0x08E2 ||
      c == 0x180E ||
      (c >= 0x200B && c <= 0x200F) ||
      (c >= 0x202A && c <= 0x202E) ||
      (c >= 0x2060 && c <= 0x2064) ||
      (c >= 0x2066 && c <= 0x206F) ||
      c == 0xFEFF ||
      (c >= 0xFFF9 && c <= 0xFFFB) ||
      c == 0x110BD ||
      c == 0x110CD ||
      (c >= 0x13430 && c <= 0x1343F) ||
      (c >= 0x1BCA0 && c <= 0x1BCA3) ||
      (c >= 0x1D173 && c <= 0x1D17A) ||
      c == 0xE0001 ||
      (c >= 0xE0020 && c <= 0xE007F);
}

/// Removes Cc/Cf characters (except ZWJ), collapses whitespace runs to one
/// ASCII space, trims.
String sanitizeDeviceName(String s) {
  final out = StringBuffer();
  var pendingSpace = false;
  var any = false;
  for (final c in s.runes) {
    if (_isSpace(c)) {
      pendingSpace = true;
    } else if (_isCc(c) || _isCf(c)) {
      continue;
    } else {
      if (pendingSpace && any) out.write(' ');
      pendingSpace = false;
      out.writeCharCode(c);
      any = true;
    }
  }
  return out.toString();
}

/// Truncates to at most 64 UTF-16 units without splitting a surrogate pair.
String truncateDeviceName(String s) {
  if (s.length <= deviceNameMaxUtf16) return s;
  final out = StringBuffer();
  var n = 0;
  for (final c in s.runes) {
    final w = c > 0xFFFF ? 2 : 1;
    if (n + w > deviceNameMaxUtf16) break;
    out.writeCharCode(c);
    n += w;
  }
  var r = out.toString().trimRight();
  while (r.endsWith('\u200D')) {
    r = r.substring(0, r.length - 1).trimRight();
  }
  return r;
}
