import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/protocol/frame_cipher.dart';

import 'vectors.dart';

Matcher _throwsFrame(FrameError kind) =>
    throwsA(isA<FrameException>().having((e) => e.kind, 'kind', kind));

FrameCipher _pair(List<int> send, List<int> receive) =>
    FrameCipher(sendKey: SecretKey(send), receiveKey: SecretKey(receive));

void main() {
  test('opens committed frames', () async {
    for (final c in positiveCases) {
      final i2r = b64(c['i2r_key']);
      final r2i = b64(c['r2i_key']);
      final mac = _pair(r2i, i2r); // receives i2r
      final phone = _pair(i2r, r2i); // receives r2i
      final frames = (c['frames'] as List).cast<Map<String, dynamic>>();
      for (final f in frames) {
        final receiver = f['direction'] == 'i2r' ? mac : phone;
        final pt = await receiver.open(b64(f['frame']));
        expect(utf8.decode(pt), f['plaintext']);
      }
    }
  });

  test('seal reproduces committed frames', () async {
    for (final c in positiveCases) {
      final i2r = b64(c['i2r_key']);
      final r2i = b64(c['r2i_key']);
      final phone = _pair(i2r, r2i);
      final mac = _pair(r2i, i2r);
      for (final f in (c['frames'] as List).cast<Map<String, dynamic>>()) {
        final sender = f['direction'] == 'i2r' ? phone : mac;
        final frame = await sender.seal(utf8.encode(f['plaintext'] as String));
        expect(frame, b64(f['frame']));
      }
    }
  });

  test('round trip with increasing counters', () async {
    final a = List.filled(32, 1);
    final b = List.filled(32, 2);
    final phone = _pair(a, b);
    final mac = _pair(b, a);
    for (var n = 0; n < 3; n++) {
      final frame = await phone.seal(utf8.encode('m$n'));
      expect(frame.sublist(0, 8), [0, 0, 0, 0, 0, 0, 0, n]);
      expect(utf8.decode(await mac.open(frame)), 'm$n');
    }
  });

  test('rejects replayed counter', () async {
    final k = List.filled(32, 7);
    final phone = _pair(k, k);
    final mac = _pair(k, k);
    final f0 = await phone.seal(utf8.encode('{"type":"confirm"}'));
    final f1 = await phone.seal(utf8.encode('{"type":"ping"}'));
    await mac.open(f0);
    await expectLater(mac.open(f0), _throwsFrame(FrameError.replay));
    // A gap (skipping counter 1) is also rejected.
    final mac2 = _pair(k, k);
    await expectLater(mac2.open(f1), _throwsFrame(FrameError.replay));
  });

  test('latches closed after any failed open', () async {
    final k = List.filled(32, 5);
    final phone = _pair(k, k);
    final f0 = await phone.seal(utf8.encode('{"type":"confirm"}'));
    final tampered = Uint8List.fromList(f0)..[10] ^= 0x01;

    // Tag failure, then even the genuine frame is refused.
    final mac = _pair(k, k);
    await expectLater(
      mac.open(tampered),
      _throwsFrame(FrameError.authenticationFailed),
    );
    await expectLater(mac.open(f0), _throwsFrame(FrameError.closed));
    await expectLater(mac.open(f0), _throwsFrame(FrameError.closed));

    // Counter, size and length failures latch too.
    final f1 = await phone.seal(utf8.encode('{"type":"ping"}'));
    final failures = <List<int>>[f1, List.filled(65537, 0), List.filled(3, 0)];
    for (final bad in failures) {
      final m = _pair(k, k);
      await expectLater(m.open(bad), throwsA(isA<FrameException>()));
      await expectLater(m.open(f0), _throwsFrame(FrameError.closed));
    }
  });

  test('rejects tampered frame', () async {
    final k = List.filled(32, 9);
    final frame = await _pair(k, k).seal(utf8.encode('hello'));
    frame[10] ^= 0x01;
    await expectLater(
      _pair(k, k).open(frame),
      _throwsFrame(FrameError.authenticationFailed),
    );
  });

  test('rejects oversized frame', () async {
    final k = List.filled(32, 3);
    await expectLater(
      _pair(k, k).open(List.filled(65537, 0)),
      _throwsFrame(FrameError.tooLarge),
    );
    // seal refuses plaintexts above 65512 bytes; 65512 is the largest allowed.
    await expectLater(
      _pair(k, k).seal(List.filled(65513, 0x61)),
      _throwsFrame(FrameError.tooLarge),
    );
    final max = await _pair(k, k).seal(List.filled(65512, 0x61));
    expect(max, hasLength(FrameCipher.maxFrameBytes));
    expect(await _pair(k, k).open(max), hasLength(65512));
  });

  test('rejects frames shorter than counter + tag', () async {
    final k = List.filled(32, 4);
    await expectLater(
      _pair(k, k).open(List.filled(23, 0)),
      _throwsFrame(FrameError.tooShort),
    );
  });
}
