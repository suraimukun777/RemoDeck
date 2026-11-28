import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/protocol/frame_cipher.dart';
import 'package:remodeck/protocol/handshake.dart';
import 'package:remodeck/protocol/wire.dart';
import 'package:remodeck/services/discovery_service.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/remote_session.dart';

// MARK: - Fake Mac (responder role, PROTOCOL.md §4, §8.1)

enum PairDecision { approve, deny, timeout, rateLimited, none }

class FakeMac {
  FakeMac._(this.staticKey, this.staticPub, this.name);

  static Future<FakeMac> create({String name = 'MacBook Pro'}) async {
    final k = await X25519().newKeyPair();
    return FakeMac._(k, (await k.extractPublicKey()).bytes, name);
  }

  final SimpleKeyPair staticKey;
  final List<int> staticPub;
  final String name;
  String get id => macIdFromPublicKey(staticPub);

  /// base64 of trusted phone static public keys.
  final trusted = <String>{};
  PairDecision pairDecision = PairDecision.approve;
  String? busyHolder;

  /// If set, answers `hello` with this plaintext error code.
  String? plaintextError;
  bool permissionMissing = false;

  /// If set, `hello_ack` carries this key instead (a different Mac).
  SimpleKeyPair? impostor;
  bool reachable = true;

  /// Never answers `hello`.
  bool silent = false;

  /// Ignores app-level `ping`.
  bool ignorePing = false;

  final conns = <MacConn>[];
  MacConn get last => conns.last;
  int get connects => _connects;
  int _connects = 0;

  Future<WireSocket> connect(Uri uri) async {
    _connects++;
    connectUris.add(uri);
    if (!reachable) throw Exception('unreachable');
    final c = MacConn(this);
    conns.add(c);
    return c.phoneSide;
  }

  final connectUris = <Uri>[];
}

class MacConn {
  MacConn(this.mac) {
    phoneSide = PhoneSocket(this);
  }

  final FakeMac mac;
  late final PhoneSocket phoneSide;
  final _toPhone = StreamController<dynamic>();
  bool closed = false;

  /// Closed by the phone (as opposed to [drop] by the Mac).
  bool phoneClosed = false;
  int _stage = 0;
  late String _helloText;
  late Hello _hello;
  late Uint8List _ackBytes;
  late SimpleKeyPair _eph;
  late SimpleKeyPair _staticUsed;
  FrameCipher? _cipher;
  String? sas;
  List<int>? phonePub;
  bool _inBusy = false;
  final received = <Map<String, dynamic>>[];
  Future<void> _rx = Future.value();
  Future<void> _tx = Future.value();

  void _fromPhone(dynamic d) {
    if (closed) return;
    _rx = _rx.then((_) => _handle(d));
  }

  void sendText(String s) {
    if (!closed) _toPhone.add(s);
  }

  /// Sends even if the phone already abandoned this socket (in-flight frame).
  void sendEncrypted(Map<String, dynamic> m, {bool force = false}) {
    final allowed = !closed || force;
    _tx = _tx.then((_) async {
      final f = await _cipher!.seal(utf8.encode(jsonEncode(m)));
      if (allowed && !(phoneClosed && !force)) {
        try {
          _toPhone.add(f);
        } on StateError {
          // controller closed
        }
      }
    });
  }

  void drop() {
    if (closed) return;
    closed = true;
    _tx.then((_) => _toPhone.close());
  }

  void sendError(String code) {
    sendEncrypted({'type': 'error', 'code': code});
  }

