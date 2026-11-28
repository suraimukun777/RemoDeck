/// RemoDeck v1 handshake key derivation (protocol/PROTOCOL.md §3, §4.5).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

/// Keys and SAS for one connection (§4.5).
class SessionKeys {
  /// `k_i2r`: iPhone -> Mac.
  final SecretKey initiatorToResponder;

  /// `k_r2i`: Mac -> iPhone.
  final SecretKey responderToInitiator;

  /// Six decimal digits, zero padded.
  final String sas;

  const SessionKeys({
    required this.initiatorToResponder,
    required this.responderToInitiator,
    required this.sas,
  });
}

enum HandshakeError {
  /// One of the three DH results is all zeros (low-order point, §4.3).
  zeroSharedSecret,
}

class HandshakeException implements Exception {
  final HandshakeError kind;
  const HandshakeException(this.kind);

  @override
  String toString() => 'HandshakeException(${kind.name})';
}

final List<int> _salt = utf8.encode('RemoDeck/v1');
const _sha256 = DartSha256();

Uint8List _sha(List<int> data) =>
    Uint8List.fromList(_sha256.hashSync(data).bytes);

/// `th = SHA-256(hello || hello_ack || s_i.pub || e_i.pub)` (§4.5).
Uint8List transcriptHash(
  List<int> helloBytes,
  List<int> helloAckBytes,
  List<int> initiatorStaticPub,
  List<int> initiatorEphemeralPub,
) => _sha([
  ...helloBytes,
  ...helloAckBytes,
  ...initiatorStaticPub,
  ...initiatorEphemeralPub,
]);

/// `commit = SHA-256(s_i.pub || e_i.pub)` (§4.1).
Uint8List commitment(List<int> staticPub, List<int> ephemeralPub) =>
    _sha([...staticPub, ...ephemeralPub]);

/// `hex(SHA-256(s.pub)[0..8])` (§3.3).
String macIdFromPublicKey(List<int> publicKeyBytes) =>
    _sha(
      publicKeyBytes,
    ).sublist(0, 8).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// §3.1: 32 bytes, top bit clear and little-endian `u < 2^255 - 19`.
bool isCanonicalX25519(List<int> raw) {
  if (raw.length != 32) return false;
  if (raw[31] & 0x80 != 0) return false;
  if (raw[31] == 0x7f &&
      raw[0] >= 0xed &&
      raw.sublist(1, 31).every((b) => b == 0xff)) {
    return false;
  }
  return true;
}

/// Constant-time byte comparison.
bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// PROTOCOL.md §4.5, for either role. The initiator's public keys (part of
/// `th`) are the local keys for the initiator and the remote keys for the
/// responder. Throws [HandshakeException] if a DH result is all zeros.
Future<SessionKeys> deriveSessionKeys({
  required bool isInitiator,
  required SimpleKeyPair localStatic,
  required SimpleKeyPair localEphemeral,
  required SimplePublicKey remoteStatic,
  required SimplePublicKey remoteEphemeral,
  required List<int> helloBytes,
  required List<int> helloAckBytes,
}) async {
  final x = X25519();
  Future<List<int>> dh(SimpleKeyPair k, SimplePublicKey p) async =>
      (await x.sharedSecretKey(keyPair: k, remotePublicKey: p)).extractBytes();

  final List<int> ee, es, se, sI, eI;
  if (isInitiator) {
    ee = await dh(localEphemeral, remoteEphemeral);
    es = await dh(localEphemeral, remoteStatic);
    se = await dh(localStatic, remoteEphemeral);
    sI = (await localStatic.extractPublicKey()).bytes;
    eI = (await localEphemeral.extractPublicKey()).bytes;
  } else {
    ee = await dh(localEphemeral, remoteEphemeral);
    es = await dh(localStatic, remoteEphemeral);
    se = await dh(localEphemeral, remoteStatic);
    sI = remoteStatic.bytes;
    eI = remoteEphemeral.bytes;
  }
  for (final s in [ee, es, se]) {
    if (s.every((b) => b == 0)) {
      throw const HandshakeException(HandshakeError.zeroSharedSecret);
    }
  }

  final ikm = SecretKey([...ee, ...es, ...se]);
  final th = transcriptHash(helloBytes, helloAckBytes, sI, eI);
  final okm =
      await (await Hkdf(hmac: Hmac.sha256(), outputLength: 64).deriveKey(
        secretKey: ikm,
        nonce: _salt,
        info: [...utf8.encode('keys'), ...th],
      )).extractBytes();
  final sasRaw =
      await (await Hkdf(hmac: Hmac.sha256(), outputLength: 4).deriveKey(
        secretKey: ikm,
        nonce: _salt,
        info: [...utf8.encode('sas'), ...th],
      )).extractBytes();
  final n = ByteData.sublistView(Uint8List.fromList(sasRaw)).getUint32(0);
  return SessionKeys(
    initiatorToResponder: SecretKey(okm.sublist(0, 32)),
    responderToInitiator: SecretKey(okm.sublist(32, 64)),
    sas: (n % 1000000).toString().padLeft(6, '0'),
  );
}
