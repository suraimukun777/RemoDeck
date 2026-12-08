/// iPhone-side connection manager (protocol/PROTOCOL.md §4, §5, §7, §8.2).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:web_socket_channel/io.dart';

import '../models/message.dart';
import '../protocol/frame_cipher.dart';
import '../protocol/handshake.dart';
import '../protocol/wire.dart';
import 'discovery_service.dart';
import 'identity_store.dart';
import 'paired_mac_store.dart';

/// A WebSocket as seen by [RemoteSession]: `String` items are text frames,
/// `List<int>` items are binary frames (both directions).
abstract class WireSocket {
  Stream<dynamic> get stream;
  void add(dynamic data);
  Future<void> close();
}

/// Largest handshake text frame either side may send (§2).
const maxHandshakeBytes = 4096;

typedef WireConnector = Future<WireSocket> Function(Uri uri);

/// Production connector: `web_socket_channel`, 5 s connect timeout (§4.9),
/// WebSocket ping control frames every 5 s to detect a vanished Mac (§2).
Future<WireSocket> connectWebSocket(Uri uri) async {
  const timeout = Duration(seconds: 5);
  final ch = IOWebSocketChannel.connect(
    uri,
    pingInterval: timeout,
    connectTimeout: timeout,
  );
  try {
    await ch.ready.timeout(timeout);
  } catch (_) {
    unawaited(ch.sink.close().catchError((_) {}));
    rethrow;
  }
  return _ChannelSocket(ch);
}

class _ChannelSocket implements WireSocket {
  _ChannelSocket(this._ch);
  final IOWebSocketChannel _ch;

  @override
  Stream<dynamic> get stream => _ch.stream;

  @override
  void add(dynamic data) {
    try {
      _ch.sink.add(data);
    } catch (_) {
      // Sink already closed; the stream's onDone reports the drop.
    }
  }

  @override
  Future<void> close() async {
    try {
      await _ch.sink.close();
    } catch (_) {}
  }
}

/// `busy` (§8.2 BUSY) is represented as [connecting] / [reconnecting] with
/// [SessionStatus.busyHolder] set. If the Mac closes the busy connection
/// before the user answers, the state is [reconnecting] with [busyHolder]
/// kept and no auto-retry until [RemoteSession.takeover] or
/// [RemoteSession.disconnect].
enum SessionState {
  idle,
  connecting,
  awaitingApproval,
  connected,
  reconnecting,
  failed,
}

enum SessionFailure {
  /// Connect failed / timed out, hello_ack timeout, the Mac closed the
  /// connection, or the link was lost while connected (incl. a failed
  /// resume probe).
  unreachable,

  /// Encrypted `pair_result(false, "denied")` (final).
  denied,

  /// Encrypted `pair_result(false, "timeout")` or no `pair_result` in 70 s.
  timeout,

  /// Encrypted `pair_result(false, "rate_limited")` (final).
  rateLimited,

  /// Encrypted `error: not_paired` (final).
  notPaired,

  /// Plaintext `version_mismatch` (not final for resume).
  versionMismatch,

  /// `hello_ack.s` differs from the pinned key, or `hello_ack.id` differs
  /// from the discovered id. Never offers to accept the new key.
  macIdentityChanged,

  /// Encrypted `error: taken_over` on the current connection (final).
  takenOver,

  /// Kept for the UI; the live warning is [SessionStatus.macPermissionMissing].
  macPermissionMissing,

  /// Set by the UI from discovery (iOS local network permission).
  localNetworkDenied,

  /// Plaintext `busy_pairing`.
  busyPairing,

  /// Plaintext `pairing_limited`.
  pairingLimited,

  /// Plaintext or encrypted `protocol_error`, a malformed reply, a frame that
  /// failed to decrypt or seal, or a text frame after the handshake.
  protocolError,

  /// The paired Mac could not be saved to the Keychain after approval. The
  /// session stays connected, but the pairing will not survive a restart.
  storageFailed,

