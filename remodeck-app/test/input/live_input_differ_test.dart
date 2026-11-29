import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/input/live_input_differ.dart';

const s = LiveInputDiffer.sentinel;

TextEditingValue v(String text, {TextRange composing = TextRange.empty}) =>
    TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
      composing: composing,
    );

void main() {
  late LiveInputDiffer d;
  setUp(() => d = LiveInputDiffer());

  test('sentinel is a single zero-width space', () {
    expect(s, '​');
    expect(d.resetValue.text, s);
    expect(d.resetValue.selection, const TextSelection.collapsed(offset: 1));
    expect(d.resetValue.composing, TextRange.empty);
  });

  test('typing "a" emits TextOut("a") and resets', () {
    expect(d.onChanged(v('${s}a')), [const TextOut('a')]);
    expect(d.needsReset(v('${s}a')), isTrue);
    expect(d.onChanged(d.resetValue), isEmpty);
    expect(d.needsReset(d.resetValue), isFalse);
  });

  test('deleting sentinel emits KeyOut("backspace")', () {
    expect(d.onChanged(v('')), [const KeyOut('backspace')]);
    expect(d.needsReset(v('')), isTrue);
  });

  test('composingTextIsNotSentUntilCommitted', () {
    final out = <KeyOutput>[];
    // Romaji-kana: n, に, にh, にほ, にほn, にほん, then conversion.
    for (final c in ['n', 'に', 'にh', 'にほ', 'にほn', 'にほん', '日本', '二本', '日本']) {
      final val = v('$s$c', composing: TextRange(start: 1, end: 1 + c.length));
      out.addAll(d.onChanged(val));
      expect(d.needsReset(val), isFalse, reason: 'never reset mid-composition');
    }
    expect(out, isEmpty);
    // Commit: same text, composing cleared.
    out.addAll(d.onChanged(v('$s日本')));
    expect(out, [const TextOut('日本')]);
    // Field is reset; the reset value and a fresh composition produce nothing
    // more, so re-selecting candidates cannot double-send.
    out.addAll(d.onChanged(d.resetValue));
    out.addAll(
      d.onChanged(v('$sに', composing: const TextRange(start: 1, end: 2))),
    );
    expect(out, [const TextOut('日本')]);
  });

  test('composition cancelled back to sentinel emits nothing', () {
    expect(
      d.onChanged(v('$sあ', composing: const TextRange(start: 1, end: 2))),
      isEmpty,
    );
    expect(d.onChanged(v(s)), isEmpty);
  });

  test('pasted multi-char text is sent once', () {
    expect(d.onChanged(v('${s}hello, 世界 👍🏽')), [
      const TextOut('hello, 世界 👍🏽'),
    ]);
  });

  test('text typed before the sentinel is still sent (sentinel kept)', () {
    expect(d.onChanged(v('x$s')), [const TextOut('x')]);
  });

  test('sentinel replaced by text sends the text, not backspace', () {
    expect(d.onChanged(v('y')), [const TextOut('y')]);
  });

  test('selection-only change emits nothing but is reset', () {
    const val = TextEditingValue(
      text: s,
      selection: TextSelection.collapsed(offset: 0),
    );
    expect(d.onChanged(val), isEmpty);
    expect(d.needsReset(val), isTrue);
  });

  test('large paste is split into chunks on grapheme boundaries', () {
    // 2-unit emoji at an odd offset so a naive 4000-unit cut would split one.
    final big = 'a${'👍🏽' * 3000}'; // 1 + 12000 units
    final out = d.onChanged(v('$s$big'));
    expect(out.length, greaterThan(1));
    final texts = out.cast<TextOut>().map((o) => o.text).toList();
    expect(texts.join(), big);
    for (final t in texts) {
      expect(t.length, lessThanOrEqualTo(LiveInputDiffer.maxChunkUnits));
      // Every chunk is whole graphemes: no lone surrogates/modifiers.
      expect(t.characters.every((g) => g == 'a' || g == '👍🏽'), isTrue);
    }
  });

  test('chunk keeps small text as one piece', () {
    expect(LiveInputDiffer.chunk('abc'), ['abc']);
    expect(LiveInputDiffer.chunk(''), isEmpty);
  });
}
