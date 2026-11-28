/// RemoDeck v1 encrypted frames (protocol/PROTOCOL.md §5).
library;

import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

enum FrameError {
  tooLarge,
  tooShort,

  /// Counter is not exactly the next expected one (replay, reorder or gap).
  replay,
  authenticationFailed,

  /// The send counter is exhausted; nothing more may be sent.
  counterExhausted,

  /// A previous [FrameCipher.open] failed; the cipher is latched closed.
  closed,
}

class FrameException implements Exception {
  final FrameError kind;
  const FrameException(this.kind);

  @override
  String toString() => 'FrameException(${kind.name})';
}

/// `counter(8, BE) || ChaCha20-Poly1305 ciphertext || tag(16)`,
/// nonce = `00000000 || counter`, no AAD.
///
/// After any [FrameException] from [open] the connection MUST be closed (§5.2).
/// The cipher latches: every later [open] throws [FrameError.closed].
///
/// The transport MUST run seal-then-send sequentially (await [seal], send the
/// frame, then seal the next one) so frames go out in counter order; the
/// receiver rejects any frame whose counter is not exactly the next one.
class FrameCipher {
  static const maxFrameBytes = 65536;
  static const _counterBytes = 8;
  static const _tagBytes = 16;
  static const maxPlaintextBytes = maxFrameBytes - _counterBytes - _tagBytes;

  /// Dart ints are signed 64-bit; counters stop at 2^63 - 1, which is never
  /// reached in practice (the spec's limit is 2^64 - 1).
  static const _maxCounter = 0x7fffffffffffffff;

  final SecretKey _sendKey;
  final SecretKey _receiveKey;
  final _aead = Chacha20.poly1305Aead();
  int _sendCounter = 0;
  int _receiveCounter = 0;
  bool _failed = false;

  FrameCipher({required SecretKey sendKey, required SecretKey receiveKey})
    : _sendKey = sendKey,
      _receiveKey = receiveKey;

  static Uint8List _nonce(int counter) {
    final n = Uint8List(12);
    ByteData.sublistView(n).setUint64(4, counter);
    return n;
  }

  Future<Uint8List> seal(List<int> plaintext) async {
    if (plaintext.length > maxPlaintextBytes) {
      throw const FrameException(FrameError.tooLarge);
    }
    if (_sendCounter == _maxCounter) {
      throw const FrameException(FrameError.counterExhausted);
    }
    // Reserve the counter before awaiting so concurrent seals never reuse it.
    final counter = _sendCounter++;
    final nonce = _nonce(counter);
    final box = await _aead.encrypt(
      plaintext,
      secretKey: _sendKey,
      nonce: nonce,
    );
    return Uint8List.fromList([
      ...nonce.sublist(4),
      ...box.cipherText,
      ...box.mac.bytes,
    ]);
  }

  Future<Uint8List> open(List<int> frame) async {
    if (_failed) throw const FrameException(FrameError.closed);
    try {
      return await _open(frame);
    } on FrameException {
      _failed = true;
      rethrow;
    }
  }

  Future<Uint8List> _open(List<int> frame) async {
    if (frame.length > maxFrameBytes) {
      throw const FrameException(FrameError.tooLarge);
    }
    if (frame.length < _counterBytes + _tagBytes) {
      throw const FrameException(FrameError.tooShort);
    }
    final bytes = Uint8List.fromList(frame);
    final view = ByteData.sublistView(bytes);
    // Compare the two 32-bit halves so counters >= 2^63 never alias.
    final hi = view.getUint32(0);
    final lo = view.getUint32(4);
    final expected = _receiveCounter;
    if (hi != (expected >> 32) ||
        lo != (expected & 0xffffffff) ||
        expected == _maxCounter) {
      throw const FrameException(FrameError.replay);
    }
    // Consume the counter before awaiting: a failed frame latches the cipher
    // anyway, and concurrent opens must not share a counter.
    _receiveCounter++;
    final box = SecretBox(
      bytes.sublist(_counterBytes, bytes.length - _tagBytes),
      nonce: _nonce(expected),
      mac: Mac(bytes.sublist(bytes.length - _tagBytes)),
    );
    try {
      return Uint8List.fromList(
        await _aead.decrypt(box, secretKey: _receiveKey),
      );
    } on SecretBoxAuthenticationError {
      throw const FrameException(FrameError.authenticationFailed);
    }
  }
}