  /// The local identity key is corrupt or the display name is invalid.
  /// Final (not retried): retrying cannot fix it.
  localError,
}

class SessionStatus {
  const SessionStatus({
    required this.state,
    this.macId,
    this.macName,
    this.macOs,
    this.sas,
    this.failure,
    this.busyHolder,
    this.macPermissionMissing = false,
  });

  static const idle = SessionStatus(state: SessionState.idle);

  final SessionState state;
  final String? macId;
  final String? macName;
  final String? macOs;

  /// Six digits while [SessionState.awaitingApproval].
  final String? sas;

  /// Why the session failed ([SessionState.failed]) or why the last attempt
  /// failed while [SessionState.reconnecting].
  final SessionFailure? failure;

  /// Set when the Mac answered `busy`; call [RemoteSession.takeover] or
  /// [RemoteSession.disconnect].
  final String? busyHolder;

  /// Non-closing warning (`mac_permission_missing` until `mac_permission_ok`).
  final bool macPermissionMissing;

  @override
  String toString() =>
      'SessionStatus(${state.name}, mac=$macName, failure=${failure?.name}, '
      'busy=$busyHolder, sas=${sas == null ? null : '<hidden>'}, '
      'perm=$macPermissionMissing)';
}

enum _Phase {
  opening,
  waitHelloAck,
  waitFirst,
  awaitApproval,
  waitAdmission,
  busy,
  takeoverSent,
  connected,
}

class _Target {
  _Target(this.mac, this.at);
  final PairedMac mac;
  final MacEndpoint at;
}

class _Conn {
  _Conn(this.mode, this.endpoint, this.pinned);
  final HelloMode mode;
  final MacEndpoint endpoint;

  /// Pinned Mac for `resume`; null for `pair`.
  final PairedMac? pinned;
  WireSocket? socket;
  StreamSubscription<dynamic>? sub;
  FrameCipher? cipher;
  _Phase phase = _Phase.opening;
  Timer? timer;
  Timer? probe;
  bool closed = false;
  bool approved = false;
  Future<void> rx = Future.value();
  Future<void> tx = Future.value();
  late Hello hello;
  late SimpleKeyPair identity;
  SimpleKeyPair? ephemeral;
  late List<int> identityPub;
  late List<int> ephemeralPub;
  HelloAck? ack;
}

class RemoteSession {
  RemoteSession({
    required IdentityStore identity,
    required PairedMacStore paired,
    required WireConnector connect,
    this.approvalTimeout = const Duration(seconds: 70),
  }) : _identity = identity,
       _paired = paired,
       _connect = connect;

