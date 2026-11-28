import 'package:flutter/widgets.dart';

/// What one change of the live input field means for the Mac.
sealed class KeyOutput {
  const KeyOutput();
}

/// Committed text to send as `text_input`.
final class TextOut extends KeyOutput {
  const TextOut(this.text);
  final String text;
  @override
  bool operator ==(Object other) => other is TextOut && other.text == text;
  @override
  int get hashCode => text.hashCode;
  // Deliberately no text in toString: typed text must never end up in logs.
  @override
  String toString() => 'TextOut(len=${text.length})';
}

/// A special key to send as `key_press` (`backspace` / `enter`).
final class KeyOut extends KeyOutput {
  const KeyOut(this.key);
  final String key;
  @override
  bool operator ==(Object other) => other is KeyOut && other.key == key;
  @override
  int get hashCode => key.hashCode;
  @override
  String toString() => 'KeyOut($key)';
}

/// Turns edits of a one-character "sentinel" field into key/text events.
///
/// The field always starts as [resetValue] (just [sentinel], caret after it):
/// - while the IME is composing (`value.composing` non-empty) nothing is sent
///   and the field is left alone, so marked text is never sent;
/// - when the sentinel disappears (and nothing else is there) the user pressed
///   delete on an "empty" field -> [KeyOut] `backspace`;
/// - otherwise everything except the sentinel is committed text -> [TextOut]
///   (split into [chunk]s), and the caller resets the field to [resetValue].
///
/// Because the field is reset right after a commit, the committed text is no
/// longer in the field and cannot be re-converted or emitted a second time.
class LiveInputDiffer {
  /// Zero-width space.
  static const sentinel = '​';

  /// Upper bound for one `text_input` (UTF-16 code units). Far below the
  /// 64 KiB frame limit even when every unit becomes 3 bytes of UTF-8.
  static const maxChunkUnits = 4000;

  TextEditingValue get resetValue => const TextEditingValue(
        text: sentinel,
        selection: TextSelection.collapsed(offset: 1),
      );

  static bool _composing(TextEditingValue v) =>
      v.composing.isValid && !v.composing.isCollapsed;

  List<KeyOutput> onChanged(TextEditingValue value) {
    if (_composing(value)) return const [];
    final text = value.text;
    if (text == sentinel) return const [];
    final committed = text.replaceAll(sentinel, '');
    if (committed.isEmpty) return const [KeyOut('backspace')];
    return [for (final c in chunk(committed)) TextOut(c)];
  }

  /// Whether the caller should put [resetValue] back into the field.
  bool needsReset(TextEditingValue value) =>
      !_composing(value) && value != resetValue;

  /// Splits [text] into pieces of at most [maxChunkUnits] UTF-16 units,
  /// never inside a grapheme cluster (a single oversized grapheme is kept
  /// whole).
  static List<String> chunk(String text, {int max = maxChunkUnits}) {
    if (text.isEmpty) return const [];
    if (text.length <= max) return [text];
    final out = <String>[];
    final buf = StringBuffer();
    for (final g in text.characters) {
      if (buf.length > 0 && buf.length + g.length > max) {
        out.add(buf.toString());
        buf.clear();
      }
      buf.write(g);
    }
    if (buf.length > 0) out.add(buf.toString());
    return out;
  }
}