  Future<void> _handle(dynamic d) async {
    if (closed) return;
    switch (_stage) {
      case 0:
        if (d is! String) return drop();
        _helloText = d;
        _hello = Hello.fromJson(d);
        if (mac.silent) return;
        if (mac.plaintextError != null) {
          sendText(
            jsonEncode({
              'type': 'error',
              'code': mac.plaintextError,
              if (mac.plaintextError == 'version_mismatch') 'min': 2,
            }),
          );
          return drop();
        }
        _eph = await X25519().newKeyPair();
        _staticUsed = mac.impostor ?? mac.staticKey;
        final spub = (await _staticUsed.extractPublicKey()).bytes;
        final epub = (await _eph.extractPublicKey()).bytes;
        final ack = jsonEncode({
          'type': 'hello_ack',
          'v': 1,
          'name': mac.name,
          'os': 'macos',
          'id': macIdFromPublicKey(spub),
          's': base64Encode(spub),
          'e': base64Encode(epub),
        });
        _ackBytes = Uint8List.fromList(utf8.encode(ack));
        _stage = 1;
        sendText(ack);
      case 1:
        if (d is! String) return drop();
        final r = Reveal.fromJson(d);
        if (!commitmentMatches(_hello.commit, r)) return drop();
        final keys = await deriveSessionKeys(
          isInitiator: false,
          localStatic: _staticUsed,
          localEphemeral: _eph,
          remoteStatic: SimplePublicKey(r.s, type: KeyPairType.x25519),
          remoteEphemeral: SimplePublicKey(r.e, type: KeyPairType.x25519),
          helloBytes: utf8.encode(_helloText),
          helloAckBytes: _ackBytes,
        );
        _cipher = FrameCipher(
          sendKey: keys.responderToInitiator,
          receiveKey: keys.initiatorToResponder,
        );
        sas = keys.sas;
        phonePub = r.s;
        _stage = 2;
      case 2:
        if (d is! List<int>) return drop();
        final pt = await _cipher!.open(d);
        if (!Confirm.isConfirm(pt)) return drop();
        _stage = 3;
        if (_hello.mode == HelloMode.resume) {
          if (!mac.trusted.contains(base64Encode(phonePub!))) {
            sendError('not_paired');
            return drop();
          }
          return _admit();
        }
        switch (mac.pairDecision) {
          case PairDecision.approve:
            approve();
          case PairDecision.deny:
            _pairResult(false, 'denied');
            drop();
          case PairDecision.timeout:
            _pairResult(false, 'timeout');
            drop();
          case PairDecision.rateLimited:
            _pairResult(false, 'rate_limited');
            drop();
          case PairDecision.none:
            break;
        }
      default:
        if (d is! List<int>) return drop();
        final m =
            jsonDecode(utf8.decode(await _cipher!.open(d)))
                as Map<String, dynamic>;
        received.add(m);
        if (_inBusy) {
          if (m['type'] != 'takeover') return drop();
          _inBusy = false;
          mac.busyHolder = null;
          return _sendConnected();
        }
        if (m['type'] == 'ping' && !mac.ignorePing) {
          sendEncrypted({'type': 'pong'});
        }
    }
  }

  void _pairResult(bool ok, String? reason) =>
      sendEncrypted({'type': 'pair_result', 'approved': ok, 'reason': reason});

  void approve() {
    _pairResult(true, null);
    mac.trusted.add(base64Encode(phonePub!));
    _admit();
  }

  void _admit() {
    if (mac.busyHolder != null) {
      _inBusy = true;
      sendEncrypted({'type': 'busy', 'holder': mac.busyHolder});
    } else {
      _sendConnected();
    }
  }

  void _sendConnected() {
    sendEncrypted({'type': 'connected', 'name': mac.name, 'os': 'macos'});
    if (mac.permissionMissing) sendError('mac_permission_missing');
  }

  List<String> get receivedTypes => [
    for (final m in received) m['type'] as String,
  ];
}

class PhoneSocket implements WireSocket {
  PhoneSocket(this.c);
  final MacConn c;

  @override
  Stream<dynamic> get stream => c._toPhone.stream;

  @override
  void add(dynamic data) {
    if (c.closed) return;
    c._fromPhone(data);
  }

  @override
  Future<void> close() async {
    c.phoneClosed = true;
    c.closed = true;
    unawaited(c._toPhone.close());
  }
}

// MARK: - Harness

class H {
  H(this.fa, this.mac) {
    session = RemoteSession(
      identity: identity,
      paired: paired,
      connect: mac.connect,
    );
    session.status.listen(log.add);
    session.clipboardFromMac.listen(clips.add);
  }

  final FakeAsync fa;
  final FakeMac mac;
  final kv = MemorySecureKV();
  late final identity = IdentityStore(
    kv,
    modelName: () async => 'iPhone 15 Pro',
  );
  late final paired = PairedMacStore(kv);
  late final RemoteSession session;
  final log = <SessionStatus>[];
  final clips = <String>[];

  MacEndpoint get endpoint =>
      MacEndpoint(name: mac.name, host: '10.0.0.2', port: 8765, id: mac.id);

  SessionStatus get now => session.current;

  void settle([Duration d = Duration.zero]) {
    fa.flushMicrotasks();
    fa.elapse(d);
    fa.flushMicrotasks();
  }

