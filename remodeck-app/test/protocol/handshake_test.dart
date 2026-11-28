import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/protocol/frame_cipher.dart';
import 'package:remodeck/protocol/handshake.dart';
import 'package:remodeck/protocol/wire.dart';

import 'vectors.dart';

Future<SimpleKeyPair> _pair(List<int> priv) =>
    X25519().newKeyPairFromSeed(priv);

Future<List<int>> _pub(List<int> priv) async =>
    (await (await _pair(priv)).extractPublicKey()).bytes;

SimplePublicKey _pk(List<int> bytes) =>
    SimplePublicKey(bytes, type: KeyPairType.x25519);

/// Derives both roles for a positive case.
Future<(SessionKeys, SessionKeys)> _deriveBoth(Map<String, dynamic> c) async {
  final sI = await _pair(b64(c['initiator_static_priv']));
  final eI = await _pair(b64(c['initiator_eph_priv']));
  final sM = await _pair(b64(c['responder_static_priv']));
  final eM = await _pair(b64(c['responder_eph_priv']));
  final hello = utf8.encode(c['hello'] as String);
  final helloAck = utf8.encode(c['hello_ack'] as String);
  final initiator = await deriveSessionKeys(
    isInitiator: true,
    localStatic: sI,
    localEphemeral: eI,
    remoteStatic: await sM.extractPublicKey(),
    remoteEphemeral: await eM.extractPublicKey(),
    helloBytes: hello,
    helloAckBytes: helloAck,
  );
  final responder = await deriveSessionKeys(
    isInitiator: false,
    localStatic: sM,
    localEphemeral: eM,
    remoteStatic: await sI.extractPublicKey(),
    remoteEphemeral: await eI.extractPublicKey(),
    helloBytes: hello,
    helloAckBytes: helloAck,
  );
  return (initiator, responder);
}

Future<List<int>> _bytes(SecretKey k) => k.extractBytes();

