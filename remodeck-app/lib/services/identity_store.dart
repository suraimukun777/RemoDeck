import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../protocol/device_name.dart';

abstract class SecureKV {
  Future<String?> read(String k);
  Future<void> write(String k, String v);
  Future<void> delete(String k);
}

class FlutterSecureKV implements SecureKV {
  FlutterSecureKV([FlutterSecureStorage? storage])
    : _s =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );
  final FlutterSecureStorage _s;

  @override
  Future<String?> read(String k) => _s.read(key: k);
  @override
  Future<void> write(String k, String v) => _s.write(key: k, value: v);
  @override
  Future<void> delete(String k) => _s.delete(key: k);
}

class MemorySecureKV implements SecureKV {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String k) async => _m[k];
  @override
  Future<void> write(String k, String v) async => _m[k] = v;
  @override
  Future<void> delete(String k) async => _m.remove(k);
}

Future<String> _deviceModelName() async =>
    (await DeviceInfoPlugin().iosInfo).modelName;

class IdentityStore {
  IdentityStore(this._kv, {Future<String> Function()? modelName})
    : _modelName = modelName ?? _deviceModelName;

  static const keyKey = 'remodeck.identity.x25519_seed';
  static const nameKey = 'remodeck.identity.display_name';

  final SecureKV _kv;
  final Future<String> Function() _modelName;

  /// Loads the X25519 identity key, creating it only if absent. A corrupt
  /// stored value throws [StateError] and is never replaced.
  ///
  /// The in-flight call is cached per instance, so the app must use a single
  /// shared [IdentityStore]. On error the cache is cleared so a later call can retry.
  Future<SimpleKeyPair> loadOrCreateKey() {
    final f = _keyFuture ??= _loadOrCreateKey();
    f.then(
      (_) {},
      onError: (_) {
        if (identical(_keyFuture, f)) _keyFuture = null;
      },
    );
    return f;
  }

  Future<SimpleKeyPair>? _keyFuture;

  Future<SimpleKeyPair> _loadOrCreateKey() async {
    final stored = await _kv.read(keyKey);
    final x = X25519();
    if (stored == null) {
      final pair = await x.newKeyPair();
      final seed = await pair.extractPrivateKeyBytes();
      await _kv.write(keyKey, base64.encode(seed));
      return pair;
    }
    List<int> seed;
    try {
      seed = base64.decode(stored);
    } on FormatException {
      throw StateError('Stored identity key is corrupt');
    }
    if (seed.length != 32) throw StateError('Stored identity key is corrupt');
    return x.newKeyPairFromSeed(seed);
  }

  Future<String> displayName() async {
    final stored = await _kv.read(nameKey);
    if (stored != null) return stored;
    String model;
    try {
      model = await _modelName();
    } catch (_) {
      model = '';
    }
    final name = truncateDeviceName(sanitizeDeviceName(model));
    return name.isEmpty ? 'iPhone' : name;
  }

  Future<void> setDisplayName(String name) async {
    final s = sanitizeDeviceName(name);
    if (!isValidDeviceNameLength(s)) {
      throw ArgumentError.value(name, 'name', 'must be 1..64 UTF-16 units');
    }
    await _kv.write(nameKey, s);
  }
}
