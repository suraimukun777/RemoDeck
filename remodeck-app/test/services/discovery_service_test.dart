import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/discovery_service.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';

class FakeBrowser implements BonjourBrowser {
  final _f = StreamController<MacEndpoint>.broadcast();
  final _l = StreamController<String>.broadcast();
  final _e = StreamController<Object>.broadcast();
  bool started = false;
  @override
  Stream<MacEndpoint> get found => _f.stream;
  @override
  Stream<String> get lost => _l.stream;
  @override
  Stream<Object> get errors => _e.stream;
  @override
  Future<void> start() async => started = true;
  @override
  Future<void> stop() async => started = false;
  void emitFound(MacEndpoint e) => _f.add(e);
  void emitLost(String n) => _l.add(n);
  void emitError() => _e.add('boom');
}

const idA = 'abcdef0123456789';
const idB = '0123456789abcdef';

MacEndpoint ep(String name, String host, {String? id, String? v = '1'}) =>
    MacEndpoint(name: name, host: host, port: 8765, id: id, txtVersion: v);

Future<List<DiscoveredMac>> next(DiscoveryService s) => s.macs.first;

void main() {
  late FakeBrowser b;
  late PairedMacStore store;
  late DiscoveryService svc;
  late DateTime clock;
  setUp(() {
    b = FakeBrowser();
    store = PairedMacStore(MemorySecureKV());
    clock = DateTime(2026);
    svc = DiscoveryService(b, store, now: () => clock);
  });

  test('rediscoversPairedMacByIdAfterIpChange', () async {
    final pk = List.filled(32, 7);
    await store.save(
      PairedMac(
        id: idA,
        name: 'Mac',
        publicKey: pk,
        lastHost: '10.0.0.1',
        lastPort: 8765,
        pairedAt: DateTime.utc(2026),
      ),
    );
    await svc.start();
    var f = next(svc);
    b.emitFound(ep('Mac', '10.0.0.1', id: idA));
    await f;
    f = next(svc);
    b.emitFound(ep('Mac', '10.0.0.9', id: idA));
    final list = await f;
    expect(list.length, 1);
    expect(list.single.isPaired, isTrue);
    expect(list.single.endpoint.host, '10.0.0.9');
  });

  test('two macs with same name but different id are both listed', () async {
    await svc.start();
    final f = svc.macs.skip(1).first;
    b.emitFound(ep('Mac', '10.0.0.1', id: idA));
    b.emitFound(ep('Mac', '10.0.0.2', id: idB));
    final list = await f;
    expect(list.length, 2);
    expect(list.every((m) => !m.isPaired), isTrue);
  });

  test('entries without id are keyed by name+host', () async {
    await svc.start();
    final f = svc.macs.skip(1).first;
    b.emitFound(ep('Mac', '10.0.0.1'));
    b.emitFound(ep('Mac', '10.0.0.2'));
    expect((await f).length, 2);
  });

  test('lost removes entry', () async {
    await svc.start();
    var f = svc.macs.skip(1).first;
    b.emitFound(ep('A', '10.0.0.1', id: idA));
    b.emitFound(ep('B', '10.0.0.2', id: idB));
    expect((await f).length, 2);
    f = next(svc);
    b.emitLost('A');
    final list = await f;
    expect(list.single.endpoint.id, idB);
  });

  test('version mismatch is flagged, absent v is not', () async {
    await svc.start();
    final f = svc.macs.skip(2).first;
    b.emitFound(ep('A', '10.0.0.1', id: idA, v: '2'));
    b.emitFound(ep('B', '10.0.0.2', id: idB, v: null));
    b.emitFound(ep('C', '10.0.0.3', v: '1'));
    final list = await f;
    expect(list.map((m) => m.versionMismatch), [true, false, false]);
  });

  test('localNetworkLikelyDenied needs 5s, no results and an error', () async {
    expect(svc.localNetworkLikelyDenied, isFalse);
    await svc.start();
    b.emitError();
    await Future<void>.delayed(Duration.zero);
    expect(svc.localNetworkLikelyDenied, isFalse); // too early
    clock = clock.add(const Duration(seconds: 5));
    expect(svc.localNetworkLikelyDenied, isTrue);
    b.emitFound(ep('A', '10.0.0.1', id: idA));
    await Future<void>.delayed(Duration.zero);
    expect(svc.localNetworkLikelyDenied, isFalse);
  });

  test('no error means not denied even after 5s', () async {
    await svc.start();
    clock = clock.add(const Duration(seconds: 10));
    expect(svc.localNetworkLikelyDenied, isFalse);
  });

  test('lost removes only the matching same-name entry', () async {
    await svc.start();
    var f = svc.macs.skip(1).first;
    b.emitFound(ep('Mac', '10.0.0.1', id: idA));
    b.emitFound(ep('Mac', '10.0.0.2', id: idB));
    expect((await f).length, 2);
    f = next(svc);
    b.emitLost('Mac');
    final list = await f;
    expect(list.length, 1);
  });

  test('paired store failure does not wedge emits', () async {
    final thr = DiscoveryService(b, _ThrowingStore(), now: () => clock);
    final errs = <Object>[];
    thr.errors.listen(errs.add);
    await thr.start();
    var f = next(thr);
    b.emitFound(ep('A', '10.0.0.1', id: idA));
    expect((await f).single.isPaired, isFalse);
    f = next(thr);
    b.emitFound(ep('B', '10.0.0.2', id: idB));
    expect((await f).length, 2);
    expect(errs.length, 2);
  });

  test('refresh re-emits and dispose closes', () async {
    await svc.start();
    final f = next(svc);
    svc.refresh();
    expect(await f, isEmpty);
    await svc.dispose();
    expect(svc.macs.isBroadcast, isTrue);
  });

  test('wsUri brackets ipv6 and strips trailing dot', () {
    expect(ep('a', '10.0.0.1').wsUri.toString(), 'ws://10.0.0.1:8765');
    expect(ep('a', 'mac.local.').wsUri.toString(), 'ws://mac.local:8765');
    expect(ep('a', 'fe80::1').wsUri.toString(), 'ws://[fe80::1]:8765');
    expect(
      DiscoveryService.parseManual('[fe80::1]:8765')!.wsUri.host,
      'fe80::1',
    );
  });

  test('parseManual returns null on malformed percent-encoding', () {
    expect(DiscoveryService.parseManual('remodeck://1.2.3.4:5?id=%zz'), isNull);
  });

  test('validMacId', () {
    expect(validMacId(idA), idA);
    expect(validMacId('ABCDEF0123456789'), isNull);
    expect(validMacId('abc'), isNull);
    expect(validMacId('abcdef01234567890'), isNull);
    expect(validMacId(null), isNull);
  });

  test('parseManual accepts both forms and rejects junk', () {
    final a =
        DiscoveryService.parseManual('remodeck://192.168.0.5:8765?id=$idA')!;
    expect((a.host, a.port, a.id), ('192.168.0.5', 8765, idA));
    final b2 = DiscoveryService.parseManual(' 192.168.0.5:8765 ')!;
    expect((b2.host, b2.port, b2.id), ('192.168.0.5', 8765, null));
    final c = DiscoveryService.parseManual('[fe80::1]:8765')!;
    expect((c.host, c.port), ('fe80::1', 8765));
    final d = DiscoveryService.parseManual('remodeck://[fe80::1]:9?id=$idB')!;
    expect((d.host, d.port, d.id), ('fe80::1', 9, idB));
    final e = DiscoveryService.parseManual('remodeck://mac.local:8765')!;
    expect((e.host, e.id), ('mac.local', null));
    // bad id treated as absent
    expect(
      DiscoveryService.parseManual('remodeck://1.2.3.4:5?id=XYZ')!.id,
      isNull,
    );
    for (final bad in [
      '',
      'junk',
      '192.168.0.5',
      '192.168.0.5:0',
      '192.168.0.5:65536',
      '192.168.0.5:-1',
      ':8765',
      'fe80::1:8765',
      '[fe80::1]',
      '[1.2.3.4]:80',
      'http://1.2.3.4:80',
      'remodeck://1.2.3.4',
      'a b:80',
      '1.2.3.4:80/x',
    ]) {
      expect(DiscoveryService.parseManual(bad), isNull, reason: bad);
    }
  });
}

class _ThrowingStore extends PairedMacStore {
  _ThrowingStore() : super(MemorySecureKV());
  @override
  Future<List<PairedMac>> all() async => throw StateError('keychain');
}
