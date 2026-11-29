import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/identity_store.dart';

void main() {
  raceTests();
  test('key is created once and reused', () async {
    final kv = MemorySecureKV();
    final a = await IdentityStore(kv).loadOrCreateKey();
    final b = await IdentityStore(kv).loadOrCreateKey();
    expect(
      (await a.extractPublicKey()).bytes,
      (await b.extractPublicKey()).bytes,
    );
    expect((await a.extractPublicKey()).bytes.length, 32);
  });

  test('corrupt stored key throws and is not replaced', () async {
    for (final bad in ['!!notbase64', base64.encode(List.filled(31, 1))]) {
      final kv = MemorySecureKV();
      await kv.write(IdentityStore.keyKey, bad);
      await expectLater(IdentityStore(kv).loadOrCreateKey(), throwsStateError);
      expect(await kv.read(IdentityStore.keyKey), bad);
    }
  });

  test('display name defaults to model name and can be renamed', () async {
    final kv = MemorySecureKV();
    final s = IdentityStore(kv, modelName: () async => '  My\u202E iPhone ');
    expect(await s.displayName(), 'My iPhone');
    await s.setDisplayName('  Bob\u200B  phone ');
    expect(await s.displayName(), 'Bob phone');
    expect(await IdentityStore(kv).displayName(), 'Bob phone');
  });

  test('default name falls back and truncates', () async {
    expect(
      await IdentityStore(
        MemorySecureKV(),
        modelName: () async => '\u200B',
      ).displayName(),
      'iPhone',
    );
    expect(
      await IdentityStore(
        MemorySecureKV(),
        modelName: () async => throw Exception('x'),
      ).displayName(),
      'iPhone',
    );
    final long =
        await IdentityStore(
          MemorySecureKV(),
          modelName: () async => '😀' * 40,
        ).displayName();
    expect(long.length, 64);
  });

  test('setDisplayName rejects empty and too long', () async {
    final s = IdentityStore(MemorySecureKV());
    expect(() => s.setDisplayName(' \u200B '), throwsArgumentError);
    expect(() => s.setDisplayName('a' * 65), throwsArgumentError);
  });
}

class _CountingKV extends MemorySecureKV {
  int writes = 0;
  @override
  Future<void> write(String k, String v) async {
    writes++;
    await Future<void>.delayed(Duration.zero);
    await super.write(k, v);
  }
}

void raceTests() {
  test(
    'concurrent first loadOrCreateKey calls share one key and one write',
    () async {
      final kv = _CountingKV();
      final s = IdentityStore(kv);
      final r = await Future.wait([s.loadOrCreateKey(), s.loadOrCreateKey()]);
      expect(
        (await r[0].extractPublicKey()).bytes,
        (await r[1].extractPublicKey()).bytes,
      );
      expect(kv.writes, 1);
    },
  );
}