  /// Global Constraints: 0.5, 1, 2, 4, 8, 10, 10… s.
  static const retryDelays = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 10),
  ];
  static const connectTimeout = Duration(seconds: 5);
  static const helloAckTimeout = Duration(seconds: 5);
  static const firstMessageTimeout = Duration(seconds: 10);

  /// After `onAppResumed` while connected: no frame within this → reconnect.
  static const resumeProbeTimeout = Duration(seconds: 1);

  /// iPhone wait for `pair_result` after `confirm` (§4.9: 70 s).
  final Duration approvalTimeout;

  final IdentityStore _identity;
  final PairedMacStore _paired;
  final WireConnector _connect;

  final _statusCtl = StreamController<SessionStatus>.broadcast();
  final _clipCtl = StreamController<String>.broadcast();
  SessionStatus _current = SessionStatus.idle;

  _Conn? _conn;
  _Target? _target;
  Timer? _retryTimer;
  int _retryIndex = 0;
  bool _paused = false;
  String? _lastSentClipboard;

  /// The Mac closed a `busy` connection before the user answered: wait for
  /// the user (no auto-retry).
  bool _busyParked = false;

  /// The user chose to switch; answer the next `busy` with `takeover`
  /// without asking again.
  bool _pendingTakeover = false;
  Timer? _pendingTakeoverTimer;

  /// How long a "Switch" answer waits for the next `busy`.
  static const pendingTakeoverLifetime = Duration(seconds: 60);

  void _armPendingTakeover() {
    _pendingTakeover = true;
    _pendingTakeoverTimer?.cancel();
    _pendingTakeoverTimer = Timer(
      pendingTakeoverLifetime,
      _clearPendingTakeover,
    );
  }

  void _clearPendingTakeover() {
    _pendingTakeover = false;
    _pendingTakeoverTimer?.cancel();
    _pendingTakeoverTimer = null;
  }

  /// Saving the paired Mac failed this session (sticky [SessionFailure.storageFailed]).
  bool _saveFailed = false;

  /// The Mac whose save failed; following it to a new address keeps the warning.
  String? _saveFailedFor;

  void _resetFlags({String? keepSaveFailedFor}) {
    _busyParked = false;
    _clearPendingTakeover();
    if (keepSaveFailedFor == null || keepSaveFailedFor != _saveFailedFor) {
      _saveFailed = false;
      _saveFailedFor = null;
    }
  }

  Stream<SessionStatus> get status => _statusCtl.stream;
  SessionStatus get current => _current;
  Stream<String> get clipboardFromMac => _clipCtl.stream;

  void _emit(SessionStatus s) {
    _current = s;
    if (!_statusCtl.isClosed) _statusCtl.add(s);
  }

  void _update({
    required SessionState state,
    SessionFailure? failure,
    String? sas,
    String? busyHolder,
    bool macPermissionMissing = false,
    String? macName,
    String? macOs,
    String? macId,
  }) => _emit(
    SessionStatus(
      state: state,
      macId: macId ?? _current.macId,
      macName: macName ?? _current.macName,
      macOs: macOs ?? _current.macOs,
      sas: sas,
      failure:
          failure ??
          (state == SessionState.connected && _saveFailed
              ? SessionFailure.storageFailed
              : null),
      busyHolder: busyHolder,
      macPermissionMissing: macPermissionMissing,
    ),
  );

  // MARK: - Public API

  /// First pairing (user initiated; never auto-retried, §4.6).
  Future<void> pair(MacEndpoint mac) async {
    _target = null;
    _cancelRetry();
    _resetFlags();
    _emit(
      SessionStatus(
        state: SessionState.connecting,
        macId: mac.id,
        macName: mac.name,
      ),
    );
    _start(_Conn(HelloMode.pair, mac, null));
  }

  /// Reconnect to a paired Mac; keeps retrying until connected or a final
  /// (encrypted) failure.
  Future<void> resume(PairedMac mac, MacEndpoint at) async {
    _target = _Target(mac, at);
    _cancelRetry();
    _resetFlags(keepSaveFailedFor: mac.id);
    _retryIndex = 0;
    _emit(
      SessionStatus(
        state: SessionState.connecting,
        macId: mac.id,
        macName: mac.name,
      ),
    );
    _start(_Conn(HelloMode.resume, at, mac));
  }

  /// Answer to `busy`: replace the other device (§4.8).
  /// If the busy connection was already closed by the Mac, reconnects and
  /// answers the next `busy` with `takeover` automatically.
  void takeover() {
    final c = _conn;
    if (c == null || c.phase != _Phase.busy) {
      final t = _target;
      if (!_busyParked || t == null) return;
      _busyParked = false;
      _armPendingTakeover();
      _cancelRetry();
      _retryIndex = 0;
      _update(state: SessionState.reconnecting);
      _start(_Conn(HelloMode.resume, t.at, t.mac));
      return;
    }
    _sendTakeover(c);
  }

  void _sendTakeover(_Conn c) {
    _clearPendingTakeover();
    c.phase = _Phase.takeoverSent;
    _sendJson(c, RemoDeckMessage.takeover().toJson());
    c.timer = Timer(
      firstMessageTimeout,
      () => _fail(c, SessionFailure.unreachable),
    );
    _update(state: _current.state);
  }

  /// Sends a control message; silently dropped unless connected.
  void send(RemoDeckMessage m) {
    final c = _conn;
    if (c == null || c.phase != _Phase.connected) return;
    if (m.type == 'clipboard_sync') _lastSentClipboard = m.text;
    _sendJson(c, m.toJson());
  }

  void onAppResumed() {
    _paused = false;
    final t = _target;
    if (t == null || _busyParked) return;
    final c = _conn;
    if (c == null) {
      _cancelRetry();
      _retryIndex = 0;
      _update(state: SessionState.reconnecting, failure: _current.failure);
      _start(_Conn(HelloMode.resume, t.at, t.mac));
    } else if (c.phase == _Phase.connected) {
      // The socket may have died while suspended: probe with an app-level
      // ping (allowed only while ACTIVE, §6.2).
      c.probe?.cancel();
      c.probe = Timer(
        resumeProbeTimeout,
        () => _fail(c, SessionFailure.unreachable, retryNow: true),
      );
      _sendJson(c, RemoDeckMessage.ping().toJson());
    }
    // A handshake in progress is left alone.
  }

  void onAppPaused() {
    _paused = true;
    _cancelRetry();
    _clearPendingTakeover();
    _conn?.probe?.cancel();
  }

  Future<void> forget(String macId) async {
    if (_target?.mac.id == macId ||
        _conn?.ack?.id == macId ||
        _current.macId == macId) {
      disconnect();
    }
    await _paired.remove(macId);
  }

  void disconnect() {
    _target = null;
    _cancelRetry();
    _closeConn();
    _resetFlags();
    _lastSentClipboard = null;
    _emit(SessionStatus.idle);
  }

  void dispose() {
    disconnect();
    _statusCtl.close();
    _clipCtl.close();
  }

  // MARK: - Connection

  bool _isCurrent(_Conn c) => identical(_conn, c) && !c.closed;

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  /// Exactly one live connection: the old socket is closed first.
  void _start(_Conn c) {
    _closeConn();
    _conn = c;
    unawaited(_open(c));
  }

  void _closeConn() {
    final c = _conn;
    _conn = null;
    if (c == null) return;
    c.closed = true;
    c.timer?.cancel();
    c.probe?.cancel();
    unawaited(c.sub?.cancel());
    final s = c.socket;
    if (s != null) unawaited(s.close().catchError((_) {}));
  }

  /// Local inputs for `hello`. Throws on a corrupt identity key or an invalid
  /// display name.
  Future<void> _prepare(_Conn c) async {
    c.identity = await _identity.loadOrCreateKey();
    final name = await _identity.displayName();
    final eph = await X25519().newKeyPair();
    c.ephemeral = eph;
    c.identityPub = (await c.identity.extractPublicKey()).bytes;
    c.ephemeralPub = (await eph.extractPublicKey()).bytes;
    c.hello = Hello.forKeys(
      mode: c.mode,
      name: name,
      staticPub: c.identityPub,
      ephemeralPub: c.ephemeralPub,
    );
  }

  Future<void> _open(_Conn c) async {
    try {
      await _prepare(c);
    } on StateError {
      // Corrupt identity key: retrying cannot help.
      return _fail(c, SessionFailure.localError, isFinal: true);
    } on ArgumentError {
      // Invalid display name.
      return _fail(c, SessionFailure.localError, isFinal: true);
    } on FormatException {
      return _fail(c, SessionFailure.localError, isFinal: true);
    } catch (_) {
      // Transient (e.g. Keychain not readable right after unlock): retry.
      return _fail(c, SessionFailure.unreachable);
    }
    try {
      if (!_isCurrent(c)) return;
      final pending = _connect(c.endpoint.wsUri);
      final WireSocket socket;
      try {
        socket = await pending.timeout(connectTimeout);
      } on TimeoutException {
        // Close the socket if the connect completes after the timeout.
        unawaited(pending.then((s) => s.close()).catchError((Object _) {}));
        rethrow;
      }
      if (!_isCurrent(c)) {
        unawaited(socket.close().catchError((_) {}));
        return;
      }
      c.socket = socket;
      c.sub = socket.stream.listen(
        (d) {
          if (!_isCurrent(c)) return;
          c.rx = c.rx.then((_) => _onData(c, d)).catchError((Object _) {
            _fail(c, SessionFailure.protocolError);
          });
        },
        onDone: () => _onClosed(c),
        onError: (Object _) => _onClosed(c),
        cancelOnError: true,
      );
      c.phase = _Phase.waitHelloAck;
      c.timer = Timer(
        helloAckTimeout,
        () => _fail(c, SessionFailure.unreachable),
      );
      // The exact text of `hello.bytes` (lossless: it is valid UTF-8).
      socket.add(c.hello.toJson());
    } catch (_) {
      _fail(c, SessionFailure.unreachable);
    }
  }

  void _onClosed(_Conn c) {
    if (!_isCurrent(c)) return;
    // Wait for frames already queued (e.g. a final `error`) to be processed.
    c.rx.whenComplete(() => _fail(c, SessionFailure.unreachable));
  }

  Future<void> _onData(_Conn c, dynamic d) async {
    if (!_isCurrent(c)) return;
    if (c.phase == _Phase.waitHelloAck) return _onHandshakeReply(c, d);
    if (d is String || d is! List<int>) {
      // Text frame after the handshake (§1, §7).
      return _fail(c, SessionFailure.protocolError);
    }
    final Uint8List plain;
    try {
      plain = await c.cipher!.open(d);
    } on FrameException {
      return _fail(c, SessionFailure.protocolError);
    }
    if (!_isCurrent(c)) return;
    final MacMessage m;
    try {
      m = MacMessage.decode(plain);
    } on WireException {
      return _fail(c, SessionFailure.protocolError);
    }
    _onMessage(c, m);
  }

  Future<void> _onHandshakeReply(_Conn c, dynamic d) async {
    if (d is! String) return _fail(c, SessionFailure.protocolError);
    final bytes = utf8.encode(d);
    // Handshake text frames are at most 4096 bytes (§2).
    if (bytes.length > maxHandshakeBytes) {
      return _fail(c, SessionFailure.protocolError);
    }
    final HandshakeReply reply;
    try {
      reply = HandshakeReply.decodeBytes(bytes);
    } on WireException catch (e) {
      return _fail(
        c,
        e.kind == WireError.unsupportedVersion
            ? SessionFailure.versionMismatch
            : SessionFailure.protocolError,
      );
    }
    switch (reply) {
      case PlaintextError(:final code):
        return _fail(c, switch (code) {
          ErrorCode.versionMismatch => SessionFailure.versionMismatch,
          ErrorCode.busyPairing => SessionFailure.busyPairing,
          ErrorCode.pairingLimited => SessionFailure.pairingLimited,
          _ => SessionFailure.protocolError,
        });
      case HelloAck ack:
        final pinned = c.pinned;
        if (pinned != null &&
            !constantTimeEquals(ack.staticPub, pinned.publicKey)) {
          return _fail(c, SessionFailure.macIdentityChanged);
        }
        final wantId = c.endpoint.id ?? pinned?.id;
        if (wantId != null && ack.id != wantId) {
          return _fail(c, SessionFailure.macIdentityChanged);
        }
        final SessionKeys keys;
        try {
          keys = await deriveSessionKeys(
            isInitiator: true,
            localStatic: c.identity,
            localEphemeral: c.ephemeral!,
            remoteStatic: SimplePublicKey(
              ack.staticPub,
              type: KeyPairType.x25519,
            ),
            remoteEphemeral: SimplePublicKey(
              ack.ephemeralPub,
              type: KeyPairType.x25519,
            ),
            helloBytes: c.hello.bytes,
            helloAckBytes: ack.rawBytes,
          );
        } on HandshakeException {
          return _fail(c, SessionFailure.protocolError);
        }
        if (!_isCurrent(c)) return;
        c.timer?.cancel();
        c.ephemeral = null;
        c.ack = ack;
        c.cipher = FrameCipher(
          sendKey: keys.initiatorToResponder,
          receiveKey: keys.responderToInitiator,
        );
        c.socket!.add(Reveal(s: c.identityPub, e: c.ephemeralPub).toJson());
        _sendJson(c, Confirm.toJson());
        if (c.mode == HelloMode.pair) {
          c.phase = _Phase.awaitApproval;
          c.timer = Timer(
            approvalTimeout,
            () => _fail(c, SessionFailure.timeout),
          );
          _update(
            state: SessionState.awaitingApproval,
            sas: keys.sas,
            macName: ack.name,
            macId: ack.id,
          );
        } else {
          c.phase = _Phase.waitFirst;
          c.timer = Timer(
            firstMessageTimeout,
            () => _fail(c, SessionFailure.unreachable),
          );
        }
    }
  }

  void _onMessage(_Conn c, MacMessage m) {
    c.probe?.cancel();
    c.probe = null;
    switch (m) {
      case TakenOver():
        return _fail(c, SessionFailure.takenOver, isFinal: true);
      case NotPaired():
        return _fail(c, SessionFailure.notPaired, isFinal: true);
      case MacError():
        return _fail(c, SessionFailure.protocolError);
      case PairResult(:final approved, :final reason):
        if (c.phase != _Phase.awaitApproval) {
          return _fail(c, SessionFailure.protocolError);
        }
        c.timer?.cancel();
        if (!approved) {
          return _fail(c, switch (reason) {
            PairFailureReason.timeout => SessionFailure.timeout,
            PairFailureReason.rateLimited => SessionFailure.rateLimited,
            _ => SessionFailure.denied,
          }, isFinal: true);
        }
        c.approved = true;
        _savePaired(c);
        c.phase = _Phase.waitAdmission;
        c.timer = Timer(
          firstMessageTimeout,
          () => _fail(c, SessionFailure.unreachable),
        );
        _update(state: SessionState.connecting);
      case Busy(:final holder):
        if (c.phase != _Phase.waitFirst && c.phase != _Phase.waitAdmission) {
          return _fail(c, SessionFailure.protocolError);
        }
        c.timer?.cancel();
        c.phase = _Phase.busy;
        if (_pendingTakeover) {
          // The user already chose to switch (§8.2 BUSY is their decision).
          _sendTakeover(c);
          return;
        }
        _update(state: _current.state, busyHolder: holder);
      case Connected(:final name, :final os):
        if (c.phase != _Phase.waitFirst &&
            c.phase != _Phase.waitAdmission &&
            c.phase != _Phase.takeoverSent) {
          return _fail(c, SessionFailure.protocolError);
        }
        c.timer?.cancel();
        c.phase = _Phase.connected;
        _retryIndex = 0;
        _clearPendingTakeover();
        _busyParked = false;
        _update(state: SessionState.connected, macName: name, macOs: os);
        _rememberEndpoint(c);
      case MacPermissionMissing():
        if (c.phase == _Phase.connected) {
          _update(state: SessionState.connected, macPermissionMissing: true);
        }
      case MacPermissionOk():
        if (c.phase == _Phase.connected) {
          _update(state: SessionState.connected);
        }
      case ClipboardFromMac(:final text):
        if (c.phase != _Phase.connected) return;
        if (text == _lastSentClipboard) {
          _lastSentClipboard = null;
          return;
        }
        if (!_clipCtl.isClosed) _clipCtl.add(text);
      case Pong():
      case UnknownMacMessage():
        break;
    }
  }

  void _savePaired(_Conn c) {
    final ack = c.ack!;
    final p = PairedMac(
      id: ack.id,
      name: ack.name,
      publicKey: ack.staticPub,
      lastHost: c.endpoint.host,
      lastPort: c.endpoint.port,
      pairedAt: DateTime.now().toUtc(),
    );
    // From now on drops are resumed (never re-paired automatically).
    _target = _Target(p, c.endpoint);
    unawaited(
      _paired.save(p).then((_) => _paired.setLastUsed(p.id)).catchError((
        Object _,
      ) {
        // Surface it; this session keeps working from memory.
        _saveFailed = true;
        _saveFailedFor = p.id;
        if (identical(_target?.mac, p)) {
          _update(
            state: _current.state,
            failure: SessionFailure.storageFailed,
            busyHolder: _current.busyHolder,
            macPermissionMissing: _current.macPermissionMissing,
          );
        }
      }),
    );
  }

  void _rememberEndpoint(_Conn c) {
    final t = _target;
    if (c.mode != HelloMode.resume || t == null) return;
    final m = t.mac;
    final changed =
        m.lastHost != c.endpoint.host || m.lastPort != c.endpoint.port;
    final updated =
        changed
            ? PairedMac(
              id: m.id,
              name: m.name,
              publicKey: m.publicKey,
              lastHost: c.endpoint.host,
              lastPort: c.endpoint.port,
              pairedAt: m.pairedAt,
            )
            : m;
    _target = _Target(updated, t.at);
    unawaited(
      (changed ? _paired.save(updated) : Future<void>.value())
          .then((_) => _paired.setLastUsed(m.id))
          .catchError((Object _) {}),
    );
  }

  /// Seal-then-send strictly in order (FrameCipher requirement).
  void _sendJson(_Conn c, String json) {
    c.tx = c.tx
        .then((_) async {
          if (c.closed) return;
          final Uint8List frame;
          try {
            frame = await c.cipher!.seal(utf8.encode(json));
          } on FrameException catch (e) {
            // Too large (e.g. clipboard): drop the message (§5.1).
            if (e.kind != FrameError.tooLarge) {
              _fail(c, SessionFailure.protocolError);
            }
            return;
          }
          if (c.closed) return;
          c.socket!.add(frame);
        })
        .catchError((Object _) {
          // Any other error (e.g. socket.add threw): the link is unusable. Catching
          // here also keeps the chain completing for later sends.
          _fail(c, SessionFailure.protocolError);
        });
  }

  /// Ends connection [c]. Final failures (encrypted denied / not_paired /
  /// taken_over) stop auto-reconnect; anything else retries while a paired
  /// target exists (§7, §8.2). `pair` before approval has no target and so
  /// is never retried.
  void _fail(
    _Conn c,
    SessionFailure? failure, {
    bool isFinal = false,
    bool retryNow = false,
  }) {
    if (!_isCurrent(c)) return;
    final phase = c.phase;
    _closeConn();
    if (isFinal) {
      _target = null;
      _clearPendingTakeover();
      _busyParked = false;
    }
    final t = _target;
    if (t == null) {
      _cancelRetry();
      _update(state: SessionState.failed, failure: failure);
      return;
    }
    if (phase == _Phase.takeoverSent) _armPendingTakeover();
    if (phase == _Phase.busy) {
      // Unanswered busy closed by the Mac: wait for the user's decision.
      _cancelRetry();
      _busyParked = true;
      _update(
        state: SessionState.reconnecting,
        failure: failure,
        busyHolder: _current.busyHolder,
      );
      return;
    }
    _update(state: SessionState.reconnecting, failure: failure);
    _cancelRetry();
    if (_paused) return;
    if (retryNow) {
      _retryIndex = 0;
      _start(_Conn(HelloMode.resume, t.at, t.mac));
      return;
    }
    final d =
        retryDelays[_retryIndex < retryDelays.length
            ? _retryIndex
            : retryDelays.length - 1];
    _retryIndex++;
    _retryTimer = Timer(d, () {
      _retryTimer = null;
      final t = _target;
      if (t == null || _conn != null) return;
      _start(_Conn(HelloMode.resume, t.at, t.mac));
    });
  }
}
