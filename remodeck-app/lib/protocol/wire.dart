/// RemoDeck v1 wire messages (protocol/PROTOCOL.md §4, §6, §7).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'handshake.dart';

enum WireError {
  /// Not JSON, not an object, missing field or wrong field type.
  malformed,

  /// `type` is not the one expected here.
  unknownType,

  /// A field has a value outside its allowed set (e.g. `mode`).
  invalidValue,

  /// Not canonical standard base64 of exactly 32 bytes (§3.2).
  invalidBase64,

  /// A public key that is not in canonical form (§3.1).
  nonCanonicalKey,

  /// `hello_ack.v != 1`.
  unsupportedVersion,

  /// `hello_ack.id != macId(hello_ack.s)` (§4.3).
  idMismatch,
}

class WireException implements Exception {
  final WireError kind;
  final String? detail;
  const WireException(this.kind, [this.detail]);

  @override
  String toString() =>
      'WireException(${kind.name}${detail == null ? '' : ': $detail'})';
}

const protocolVersion = 1;

final _b64of32 = RegExp(r'^[A-Za-z0-9+/]{43}=$');

/// §3.2: canonical standard base64 (padding, no line breaks, unused bits
/// zero) decoding to exactly 32 bytes.
Uint8List decodeStrict32(String s) {
  if (!_b64of32.hasMatch(s)) throw WireException(WireError.invalidBase64, s);
  final Uint8List d;
  try {
    d = base64Decode(s);
  } on FormatException {
    throw WireException(WireError.invalidBase64, s);
  }
  if (d.length != 32 || base64Encode(d) != s) {
    throw WireException(WireError.invalidBase64, s);
  }
  return d;
}

/// [decodeStrict32] plus the §3.1 canonical public key check.
Uint8List decodeStrictKey(String s) {
  final d = decodeStrict32(s);
  if (!isCanonicalX25519(d)) throw WireException(WireError.nonCanonicalKey, s);
  return d;
}

Map<String, dynamic> _object(List<int> utf8Json) {
  try {
    return _objectFromString(utf8.decode(utf8Json));
  } on FormatException {
    throw const WireException(WireError.malformed, 'not UTF-8');
  }
}

Map<String, dynamic> _objectFromString(String text) {
  final Object? o;
  try {
    o = jsonDecode(text);
  } on FormatException {
    throw const WireException(WireError.malformed, 'not JSON');
  }
  if (o is! Map<String, dynamic>) {
    throw const WireException(WireError.malformed, 'not an object');
  }
  return o;
}

String _str(Map<String, dynamic> o, String k) {
  final v = o[k];
  if (v is! String) throw WireException(WireError.malformed, k);
  return v;
}

int _int(Map<String, dynamic> o, String k) {
  final v = o[k];
  if (v is! int) throw WireException(WireError.malformed, k);
  return v;
}

void _expectType(Map<String, dynamic> o, String type) {
  if (_str(o, 'type') != type) throw WireException(WireError.unknownType, type);
}

// MARK: - Handshake (plaintext text frames)

enum HelloMode { pair, resume }

/// ① iPhone -> Mac (§4.1).
class Hello {
  final int v;
  final HelloMode mode;

  /// 1..64 UTF-16 code units.
  final String name;

  /// `SHA-256(s_i.pub || e_i.pub)`, 32 bytes.
  final Uint8List commit;

  Hello({
    required this.mode,
    required this.name,
    required List<int> commit,
    this.v = protocolVersion,
  }) : commit = Uint8List.fromList(commit) {
    if (name.isEmpty || name.length > 64) {
      throw ArgumentError.value(
        name,
        'name',
        'must be 1..64 UTF-16 code units',
      );
    }
    if (commit.length != 32) {
      throw ArgumentError.value(commit.length, 'commit', 'must be 32 bytes');
    }
  }

  factory Hello.forKeys({
    required HelloMode mode,
    required String name,
    required List<int> staticPub,
    required List<int> ephemeralPub,
  }) => Hello(
    mode: mode,
    name: name,
    commit: commitment(staticPub, ephemeralPub),
  );

