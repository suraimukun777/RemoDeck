import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/discovery_service.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/session_supervisor.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeBrowser implements BonjourBrowser {
  final _f = StreamController<MacEndpoint>.broadcast();
  int starts = 0;
  @override
  Stream<MacEndpoint> get found => _f.stream;
  @override
  Stream<String> get lost => const Stream.empty();
  @override
  Stream<Object> get errors => const Stream.empty();
  @override
  Future<void> start() async => starts++;
  @override
  Future<void> stop() async {}
  void emitFound(MacEndpoint e) => _f.add(e);
}

class FakeSession implements RemoteSession {
  final ctl = StreamController<SessionStatus>.broadcast();
  SessionStatus cur = SessionStatus.idle;
  final resumes = <MacEndpoint>[];
  @override
  Stream<SessionStatus> get status => ctl.stream;
  @override
  SessionStatus get current => cur;
  void emit(SessionStatus s) {
    cur = s;
    ctl.add(s);
  }

  @override
  Future<void> resume(PairedMac mac, MacEndpoint at) async {
    resumes.add(at);
    emit(
      SessionStatus(
        state: SessionState.connecting,
        macId: mac.id,
        macName: mac.name,
      ),
    );
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const id = 'abcdef0123456789';
MacEndpoint ep(int port) => MacEndpoint(
  name: 'Mac',
  host: '10.0.0.2',
  port: port,
  id: id,
  txtVersion: '1',
);

SessionStatus reconnecting({
  SessionFailure? failure = SessionFailure.unreachable,
  String? busy,
}) => SessionStatus(
  state: SessionState.reconnecting,
  macId: id,
  failure: failure,
  busyHolder: busy,
);

void main() {
  late FakeBrowser browser;
  late FakeSession session;
  late PairedMacStore store;
  late DiscoveryService discovery;
  late SessionSupervisor sup;

  Future<void> setup({required bool explained}) async {
    SharedPreferences.setMockInitialValues({
      if (explained) kLocalNetworkExplainedKey: true,
    });
    final prefs = await SharedPreferences.getInstance();
    browser = FakeBrowser();
    session = FakeSession();
    store = PairedMacStore(MemorySecureKV());
    discovery = DiscoveryService(browser, store);
    await store.save(
      PairedMac(
        id: id,
        name: 'Mac',
        publicKey: List.filled(32, 1),
        lastHost: '10.0.0.2',
        lastPort: 8765,
        pairedAt: DateTime.utc(2026),
      ),
    );
    await store.setLastUsed(id);
    sup = SessionSupervisor(
      session: session,
      discovery: discovery,
      paired: store,
      prefs: prefs,
      launchWait: const Duration(milliseconds: 50),
    )..start();
  }

  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 30));

  test('launch resume is gated by the local-network explanation', () async {
    await setup(explained: false);
    await sup.launchResume();
    expect(browser.starts, 0);
    expect(session.resumes, isEmpty);
  });

  test('launch resume after explanation uses last endpoint', () async {
    await setup(explained: true);
    await sup.launchResume();
    expect(browser.starts, 1);
    expect(session.resumes.single.port, 8765);
  });

  test('follows a rediscovered endpoint only after a failed attempt', () async {
    await setup(explained: true);
    await discovery.start();
    session.emit(reconnecting(failure: null));
    browser.emitFound(ep(9000));
    await tick();
    expect(session.resumes, isEmpty); // not failed yet
    session.emit(reconnecting());
    discovery.refresh();
    await tick();
    expect(session.resumes.single.port, 9000);
  });

  test('does not follow while busy or to the same endpoint', () async {
    await setup(explained: true);
    await discovery.start();
    session.emit(reconnecting(busy: 'Pixel'));
    browser.emitFound(ep(9000));
    await tick();
    expect(session.resumes, isEmpty);
    session.emit(reconnecting());
    browser.emitFound(ep(8765)); // same as last known
    await tick();
    expect(session.resumes, isEmpty);
  });

  test(
    'macIdentityChanged on a followed endpoint falls back and never retries it',
    () async {
      await setup(explained: true);
      await discovery.start();
      session.emit(reconnecting());
      browser.emitFound(ep(9000));
      await tick();
      expect(session.resumes.map((e) => e.port), [9000]);
      session.emit(reconnecting(failure: SessionFailure.macIdentityChanged));
      await tick();
      expect(session.resumes.map((e) => e.port), [9000, 8765]);
      session.emit(reconnecting());
      discovery.refresh();
      await tick();
      expect(session.resumes.map((e) => e.port), [9000, 8765]); // 9000 rejected
    },
  );
}
