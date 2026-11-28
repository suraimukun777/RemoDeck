import 'dart:convert';

import 'identity_store.dart';

List<int> _key(String b64) {
  final k = base64.decode(b64);
  if (k.length != 32) throw const FormatException('publicKey must be 32 bytes');
  return k;
}

class PairedMac {
  const PairedMac({
    required this.id,
    required this.name,
    required this.publicKey,
    this.lastHost,
    this.lastPort,
    required this.pairedAt,
  });

  final String id;
  final String name;

  /// The Mac's pinned static X25519 public key (32 bytes).
  final List<int> publicKey;
  final String? lastHost;
  final int? lastPort;
  final DateTime pairedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'publicKey': base64.encode(publicKey),
    'lastHost': lastHost,
    'lastPort': lastPort,
    'pairedAt': pairedAt.toUtc().toIso8601String(),
  };

  factory PairedMac.fromJson(Map<String, dynamic> j) => PairedMac(
    id: j['id'] as String,
    name: j['name'] as String,
    publicKey: _key(j['publicKey'] as String),
    lastHost: j['lastHost'] as String?,
    lastPort: j['lastPort'] as int?,
    pairedAt: DateTime.parse(j['pairedAt'] as String),
  );
}

class PairedMacStore {
  PairedMacStore(this._kv);

  static const macsKey = 'remodeck.paired_macs';
  static const lastUsedKey = 'remodeck.last_used_mac';

  final SecureKV _kv;

  /// Corrupt stored JSON throws [FormatException]; it is never overwritten.
  Future<List<PairedMac>> all() async {
    final raw = await _kv.read(macsKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return [
        for (final e in list) PairedMac.fromJson(e as Map<String, dynamic>),
      ];
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Corrupt paired Mac store: $e');
    }
  }

  Future<PairedMac?> byId(String id) async {
    for (final m in await all()) {
      if (m.id == id) return m;
    }
    return null;
  }

  Future<void> _write(List<PairedMac> l) =>
      _kv.write(macsKey, jsonEncode([for (final m in l) m.toJson()]));

  Future<void> _tail = Future.value();

  /// Serializes read-modify-write operations.
  Future<T> _locked<T>(Future<T> Function() op) {
    final r = _tail.then((_) => op());
    _tail = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<void> save(PairedMac m) => _locked(() async {
    final l = await all();
    final i = l.indexWhere((e) => e.id == m.id);
    if (i >= 0) {
      l[i] = m;
    } else {
      l.add(m);
    }
    await _write(l);
  });

  Future<void> remove(String id) => _locked(() async {
    final l = await all();
    l.removeWhere((e) => e.id == id);
    await _write(l);
    if (await lastUsedId() == id) await _kv.delete(lastUsedKey);
  });

  Future<String?> lastUsedId() => _kv.read(lastUsedKey);
  Future<void> setLastUsed(String id) => _kv.write(lastUsedKey, id);
}