  T wait<T>(Future<T> f) {
    T? r;
    Object? err;
    var done = false;
    f.then(
      (v) {
        r = v;
        done = true;
      },
      onError: (Object e) {
        err = e;
        done = true;
      },
    );
    settle();
    if (!done) throw StateError('future did not complete');
    if (err != null) throw err!;
    return r as T;
  }

  /// Stores [mac] as paired and trusts this phone on the Mac.
  PairedMac pairOffline() {
    final pub = wait(
      identity.loadOrCreateKey().then((k) => k.extractPublicKey()),
    );
    mac.trusted.add(base64Encode(pub.bytes));
    final p = PairedMac(
      id: mac.id,
      name: mac.name,
      publicKey: mac.staticPub,
      lastHost: '10.0.0.2',
      lastPort: 8765,
      pairedAt: DateTime.utc(2026),
    );
    wait(paired.save(p));
    return p;
  }

  void resumeKnown() {
    final p = pairOffline();
    session.resume(p, endpoint);
    settle();
  }
}

void runH(void Function(H h) body) {
  fakeAsync((fa) {
    late FakeMac mac;
    FakeMac.create().then((m) => mac = m);
    fa.flushMicrotasks();
    final h = H(fa, mac);
    body(h);
    h.session.disconnect();
    fa.flushMicrotasks();
  });
}