void main() {
  test('matches committed test vectors (keys + sas)', () async {
    expect(positiveCases, hasLength(greaterThanOrEqualTo(3)));
    for (final c in positiveCases) {
      final (i, r) = await _deriveBoth(c);
      for (final keys in [i, r]) {
        expect(await _bytes(keys.initiatorToResponder), b64(c['i2r_key']));
        expect(await _bytes(keys.responderToInitiator), b64(c['r2i_key']));
        expect(keys.sas, c['sas']);
      }
      expect(
        await _pub(b64(c['initiator_static_priv'])),
        b64(c['initiator_static_pub']),
      );
      expect(
        await _pub(b64(c['initiator_eph_priv'])),
        b64(c['initiator_eph_pub']),
      );
    }
  });

  test('matches committed th, commit, mac_id, hello and reveal', () async {
    for (final c in positiveCases) {
      final sIPub = b64(c['initiator_static_pub']);
      final eIPub = b64(c['initiator_eph_pub']);
      final sMPub = await _pub(b64(c['responder_static_priv']));
      final eMPub = await _pub(b64(c['responder_eph_priv']));
      final helloBytes = utf8.encode(c['hello'] as String);
      final helloAckBytes = utf8.encode(c['hello_ack'] as String);

      expect(
        transcriptHash(helloBytes, helloAckBytes, sIPub, eIPub),
        b64(c['th']),
      );
      expect(commitment(sIPub, eIPub), b64(c['commit']));
      expect(macIdFromPublicKey(sMPub), c['mac_id']);

      // Our encoders reproduce the exact bytes.
      final helloJson =
          jsonDecode(c['hello'] as String) as Map<String, dynamic>;
      final hello = Hello.forKeys(
        mode: HelloMode.values.byName(helloJson['mode'] as String),
        name: helloJson['name'] as String,
        staticPub: sIPub,
        ephemeralPub: eIPub,
      );
      expect(hello.toJson(), c['hello']);
      expect(hello.bytes, utf8.encode(c['hello'] as String));
      expect(identical(hello.bytes, hello.bytes), isTrue); // computed once
      expect(Reveal(s: sIPub, e: eIPub).toJson(), c['reveal']);

      // hello_ack decodes and validates.
      final ack = HelloAck.fromJson(c['hello_ack'] as String);
      expect(ack.rawBytes, utf8.encode(c['hello_ack'] as String));
      final ackFromBytes = HelloAck.fromBytes(
        utf8.encode(c['hello_ack'] as String),
      );
      expect(ackFromBytes.rawBytes, utf8.encode(c['hello_ack'] as String));
      expect(ack.v, 1);
      expect(ack.os, 'macos');
      expect(ack.id, c['mac_id']);
      expect(ack.staticPub, sMPub);
      expect(ack.ephemeralPub, eMPub);

      // reveal decodes and matches hello.commit.
      final reveal = Reveal.fromJson(c['reveal'] as String);
      expect(
        commitmentMatches(Hello.fromJson(c['hello'] as String).commit, reveal),
        isTrue,
      );
    }
  });

  test('matches PROTOCOL §9 worked example', () async {
    final sI = hex(
      '7b4e909bbe7ffe44c465a220037d608ee35897d31ef972f07f74892cb0f73f13',
    );
    final eI = hex(
      '0faa684ed28867b97f4a6a2dee5df8ce974e76b7018e3f22a1c4cf2678570f20',
    );
    final sM = hex(
      '7b0d47d93427f8311160781c7c733fd89f88970aef490d8aa0ee19a4cb8a1b14',
    );
    final eM = hex(
      'ff2ee45601ec1b67310c7790404585ae697331eee1c1f8cf2419731c1fff3e6b',
    );
    expect(await _pub(List.filled(32, 0x11)), sI);
    expect(await _pub(List.filled(32, 0x22)), eI);
    expect(await _pub(List.filled(32, 0x33)), sM);
    expect(await _pub(List.filled(32, 0x44)), eM);
    expect(
      commitment(sI, eI),
      hex('a466717dbbb423bdb1ea50d0ab2fbe84adf1d00ced9d63a3a8f5f9012e2b9cdf'),
    );
    expect(macIdFromPublicKey(sM), '19bd195f8fa9ecb9');

    final hello = Hello.forKeys(
      mode: HelloMode.pair,
      name: 'iPhone 15 Pro',
      staticPub: sI,
      ephemeralPub: eI,
    );
    final helloText = hello.toJson();
    expect(
      helloText,
      '{"type":"hello","v":1,"mode":"pair","name":"iPhone 15 Pro","commit":"pGZxfbu0I72x6lDQqy++hK3x0AztnWOjqPX5AS4rnN8="}',
    );
    expect(utf8.encode(helloText), hasLength(115));
    expect(hello.bytes, utf8.encode(helloText));
    const helloAckText =
        '{"type":"hello_ack","v":1,"name":"MacBook Pro","os":"macos","id":"19bd195f8fa9ecb9","s":"ew1H2TQn+DERYHgcfHM/2J+IlwrvSQ2KoO4ZpMuKGxQ=","e":"/y7kVgHsG2cxDHeQQEWFrmlzMe7hwfjPJBlzHB//Pms="}';
    expect(utf8.encode(helloAckText), hasLength(186));
    final revealText = Reveal(s: sI, e: eI).toJson();
    expect(utf8.encode(revealText), hasLength(119));

    final ack = HelloAck.fromJson(helloAckText);
    expect(
      transcriptHash(utf8.encode(helloText), utf8.encode(helloAckText), sI, eI),
      hex('6287f5a527e7c8d367d3b6e77e847d231f1f7f68c79fb99d55a3a58c5282366b'),
    );

    final keys = await deriveSessionKeys(
      isInitiator: true,
      localStatic: await _pair(List.filled(32, 0x11)),
      localEphemeral: await _pair(List.filled(32, 0x22)),
      remoteStatic: _pk(ack.staticPub),
      remoteEphemeral: _pk(ack.ephemeralPub),
      helloBytes: hello.bytes,
      helloAckBytes: ack.rawBytes,
    );
    expect(
      await _bytes(keys.initiatorToResponder),
      hex('0aba982d3ce36a999ccea2da874d7993975ab92674ee075503b6c063e66d583a'),
    );
    expect(
      await _bytes(keys.responderToInitiator),
      hex('3073a125dc6638635f195017787968d444c8410103a0083defa23bb553e91900'),
    );
    expect(keys.sas, '967236');

    // §9.4: confirm at counter 0 and pair_result at counter 0.
    final phone = FrameCipher(
      sendKey: keys.initiatorToResponder,
      receiveKey: keys.responderToInitiator,
    );
    final confirm = await phone.seal(utf8.encode(Confirm.toJson()));
    expect(confirm, [
      ...hex('0000000000000000'),
      ...hex('b2fe527664ca2d2e756f173e2a8cb7a6c588'),
      ...hex('9698fc3956fba0d6b5de7a73b63d47b6'),
    ]);
    final pairResultFrame = [
      ...hex('0000000000000000'),
      ...hex(
        'e4422b37ff8ace02b79aef790818e4ccf6b848922b6aabb7'
        '1c468f8f1171214dd5d4e3e0212a0bf60001e396a5c113c9'
        'f69c6cb7',
      ),
      ...hex('3f7e5800082a045afd7cde28d0be589c'),
    ];
    expect(pairResultFrame, hasLength(76));
    final msg = MacMessage.decode(await phone.open(pairResultFrame));
    expect(
      msg,
      isA<PairResult>()
          .having((m) => m.approved, 'approved', true)
          .having((m) => m.reason, 'reason', null),
    );
  });

  test('initiator and responder agree', () async {
    final x = X25519();
    final sI = await x.newKeyPair();
    final eI = await x.newKeyPair();
    final sM = await x.newKeyPair();
    final eM = await x.newKeyPair();
    final hello = utf8.encode('{"type":"hello"}');
    final helloAck = utf8.encode('{"type":"hello_ack"}');
    final i = await deriveSessionKeys(
      isInitiator: true,
      localStatic: sI,
      localEphemeral: eI,
      remoteStatic: await sM.extractPublicKey(),
      remoteEphemeral: await eM.extractPublicKey(),
      helloBytes: hello,
      helloAckBytes: helloAck,
    );
    final r = await deriveSessionKeys(
      isInitiator: false,
      localStatic: sM,
      localEphemeral: eM,
      remoteStatic: await sI.extractPublicKey(),
      remoteEphemeral: await eI.extractPublicKey(),
      helloBytes: hello,
      helloAckBytes: helloAck,
    );
    expect(
      await _bytes(i.initiatorToResponder),
      await _bytes(r.initiatorToResponder),
    );
    expect(
      await _bytes(i.responderToInitiator),
      await _bytes(r.responderToInitiator),
    );
    expect(
      await _bytes(i.initiatorToResponder),
      isNot(await _bytes(i.responderToInitiator)),
    );
    expect(i.sas, r.sas);
    expect(i.sas, matches(RegExp(r'^\d{6}$')));
  });

  test('rejects every negative_case', () async {
    expect(negativeCases, isNotEmpty);
    final seen = <String>{};
    for (final n in negativeCases) {
      final name = n['name'] as String;
      final expectKind = n['expect'] as String;
      seen.add(expectKind);
      switch (expectKind) {
        case 'reject_base64':
          expect(
            () => decodeStrictKey(n['value'] as String),
            throwsWireError(WireError.invalidBase64),
            reason: name,
          );
          expect(
            () => Reveal.fromJson(n['reveal'] as String),
            throwsWireError(WireError.invalidBase64),
            reason: name,
          );
        case 'reject_non_canonical_key':
          final raw = b64(n['public_key']);
          expect(raw, hasLength(32), reason: name);
          expect(isCanonicalX25519(raw), isFalse, reason: name);
          final text = n['public_key'] as String;
          expect(
            () => decodeStrictKey(text),
            throwsWireError(WireError.nonCanonicalKey),
            reason: name,
          );
          expect(
            () => Reveal.fromJson(
              jsonEncode({
                'type': 'reveal',
                's': text,
                'e': 'D6poTtKIZ7l/Smot7l34zpdOdrcBjj8iocTPJnhXDyA=',
              }),
            ),
            throwsWireError(WireError.nonCanonicalKey),
            reason: name,
          );
        case 'reject_zero_shared_secret':
          final ePub = b64(n['initiator_eph_pub']);
          expect(isCanonicalX25519(ePub), isTrue, reason: name);
          await expectLater(
            deriveSessionKeys(
              isInitiator: false,
              localStatic: await _pair(b64(n['responder_static_priv'])),
              localEphemeral: await _pair(b64(n['responder_eph_priv'])),
              remoteStatic: _pk(b64(n['initiator_static_pub'])),
              remoteEphemeral: _pk(ePub),
              helloBytes: const [],
              helloAckBytes: const [],
            ),
            throwsA(
              isA<HandshakeException>().having(
                (e) => e.kind,
                'kind',
                HandshakeError.zeroSharedSecret,
              ),
            ),
            reason: name,
          );
        case 'reject_commit_mismatch':
          final hello = Hello.fromJson(n['hello'] as String);
          final reveal = Reveal.fromJson(n['reveal'] as String);
          expect(
            commitmentMatches(hello.commit, reveal),
            isFalse,
            reason: name,
          );
        case 'reject_counter':
        case 'reject_tag':
          final key = SecretKey(b64(n['key']));
          final mac = FrameCipher(
            sendKey: SecretKey(List.filled(32, 0)),
            receiveKey: key,
          );
          final frame = b64((n['frames'] as List).first);
          await expectLater(
            mac.open(frame),
            throwsA(
              isA<FrameException>().having(
                (e) => e.kind,
                'kind',
                expectKind == 'reject_counter'
                    ? FrameError.replay
                    : FrameError.authenticationFailed,
              ),
            ),
            reason: name,
          );
        case 'reject_first_frame_not_confirm':
          final key = SecretKey(b64(n['key']));
          final mac = FrameCipher(
            sendKey: SecretKey(List.filled(32, 0)),
            receiveKey: key,
          );
          final frames = (n['frames'] as List).map(b64).toList();
          // The first frame is authentic (counter 0) but is not confirm.
          final first = await mac.open(frames[0]);
          expect(Confirm.isConfirm(first), isFalse, reason: name);
          // The confirm in frames[1] carries counter 1, so it can never be first.
          final fresh = FrameCipher(
            sendKey: SecretKey(List.filled(32, 0)),
            receiveKey: key,
          );
          await expectLater(
            fresh.open(frames[1]),
            throwsA(
              isA<FrameException>().having(
                (e) => e.kind,
                'kind',
                FrameError.replay,
              ),
            ),
            reason: name,
          );
        default:
          fail('unhandled negative case expect "$expectKind" ($name)');
      }
    }
    expect(
      seen,
      containsAll(<String>[
        'reject_base64',
        'reject_non_canonical_key',
        'reject_zero_shared_secret',
        'reject_commit_mismatch',
        'reject_counter',
        'reject_tag',
        'reject_first_frame_not_confirm',
      ]),
    );
  });

  test('initiator rejects a low-order remote key (zero DH)', () async {
    // Low-order points from negative_cases, as e_m.pub and as s_m.pub.
    final lowOrder =
        negativeCases
            .where((n) => n['expect'] == 'reject_zero_shared_secret')
            .map((n) => b64(n['initiator_eph_pub']))
            .toList();
    expect(lowOrder, hasLength(5));
    final sI = await _pair(List.filled(32, 0x11));
    final eI = await _pair(List.filled(32, 0x22));
    final sM = _pk(await _pub(List.filled(32, 0x33)));
    final eM = _pk(await _pub(List.filled(32, 0x44)));
    final zero = throwsA(
      isA<HandshakeException>().having(
        (e) => e.kind,
        'kind',
        HandshakeError.zeroSharedSecret,
      ),
    );
    for (final p in lowOrder) {
      await expectLater(
        deriveSessionKeys(
          isInitiator: true,
          localStatic: sI,
          localEphemeral: eI,
          remoteStatic: sM,
          remoteEphemeral: _pk(p),
          helloBytes: const [],
          helloAckBytes: const [],
        ),
        zero,
      );
      await expectLater(
        deriveSessionKeys(
          isInitiator: true,
          localStatic: sI,
          localEphemeral: eI,
          remoteStatic: _pk(p),
          remoteEphemeral: eM,
          helloBytes: const [],
          helloAckBytes: const [],
        ),
        zero,
      );
    }
  });

  test('isCanonicalX25519 accepts canonical edge values', () {
    // p - 1 (0xec..ff..7f) is canonical; p (0xed) is not.
    expect(isCanonicalX25519([0xec, ...List.filled(30, 0xff), 0x7f]), isTrue);
    expect(isCanonicalX25519([0xed, ...List.filled(30, 0xff), 0x7f]), isFalse);
    expect(isCanonicalX25519(List.filled(32, 0)), isTrue);
    expect(isCanonicalX25519(List.filled(31, 0)), isFalse);
  });
}

Matcher throwsWireError(WireError kind) =>
    throwsA(isA<WireException>().having((e) => e.kind, 'kind', kind));