  /// The exact UTF-8 payload of the text frame, computed once.
  ///
  /// Callers MUST send exactly these bytes (or [toJson], which is the same
  /// text) and pass these same bytes, unchanged, as `helloBytes` to
  /// `deriveSessionKeys` (§4.5: `th` covers the bytes actually sent).
  late final Uint8List bytes = Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'type': 'hello',
        'v': v,
        'mode': mode.name,
        'name': name,
        'commit': base64Encode(commit),
      }),
    ),
  );

  /// The text of [bytes].
  String toJson() => utf8.decode(bytes);

  /// Mac-side decoder (tests / reference). Name length is validated.
  static Hello fromJson(String text) {
    final o = _objectFromString(text);
    _expectType(o, 'hello');
    final v = _int(o, 'v');
    final mode = HelloMode.values.asNameMap()[_str(o, 'mode')];
    if (mode == null) throw const WireException(WireError.invalidValue, 'mode');
    final name = _str(o, 'name');
    if (name.isEmpty || name.length > 64) {
      throw const WireException(WireError.invalidValue, 'name');
    }
    return Hello(
      v: v,
      mode: mode,
      name: name,
      commit: decodeStrict32(_str(o, 'commit')),
    );
  }
}

/// Reply to `hello`: either [HelloAck] or a [PlaintextError] (§4.2, §7).
sealed class HandshakeReply {
  /// Throws [WireException] for anything else or an invalid `hello_ack`.
  static HandshakeReply decode(String text) => decodeBytes(utf8.encode(text));

  /// Decodes the received payload bytes; a [HelloAck] keeps them as
  /// [HelloAck.rawBytes].
  static HandshakeReply decodeBytes(List<int> payload) {
    final raw = Uint8List.fromList(payload);
    final o = _object(raw);
    return switch (_str(o, 'type')) {
      'hello_ack' => HelloAck._fromObject(o, raw),
      'error' => PlaintextError._fromObject(o),
      final t => throw WireException(WireError.unknownType, t),
    };
  }
}

/// ② Mac -> iPhone (§4.2). [fromJson] performs every §4.3 check except the
/// pinning comparison (resume) and the DH zero check.
class HelloAck implements HandshakeReply {
  final int v;
  final String name;
  final String os;
  final String id;

  /// `s_m.pub`, canonical.
  final Uint8List staticPub;

  /// `e_m.pub`, canonical.
  final Uint8List ephemeralPub;

  /// The exact received payload. Pass it unchanged as `helloAckBytes` to
  /// `deriveSessionKeys` (never re-serialize, §4.1/§4.5).
  final Uint8List rawBytes;

  HelloAck._(
    this.v,
    this.name,
    this.os,
    this.id,
    this.staticPub,
    this.ephemeralPub,
    this.rawBytes,
  );

  /// Decodes the received text frame. A WebSocket text frame is valid UTF-8,
  /// so `utf8.encode(text)` reproduces the received bytes exactly.
  static HelloAck fromJson(String text) => fromBytes(utf8.encode(text));

  /// Decodes the received payload bytes (kept as [rawBytes]).
  static HelloAck fromBytes(List<int> payload) {
    final raw = Uint8List.fromList(payload);
    return _fromObject(_object(raw), raw);
  }

  static HelloAck _fromObject(Map<String, dynamic> o, Uint8List raw) {
    _expectType(o, 'hello_ack');
    final v = _int(o, 'v');
    if (v != protocolVersion) {
      throw WireException(WireError.unsupportedVersion, '$v');
    }
    final name = _str(o, 'name');
    final os = _str(o, 'os');
    final id = _str(o, 'id');
    final s = decodeStrictKey(_str(o, 's'));
    final e = decodeStrictKey(_str(o, 'e'));
    if (id != macIdFromPublicKey(s)) {
      throw WireException(WireError.idMismatch, id);
    }
    return HelloAck._(v, name, os, id, s, e, raw);
  }
}

/// ③ iPhone -> Mac (§4.3).
class Reveal {
  /// `s_i.pub`.
  final Uint8List s;

  /// `e_i.pub`.
  final Uint8List e;

  Reveal({required List<int> s, required List<int> e})
    : s = Uint8List.fromList(s),
      e = Uint8List.fromList(e);

  String toJson() => jsonEncode({
    'type': 'reveal',
    's': base64Encode(s),
    'e': base64Encode(e),
  });

  /// Mac-side decoder (tests / reference): strict base64 + canonical keys.
  static Reveal fromJson(String text) {
    final o = _objectFromString(text);
    _expectType(o, 'reveal');
    return Reveal(
      s: decodeStrictKey(_str(o, 's')),
      e: decodeStrictKey(_str(o, 'e')),
    );
  }
}

/// §4.3 step 2 (Mac side): `SHA-256(s || e) == hello.commit`.
bool commitmentMatches(List<int> commit, Reveal reveal) =>
    constantTimeEquals(commitment(reveal.s, reveal.e), commit);