void main() {
  test('pair: shows sas, approved → connected and Mac saved', () {
    runH((h) {
      h.mac.pairDecision = PairDecision.none;
      h.session.pair(h.endpoint);
      h.settle();
      expect(h.now.state, SessionState.awaitingApproval);
      expect(h.now.sas, h.mac.last.sas);
      expect(h.now.sas, matches(RegExp(r'^\d{6}$')));
      expect(h.now.macName, 'MacBook Pro');
      expect(h.wait(h.paired.byId(h.mac.id)), isNull);

      h.mac.last.approve();
      h.settle();
      expect(h.now.state, SessionState.connected);
      expect(h.now.macOs, 'macos');
      expect(h.now.sas, isNull);
      final saved = h.wait(h.paired.byId(h.mac.id));
      expect(saved, isNotNull);
      expect(saved!.publicKey, h.mac.staticPub);
      expect(saved.name, 'MacBook Pro');
      expect(saved.lastHost, '10.0.0.2');
      expect(saved.lastPort, 8765);
      expect(h.wait(h.paired.lastUsedId()), h.mac.id);
    });
  });

  test('pair: denied → failed(denied), nothing saved, no retry', () {
    runH((h) {
      h.mac.pairDecision = PairDecision.deny;
      h.session.pair(h.endpoint);
      h.settle();
      expect(h.now.state, SessionState.failed);
      expect(h.now.failure, SessionFailure.denied);
      expect(h.wait(h.paired.all()), isEmpty);
      h.settle(const Duration(seconds: 120));
      expect(h.mac.connects, 1);
    });
  });

  test('pair: pair_result timeout / rate_limited map to failures', () {
    runH((h) {
      h.mac.pairDecision = PairDecision.timeout;
      h.session.pair(h.endpoint);
      h.settle();
      expect(h.now.failure, SessionFailure.timeout);
      h.mac.pairDecision = PairDecision.rateLimited;
      h.session.pair(h.endpoint);
      h.settle();
      expect(h.now.state, SessionState.failed);
      expect(h.now.failure, SessionFailure.rateLimited);
    });
  });

  test('pair: no answer in 70s → failed(timeout)', () {
    runH((h) {
      h.mac.pairDecision = PairDecision.none;
      h.session.pair(h.endpoint);
      h.settle(const Duration(seconds: 69));
      expect(h.now.state, SessionState.awaitingApproval);
      h.settle(const Duration(seconds: 1));
      expect(h.now.state, SessionState.failed);
      expect(h.now.failure, SessionFailure.timeout);
      expect(h.mac.last.phoneClosed, isTrue);
      h.settle(const Duration(seconds: 60));
      expect(h.mac.connects, 1);
    });
  });

  test('pair: unreachable → failed(unreachable), never auto-retried', () {
    runH((h) {
      h.mac.reachable = false;
      h.session.pair(h.endpoint);
      h.settle();
      expect(h.now.state, SessionState.failed);
      expect(h.now.failure, SessionFailure.unreachable);
      h.settle(const Duration(seconds: 60));
      expect(h.mac.connects, 1);
    });
  });

  test('pair: plaintext errors are shown and not retried', () {
    for (final (code, f) in [
      ('version_mismatch', SessionFailure.versionMismatch),
      ('busy_pairing', SessionFailure.busyPairing),
      ('pairing_limited', SessionFailure.pairingLimited),
      ('protocol_error', SessionFailure.protocolError),
    ]) {
      runH((h) {
        h.mac.plaintextError = code;
        h.session.pair(h.endpoint);
        h.settle();
        expect(h.now.state, SessionState.failed, reason: code);
        expect(h.now.failure, f, reason: code);
        h.settle(const Duration(seconds: 30));
        expect(h.mac.connects, 1);
      });
    }
  });

  test('pair: hello_ack id differs from the discovered id → not trusted', () {
    runH((h) {
      final ep = MacEndpoint(
        name: 'x',
        host: '10.0.0.2',
        port: 8765,
        id: '0000000000000000',
      );
      h.session.pair(ep);
      h.settle();
      expect(h.now.state, SessionState.failed);
      expect(h.now.failure, SessionFailure.macIdentityChanged);
      expect(h.mac.last.phoneClosed, isTrue);
      expect(h.mac.last.receivedTypes, isEmpty);
    });
  });

  test('resume: known mac → connected without approval', () {
    runH((h) {
      h.resumeKnown();
      expect(h.now.state, SessionState.connected);
      expect(h.now.macName, 'MacBook Pro');
      expect(h.now.macOs, 'macos');
      expect(h.now.failure, isNull);
      expect(
        h.log.map((s) => s.state),
        isNot(contains(SessionState.awaitingApproval)),
      );
      expect(h.mac.connectUris.single, Uri.parse('ws://10.0.0.2:8765'));
    });
  });

  test('resume: mac key changed → macIdentityChanged shown, socket closed, '
      'keeps retrying, never trusts the new key', () {
    runH((h) {
      h.wait(X25519().newKeyPair().then((k) => h.mac.impostor = k));
      h.resumeKnown();
      expect(h.now.state, SessionState.reconnecting);
      expect(h.now.failure, SessionFailure.macIdentityChanged);
      expect(h.mac.last.phoneClosed, isTrue);
      expect(h.mac.last.receivedTypes, isEmpty);
      expect(h.mac.connects, 1);
      h.settle(const Duration(milliseconds: 500));
      expect(h.mac.connects, 2);
      expect(h.now.failure, SessionFailure.macIdentityChanged);
      // Pinned key unchanged.
      expect(h.wait(h.paired.byId(h.mac.id))!.publicKey, h.mac.staticPub);
      // The real Mac comes back.
      h.mac.impostor = null;
      h.settle(const Duration(seconds: 1));
      expect(h.now.state, SessionState.connected);
      expect(h.now.failure, isNull);
    });
  });

  test('resume: not_paired → failed(notPaired), no retry', () {
    runH((h) {
      final p = h.pairOffline();
      h.mac.trusted.clear();
      h.session.resume(p, h.endpoint);
      h.settle();
      expect(h.now.state, SessionState.failed);
      expect(h.now.failure, SessionFailure.notPaired);
      h.settle(const Duration(seconds: 60));
      expect(h.mac.connects, 1);
    });
  });

  test('resume: plaintext errors are shown but retrying continues', () {
    runH((h) {
      final p = h.pairOffline();
      h.mac.plaintextError = 'version_mismatch';
      h.session.resume(p, h.endpoint);
      h.settle();
      expect(h.now.state, SessionState.reconnecting);
      expect(h.now.failure, SessionFailure.versionMismatch);
      h.mac.plaintextError = 'protocol_error';
      h.settle(const Duration(milliseconds: 500));
      expect(h.now.failure, SessionFailure.protocolError);
      expect(h.now.state, SessionState.reconnecting);
      h.mac.plaintextError = null;
      h.settle(const Duration(seconds: 1));
      expect(h.now.state, SessionState.connected);
    });
  });

  test('resume: no hello_ack in 5s → socket closed, retry', () {
    runH((h) {
      h.mac.silent = true;
      h.resumeKnown();
      h.settle(const Duration(milliseconds: 4900));
      expect(h.mac.connects, 1);
      expect(h.mac.last.phoneClosed, isFalse);
      h.settle(const Duration(milliseconds: 100));
      expect(h.mac.last.phoneClosed, isTrue);
      expect(h.now.state, SessionState.reconnecting);
      h.settle(const Duration(milliseconds: 500));
      expect(h.mac.connects, 2);
    });
  });

  test('retry intervals are 0.5, 1, 2, 4, 8, 10, 10 s', () {
    runH((h) {
      final p = h.pairOffline();
      h.mac.reachable = false;
      final start = h.fa.elapsed;
      final times = <int>[];
      var n = 0;
      h.session.resume(p, h.endpoint);
      h.settle();
      if (h.mac.connects == 1) {
        n = 1;
        times.add(0);
      }
      for (var i = 0; i < 400; i++) {
        h.settle(const Duration(milliseconds: 100));
        if (h.mac.connects != n) {
          n = h.mac.connects;
          times.add((h.fa.elapsed - start).inMilliseconds);
        }
      }
      expect(times.take(8).toList(), [
        0,
        500,
        1500,
        3500,
        7500,
        15500,
        25500,
        35500,
      ]);
      expect(h.now.state, SessionState.reconnecting);
      expect(h.now.failure, SessionFailure.unreachable);
    });
  });

  test('drop while connected → reconnecting → connected again, no prompt', () {
    runH((h) {
      h.resumeKnown();
      h.log.clear();
      h.mac.last.drop();
      h.settle();
      expect(h.now.state, SessionState.reconnecting);
      h.settle(const Duration(milliseconds: 500));
      expect(h.now.state, SessionState.connected);
      expect(h.mac.connects, 2);
      expect(
        h.log.map((s) => s.state),
        isNot(contains(SessionState.awaitingApproval)),
      );
      expect(h.log.every((s) => s.busyHolder == null), isTrue);
    });
  });

  test('after pairing, a drop resumes (no new pair)', () {
    runH((h) {
      h.session.pair(h.endpoint);
      h.settle();
      expect(h.now.state, SessionState.connected);
      h.mac.last.drop();
      h.settle(const Duration(milliseconds: 500));
      expect(h.now.state, SessionState.connected);
      expect(h.mac.connects, 2);
    });
  });

  test('onAppResumed reconnects immediately', () {
    runH((h) {
      final p = h.pairOffline();
      h.mac.reachable = false;
      h.session.resume(p, h.endpoint);
      h.settle(const Duration(seconds: 16));
      final before = h.mac.connects;
      h.mac.reachable = true;
      h.session.onAppResumed();
      h.settle();
      expect(h.mac.connects, before + 1);
      expect(h.now.state, SessionState.connected);
    });
  });

  test('onAppPaused stops retrying until resumed', () {
    runH((h) {
      final p = h.pairOffline();
      h.mac.reachable = false;
      h.session.resume(p, h.endpoint);
      h.settle();
      h.session.onAppPaused();
      h.settle(const Duration(seconds: 60));
      expect(h.mac.connects, 1);
      h.mac.reachable = true;
      h.session.onAppResumed();
      h.settle();
      expect(h.now.state, SessionState.connected);
    });
  });

  test('onAppResumed while connected: dead link detected by ping probe', () {
    runH((h) {
      h.resumeKnown();
      h.mac.ignorePing = true;
      h.session.onAppResumed();
      h.settle();
      expect(h.mac.last.receivedTypes, ['ping']);
      h.mac.ignorePing = false;
      h.settle(const Duration(seconds: 1));
      expect(h.mac.connects, 2);
      expect(h.now.state, SessionState.connected);
    });
  });

  test('onAppResumed while connected: live link kept', () {
    runH((h) {
      h.resumeKnown();
      h.session.onAppResumed();
      h.settle(const Duration(seconds: 5));
      expect(h.mac.connects, 1);
      expect(h.now.state, SessionState.connected);
    });
  });

  test('busy → status.busyHolder set; takeover → connected', () {
    runH((h) {
      h.mac.busyHolder = 'iPhone A';
      h.resumeKnown();
      expect(h.now.busyHolder, 'iPhone A');
      expect(h.now.state, isNot(SessionState.connected));
      h.session.takeover();
      h.settle();
      expect(h.mac.last.receivedTypes, ['takeover']);
      expect(h.now.state, SessionState.connected);
      expect(h.now.busyHolder, isNull);
    });
  });

  test('busy after pair approval → takeover → connected', () {
    runH((h) {
      h.mac.busyHolder = 'iPhone A';
      h.session.pair(h.endpoint);
      h.settle();
      expect(h.now.busyHolder, 'iPhone A');
      h.session.takeover();
      h.settle();
      expect(h.now.state, SessionState.connected);
    });
  });

  test('taken_over error → failed(takenOver), no retry', () {
    runH((h) {
      h.resumeKnown();
      h.mac.last.sendError('taken_over');
      h.mac.last.drop();
      h.settle();
      expect(h.now.state, SessionState.failed);
      expect(h.now.failure, SessionFailure.takenOver);
      h.settle(const Duration(seconds: 60));
      expect(h.mac.connects, 1);
    });
  });

  test('taken_over on an abandoned socket is ignored', () {
    runH((h) {
      final p = h.pairOffline();
      h.session.resume(p, h.endpoint);
      h.settle();
      final old = h.mac.last;
      h.session.resume(p, h.endpoint);
      h.settle();
      expect(h.mac.connects, 2);
      expect(old.phoneClosed, isTrue);
      old.sendEncrypted({'type': 'error', 'code': 'taken_over'}, force: true);
      h.settle();
      expect(h.now.state, SessionState.connected);
      expect(h.now.failure, isNull);
    });
  });

  test('exactly one live connection: old socket closed before new one', () {
    runH((h) {
      final p = h.pairOffline();
      h.mac.pairDecision = PairDecision.none;
      h.session.pair(h.endpoint);
      h.settle();
      final first = h.mac.last;
      h.session.resume(p, h.endpoint);
      h.settle();
      expect(first.phoneClosed, isTrue);
      expect(h.mac.conns.where((c) => !c.closed).length, 1);
      expect(h.now.state, SessionState.connected);
    });
  });

  test('mac_permission_missing keeps connection and sets warning', () {
    runH((h) {
      h.mac.permissionMissing = true;
      h.resumeKnown();
      expect(h.now.state, SessionState.connected);
      expect(h.now.macPermissionMissing, isTrue);
      expect(h.mac.last.phoneClosed, isFalse);
      h.mac.last.sendEncrypted({'type': 'mac_permission_ok'});
      h.settle();
      expect(h.now.macPermissionMissing, isFalse);
      expect(h.now.state, SessionState.connected);
      h.settle(const Duration(seconds: 30));
      expect(h.mac.connects, 1);
    });
  });

  test('send before connected is dropped silently (no throw)', () {
    runH((h) {
      h.mac.pairDecision = PairDecision.none;
      h.session.send(RemoDeckMessage.mouseMove(1, 2));
      h.session.pair(h.endpoint);
      h.settle();
      h.session.send(RemoDeckMessage.mouseMove(1, 2));
      h.settle();
      h.mac.last.approve();
      h.settle();
      expect(h.mac.last.receivedTypes, isEmpty);
      h.session.send(RemoDeckMessage.mouseMove(3, 4));
      h.session.send(RemoDeckMessage.keyPress('a'));
      h.settle();
      expect(h.mac.last.receivedTypes, ['mouse_move', 'key_press']);
      expect(h.mac.last.received.first['dx'], 3);
    });
  });

  test(
    'clipboard_sync from Mac is delivered; echo of our own text dropped',
    () {
      runH((h) {
        h.resumeKnown();
        h.session.send(RemoDeckMessage.clipboardSync('mine'));
        h.settle();
        h.mac.last.sendEncrypted({'type': 'clipboard_sync', 'text': 'mine'});
        h.mac.last.sendEncrypted({'type': 'clipboard_sync', 'text': 'theirs'});
        h.settle();
        expect(h.clips, ['theirs']);
      });
    },
  );

  test('unknown encrypted messages are ignored', () {
    runH((h) {
      h.resumeKnown();
      h.mac.last.sendEncrypted({'type': 'future_thing'});
      h.settle();
      expect(h.now.state, SessionState.connected);
    });
  });

  test('disconnect stops everything and goes idle', () {
    runH((h) {
      h.resumeKnown();
      h.session.disconnect();
      h.settle(const Duration(seconds: 60));
      expect(h.now.state, SessionState.idle);
      expect(h.mac.last.phoneClosed, isTrue);
      expect(h.mac.connects, 1);
    });
  });

  test('forget removes the Mac and stops reconnecting to it', () {
    runH((h) {
      h.resumeKnown();
      h.wait(h.session.forget(h.mac.id));
      expect(h.wait(h.paired.byId(h.mac.id)), isNull);
      expect(h.now.state, SessionState.idle);
      h.settle(const Duration(seconds: 60));
      expect(h.mac.connects, 1);
    });
  });
}
