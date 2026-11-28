import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/protocol/wire.dart';

import 'vectors.dart';

Matcher _throwsWire(WireError kind) =>
    throwsA(isA<WireException>().having((e) => e.kind, 'kind', kind));

MacMessage _d(String s) => MacMessage.decode(utf8.encode(s));

const _ackS = 'ew1H2TQn+DERYHgcfHM/2J+IlwrvSQ2KoO4ZpMuKGxQ=';
const _ackE = '/y7kVgHsG2cxDHeQQEWFrmlzMe7hwfjPJBlzHB//Pms=';

String _ack({
  Object? v = 1,
  String id = '19bd195f8fa9ecb9',
  String s = _ackS,
  String e = _ackE,
}) => jsonEncode({
  'type': 'hello_ack',
  'v': v,
  'name': 'MacBook Pro',
  'os': 'macos',
  'id': id,
  's': s,
  'e': e,
});

void main() {
  group('Hello', () {
    final commit = List.filled(32, 0xab);

    test('name must be 1..64 UTF-16 code units', () {
      expect(
        () => Hello(mode: HelloMode.pair, name: '', commit: commit),
        throwsArgumentError,
      );
      expect(
        Hello(mode: HelloMode.pair, name: 'a' * 64, commit: commit).name,
        hasLength(64),
      );
      expect(
        () => Hello(mode: HelloMode.pair, name: 'a' * 65, commit: commit),
        throwsArgumentError,
      );
      // 32 emoji = 64 code units (surrogate pairs) is the maximum.
      expect(
        Hello(mode: HelloMode.resume, name: '😀' * 32, commit: commit).name,
        hasLength(64),
      );
      expect(
        () => Hello(mode: HelloMode.resume, name: '😀' * 33, commit: commit),
        throwsArgumentError,
      );
    });

    test('commit must be 32 bytes', () {
      expect(
        () =>
            Hello(mode: HelloMode.pair, name: 'x', commit: List.filled(31, 0)),
        throwsArgumentError,
      );
    });

    test('round trips through JSON', () {
      final h = Hello(
        mode: HelloMode.resume,
        name: 'Hikaru\'s iPhone "x"',
        commit: commit,
      );
      final back = Hello.fromJson(h.toJson());
      expect(back.v, 1);
      expect(back.mode, HelloMode.resume);
      expect(back.name, h.name);
      expect(back.commit, commit);
    });
  });

  group('HelloAck', () {
    test('accepts a valid hello_ack and ignores unknown fields', () {
      final o = jsonDecode(_ack()) as Map<String, dynamic>..['extra'] = 1;
      final ack = HelloAck.fromJson(jsonEncode(o));
      expect(ack.name, 'MacBook Pro');
      expect(ack.id, '19bd195f8fa9ecb9');
    });

    test('rejects wrong type, version, id, malformed and bad keys', () {
      expect(
        () => HelloAck.fromJson('not json'),
        _throwsWire(WireError.malformed),
      );
      expect(() => HelloAck.fromJson('[1]'), _throwsWire(WireError.malformed));
      expect(
        () => HelloAck.fromJson(_ack().replaceFirst('hello_ack', 'hello')),
        _throwsWire(WireError.unknownType),
      );
      expect(
        () => HelloAck.fromJson(_ack(v: 2)),
        _throwsWire(WireError.unsupportedVersion),
      );
      expect(
        () => HelloAck.fromJson(_ack(v: true)),
        _throwsWire(WireError.malformed),
      );
      expect(
        () => HelloAck.fromJson(_ack(v: '1')),
        _throwsWire(WireError.malformed),
      );
      expect(
        () => HelloAck.fromJson(_ack(id: '0000000000000000')),
        _throwsWire(WireError.idMismatch),
      );
      expect(
        () => HelloAck.fromJson(_ack(s: _ackS.replaceAll('=', ''))),
        _throwsWire(WireError.invalidBase64),
      );
      expect(
        () => HelloAck.fromJson(
          _ack(e: '//////////////////////////////////////////8='),
        ),
        _throwsWire(WireError.nonCanonicalKey),
      );
      final missing = jsonDecode(_ack()) as Map<String, dynamic>..remove('os');
      expect(
        () => HelloAck.fromJson(jsonEncode(missing)),
        _throwsWire(WireError.malformed),
      );
    });
  });

  group('HandshakeReply', () {
    test('hello_ack or plaintext error', () {
      expect(HandshakeReply.decode(_ack()), isA<HelloAck>());
      // Byte-level decode keeps the exact received payload (with whitespace).
      final spaced = utf8.encode(' ${_ack()} ');
      final reply = HandshakeReply.decodeBytes(spaced);
      expect(reply, isA<HelloAck>());
      expect((reply as HelloAck).rawBytes, spaced);
      expect(
        () => HandshakeReply.decodeBytes([0xff]),
        _throwsWire(WireError.malformed),
      );
      final vm = HandshakeReply.decode(
        '{"type":"error","code":"version_mismatch","min":1}',
      );
      expect(
        vm,
        isA<PlaintextError>()
            .having((e) => e.code, 'code', 'version_mismatch')
            .having((e) => e.min, 'min', 1),
      );
      for (final code in [
        'protocol_error',
        'busy_pairing',
        'pairing_limited',
      ]) {
        final e = HandshakeReply.decode('{"type":"error","code":"$code"}');
        expect(
          e,
          isA<PlaintextError>()
              .having((e) => e.code, 'code', code)
              .having((e) => e.min, 'min', null),
        );
      }
      expect(
        () => HandshakeReply.decode(
          '{"type":"connected","name":"x","os":"macos"}',
        ),
        _throwsWire(WireError.unknownType),
      );
    });
  });

  group('Reveal / Confirm', () {
    test('reveal round trip', () {
      final s = base64Decode(_ackS);
      final e = base64Decode(_ackE);
      final r = Reveal.fromJson(Reveal(s: s, e: e).toJson());
      expect(r.s, s);
      expect(r.e, e);
    });

    test('confirm', () {
      expect(Confirm.toJson(), '{"type":"confirm"}');
      expect(Confirm.isConfirm(utf8.encode('{"type":"confirm"}')), isTrue);
      expect(Confirm.isConfirm(utf8.encode('{"type":"ping"}')), isFalse);
      expect(Confirm.isConfirm(utf8.encode('garbage')), isFalse);
    });
  });

  group('MacMessage.decode', () {
    test('every Mac -> iPhone message', () {
      expect(
        _d('{"type":"connected","name":"MacBook Pro","os":"macos"}'),
        isA<Connected>()
            .having((m) => m.name, 'name', 'MacBook Pro')
            .having((m) => m.os, 'os', 'macos'),
      );
      expect(
        _d('{"type":"pair_result","approved":true,"reason":null}'),
        isA<PairResult>()
            .having((m) => m.approved, 'a', true)
            .having((m) => m.reason, 'r', null),
      );
      expect(
        _d('{"type":"pair_result","approved":true}'),
        isA<PairResult>().having((m) => m.reason, 'r', null),
      );
      for (final r in ['denied', 'timeout', 'rate_limited']) {
        expect(
          _d('{"type":"pair_result","approved":false,"reason":"$r"}'),
          isA<PairResult>()
              .having((m) => m.approved, 'a', false)
              .having((m) => m.reason, 'r', r),
        );
      }
      expect(
        _d('{"type":"busy","holder":"iPhone A"}'),
        isA<Busy>().having((m) => m.holder, 'holder', 'iPhone A'),
      );
      expect(_d('{"type":"error","code":"taken_over"}'), isA<TakenOver>());
      expect(_d('{"type":"error","code":"not_paired"}'), isA<NotPaired>());
      expect(
        _d('{"type":"error","code":"mac_permission_missing"}'),
        isA<MacPermissionMissing>(),
      );
      expect(
        _d('{"type":"error","code":"protocol_error"}'),
        isA<MacError>().having((m) => m.code, 'code', 'protocol_error'),
      );
      expect(_d('{"type":"mac_permission_ok"}'), isA<MacPermissionOk>());
      expect(_d('{"type":"pong"}'), isA<Pong>());
      expect(
        _d('{"type":"clipboard_sync","text":"こんにちは"}'),
        isA<ClipboardFromMac>().having((m) => m.text, 'text', 'こんにちは'),
      );
    });

    test('unknown types decode to UnknownMacMessage', () {
      expect(
        _d('{"type":"future_thing","x":1}'),
        isA<UnknownMacMessage>().having((m) => m.type, 'type', 'future_thing'),
      );
    });

    test('malformed messages throw', () {
      expect(() => _d('nope'), _throwsWire(WireError.malformed));
      expect(() => _d('{"no_type":1}'), _throwsWire(WireError.malformed));
      expect(
        () => _d('{"type":"connected","name":"x"}'),
        _throwsWire(WireError.malformed),
      );
      expect(
        () => _d('{"type":"pair_result","approved":"yes"}'),
        _throwsWire(WireError.malformed),
      );
      expect(
        () => _d('{"type":"pair_result","approved":false,"reason":3}'),
        _throwsWire(WireError.malformed),
      );
      expect(() => _d('{"type":"busy"}'), _throwsWire(WireError.malformed));
      expect(() => _d('{"type":"error"}'), _throwsWire(WireError.malformed));
      expect(
        () => MacMessage.decode([0xff, 0xfe]),
        _throwsWire(WireError.malformed),
      );
    });

    test('decodes committed r2i plaintexts', () {
      for (final c in positiveCases) {
        for (final f in (c['frames'] as List).cast<Map<String, dynamic>>()) {
          if (f['direction'] != 'r2i') continue;
          expect(_d(f['plaintext'] as String), isNot(isA<UnknownMacMessage>()));
        }
      }
    });
  });
}
