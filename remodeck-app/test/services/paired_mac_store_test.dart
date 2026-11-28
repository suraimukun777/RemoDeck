import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/protocol/handshake.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';

PairedMac mac(int seed, {String name = 'Mac', String? host, int? port}) {
  final pk = List.filled(32, seed);
  return PairedMac(
    id: macIdFromPublicKey(pk),
    name: name,
    publicKey: pk,
    lastHost: host,
    lastPort: port,
    pairedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
  );
}

void main() {
  moreTests();
  test('save/byId/remove round trip and lastUsed', () async {
    final kv = MemorySecureKV();
    final s = PairedMacStore(kv);
    expect(await s.all(), isEmpty);
    expect(await s.lastUsedId(), isNull);
    final a = mac(1, host: '192.168.0.2', port: 5000);
    final b = mac(2);
    await s.save(a);
    await s.save(b);
    final got = await PairedMacStore(kv).byId(a.id);
    expect(got!.name, 'Mac');
    expect(got.publicKey, a.publicKey);
    expect(got.lastHost, '192.168.0.2');
    expect(got.lastPort, 5000);
    expect(got.pairedAt, a.pairedAt);
    expect((await s.byId(b.id))!.lastHost, isNull);
    await s.setLastUsed(a.id);
    expect(await s.lastUsedId(), a.id);
    await s.remove(a.id);
    expect(await s.byId(a.id), isNull);
    expect((await s.all()).length, 1);
    expect(await s.lastUsedId(), isNull);
  });

  test('save replaces same id', () async {
    final s = PairedMacStore(MemorySecureKV());
    await s.save(mac(1, name: 'Old'));
    await s.save(mac(1, name: 'New'));
    final all = await s.all();
    expect(all.length, 1);
    expect(all.single.name, 'New');
  });

  test('corrupt JSON throws and is not overwritten', () async {
    final kv = MemorySecureKV();
    await kv.write(PairedMacStore.macsKey, '{oops');
    final s = PairedMacStore(kv);
    await expectLater(s.all(), throwsA(isA<FormatException>()));
    await expectLater(s.save(mac(1)), throwsA(isA<FormatException>()));
    expect(await kv.read(PairedMacStore.macsKey), '{oops');
  });
}

void moreTests() {
  test('concurrent saves are not lost', () async {
    final s = PairedMacStore(MemorySecureKV());
    await Future.wait([for (var i = 1; i <= 5; i++) s.save(mac(i))]);
    expect((await s.all()).length, 5);
  });
  test('fromJson rejects wrong-length key', () {
    final j = mac(1).toJson();
    j['publicKey'] = 'AAAA';
    expect(() => PairedMac.fromJson(j), throwsFormatException);
  });
}
