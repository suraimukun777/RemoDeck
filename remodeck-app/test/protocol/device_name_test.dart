import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/protocol/device_name.dart';

void main() {
  zwjTests();
  test(
    'plain name unchanged',
    () => expect(sanitizeDeviceName('Alice iPhone'), 'Alice iPhone'),
  );
  test('strips control and bidi/zero-width/soft hyphen', () {
    expect(
      sanitizeDeviceName('A\u0000B\u202EC\u2066D\u200BE­F﻿G\u007F'),
      'ABCDEFG',
    );
  });
  test('collapses whitespace runs and trims', () {
    expect(sanitizeDeviceName('  a \t\n b　 c d  '), 'a b c d');
  });
  test('keeps ZWJ emoji sequences', () {
    expect(sanitizeDeviceName('👨‍👩‍👧'), '👨‍👩‍👧');
  });
  test('only whitespace/control becomes empty', () {
    expect(sanitizeDeviceName(' \u200B\t '), '');
  });
  test('length rule is UTF-16 units', () {
    expect(isValidDeviceNameLength(''), isFalse);
    expect(isValidDeviceNameLength('a' * 64), isTrue);
    expect(isValidDeviceNameLength('a' * 65), isFalse);
    expect(isValidDeviceNameLength('😀' * 32), isTrue);
    expect(isValidDeviceNameLength('😀' * 33), isFalse);
  });
  test('truncate does not split surrogate pairs', () {
    final t = truncateDeviceName('a' * 63 + '😀');
    expect(t, 'a' * 63);
    expect(truncateDeviceName('😀' * 40).length, 64);
  });
}

void zwjTests() {
  test('truncate strips trailing ZWJ', () {
    expect(truncateDeviceName('a' * 63 + '‍' + 'b'), 'a' * 63);
  });
}