/// ④ The first encrypted iPhone -> Mac message (§4.4).
abstract final class Confirm {
  static String toJson() => '{"type":"confirm"}';

  /// Whether a decrypted plaintext is a `confirm` message.
  static bool isConfirm(List<int> plaintext) {
    try {
      return _object(plaintext)['type'] == 'confirm';
    } on WireException {
      return false;
    }
  }
}

// MARK: - Mac -> iPhone

/// Error codes (§7).
abstract final class ErrorCode {
  static const versionMismatch = 'version_mismatch';
  static const protocolError = 'protocol_error';
  static const busyPairing = 'busy_pairing';
  static const pairingLimited = 'pairing_limited';
  static const notPaired = 'not_paired';
  static const takenOver = 'taken_over';
  static const macPermissionMissing = 'mac_permission_missing';
}

/// `pair_result.reason` values.
abstract final class PairFailureReason {
  static const denied = 'denied';
  static const timeout = 'timeout';
  static const rateLimited = 'rate_limited';
}

/// Mac -> iPhone messages (§6.1, §7). [decode] is for the encrypted channel;
/// plaintext handshake errors come from [HandshakeReply.decode] as
/// [PlaintextError] (not a [MacMessage]). Unknown types decode to
/// [UnknownMacMessage].
sealed class MacMessage {
  const MacMessage();

  static MacMessage decode(List<int> utf8Json) {
    final o = _object(utf8Json);
    switch (_str(o, 'type')) {
      case 'connected':
        return Connected(name: _str(o, 'name'), os: _str(o, 'os'));
      case 'pair_result':
        final approved = o['approved'];
        if (approved is! bool) {
          throw const WireException(WireError.malformed, 'approved');
        }
        final reason = o['reason'];
        if (reason != null && reason is! String) {
          throw const WireException(WireError.malformed, 'reason');
        }
        return PairResult(approved: approved, reason: reason as String?);
      case 'busy':
        return Busy(holder: _str(o, 'holder'));
      case 'error':
        final code = _str(o, 'code');
        return switch (code) {
          ErrorCode.takenOver => const TakenOver(),
          ErrorCode.notPaired => const NotPaired(),
          ErrorCode.macPermissionMissing => const MacPermissionMissing(),
          _ => MacError(code),
        };
      case 'mac_permission_ok':
        return const MacPermissionOk();
      case 'pong':
        return const Pong();
      case 'clipboard_sync':
        return ClipboardFromMac(_str(o, 'text'));
      case final t:
        return UnknownMacMessage(t);
    }
  }
}

class Connected extends MacMessage {
  final String name;
  final String os;
  const Connected({required this.name, required this.os});
}

class PairResult extends MacMessage {
  final bool approved;

  /// `denied` | `timeout` | `rate_limited` | null ([PairFailureReason]).
  final String? reason;
  const PairResult({required this.approved, this.reason});
}

class Busy extends MacMessage {
  final String holder;
  const Busy({required this.holder});
}

/// Encrypted `error: taken_over` (final; ignore on an abandoned connection).
class TakenOver extends MacMessage {
  const TakenOver();
}

/// Encrypted `error: not_paired` (final).
class NotPaired extends MacMessage {
  const NotPaired();
}

/// Encrypted `error: mac_permission_missing` (non-closing notice).
class MacPermissionMissing extends MacMessage {
  const MacPermissionMissing();
}

/// Accessibility permission restored (non-closing notice).
class MacPermissionOk extends MacMessage {
  const MacPermissionOk();
}

/// Any other encrypted `error` (e.g. `protocol_error`).
class MacError extends MacMessage {
  final String code;
  const MacError(this.code);
}

class Pong extends MacMessage {
  const Pong();
}

class ClipboardFromMac extends MacMessage {
  final String text;
  const ClipboardFromMac(this.text);
}

/// A plaintext `error` received instead of `hello_ack`: `version_mismatch`
/// (with [min]), `protocol_error`, `busy_pairing`, `pairing_limited`.
/// Unauthenticated (§7): never treat as a final failure.
class PlaintextError implements HandshakeReply {
  final String code;
  final int? min;
  const PlaintextError(this.code, {this.min});

  static PlaintextError _fromObject(Map<String, dynamic> o) {
    final min = o['min'];
    return PlaintextError(_str(o, 'code'), min: min is int ? min : null);
  }
}

/// A type this version does not know; callers ignore it.
class UnknownMacMessage extends MacMessage {
  final String type;
  const UnknownMacMessage(this.type);
}
