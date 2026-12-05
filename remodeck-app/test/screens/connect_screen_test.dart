import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/screens/connect_screen.dart';
import 'package:remodeck/screens/pairing_screen.dart';
import 'package:remodeck/services/discovery_service.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/widgets/session_listener.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/harness.dart';
import 'package:remodeck/l10n/messages.dart';

class FakeBrowser implements BonjourBrowser {
  final _f = StreamController<MacEndpoint>.broadcast();
  final _l = StreamController<String>.broadcast();
  final _e = StreamController<Object>.broadcast();
  @override
  Stream<MacEndpoint> get found => _f.stream;
  @override
  Stream<String> get lost => _l.stream;
  @override
  Stream<Object> get errors => _e.stream;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  void emitFound(MacEndpoint e) => _f.add(e);
  void emitError() => _e.add('boom');
}

class FakeSession implements RemoteSession {
  final ctl = StreamController<SessionStatus>.broadcast();
  SessionStatus cur = SessionStatus.idle;
  final calls = <String>[];
  MacEndpoint? pairedAt;
  @override
  Stream<SessionStatus> get status => ctl.stream;
  @override
  SessionStatus get current => cur;
  void emit(SessionStatus s) {
    cur = s;
    ctl.add(s);
  }

  @override
  Future<void> pair(MacEndpoint mac) async {
    calls.add('pair');
    pairedAt = mac;
    emit(
      SessionStatus(
        state: SessionState.connecting,
        macId: mac.id,
        macName: mac.name,
      ),
    );
  }

  @override
  Future<void> resume(PairedMac mac, MacEndpoint at) async {
    calls.add('resume');
    emit(
      SessionStatus(
        state: SessionState.connecting,
        macId: mac.id,
        macName: mac.name,
      ),
    );
  }

  @override
  void takeover() => calls.add('takeover');
  @override
  void disconnect() {
    calls.add('disconnect');
    emit(SessionStatus.idle);
  }

  PairedMacStore? store;
  @override
  Future<void> forget(String macId) async {
    calls.add('forget');
    await store?.remove(macId);
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const idA = 'abcdef0123456789';
MacEndpoint ep(String name, {String? id = idA, String? v = '1'}) => MacEndpoint(
  name: name,
  host: '10.0.0.2',
  port: 8765,
  id: id,
  txtVersion: v,
);

// The searching spinner never settles; pump a fixed span instead.
Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

void main() {
  late FakeBrowser browser;
  late FakeSession session;
  late PairedMacStore store;
  late DiscoveryService discovery;
  late SharedPreferences prefs;
  String? opened;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'local_network_explained': true});
    prefs = await SharedPreferences.getInstance();
    browser = FakeBrowser();
    session = FakeSession();
    store = PairedMacStore(MemorySecureKV());
    discovery = DiscoveryService(browser, store, denyAfter: Duration.zero);
    opened = null;
  });

  Future<void> pumpFlow(WidgetTester t) async {
    await t.pumpWidget(
      harness(
        SessionListener(
          session: session,
          child: ConnectFlow(
            session: session,
            discovery: discovery,
            paired: store,
            prefs: prefs,
            openUrl: (u) async => opened = u,
          ),
        ),
      ),
    );
    await t.pump();
  }

  Future<void> found(WidgetTester t, MacEndpoint e) async {
    browser.emitFound(e);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump();
  }

  testWidgets('explains local network permission before first browse', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await pumpFlow(t);
    expect(find.text(ja.explainLocalNetwork), findsOneWidget);
    expect(find.text(ja.nearbyPcs), findsNothing);
    await t.tap(find.text(ja.continueButton));
    await t.pump();
    await t.pump();
    expect(find.text(ja.nearbyPcs), findsOneWidget);
    expect(prefs.getBool('local_network_explained'), isTrue);
  });

  testWidgets('lists discovered macs and marks paired ones', (t) async {
    await t.runAsync(
      () => store.save(
        PairedMac(
          id: idA,
          name: 'Studio',
          publicKey: List.filled(32, 1),
          pairedAt: DateTime.utc(2026),
        ),
      ),
    );
    await pumpFlow(t);
    expect(find.text(ja.nearbyPcs), findsOneWidget);
    await found(t, ep('Studio'));
    await found(t, ep('Air', id: '0123456789abcdef'));
    await found(t, ep('Old', id: 'fedcba9876543210', v: '2'));
    expect(find.text('Studio'), findsOneWidget);
    expect(find.text(ja.paired), findsOneWidget);
    expect(find.text(ja.tapToConnect), findsOneWidget);
    expect(find.text(ja.versionMismatchRow), findsOneWidget);
    await t.tap(find.text('Old'));
    await t.pump();
    expect(session.calls, isEmpty);
  });

  group('swipe to delete', () {
    Future<void> pairedStudio(WidgetTester t) async {
      session.store = store;
      await t.runAsync(
        () => store.save(
          PairedMac(
            id: idA,
            name: 'Studio',
            publicKey: List.filled(32, 1),
            pairedAt: DateTime.utc(2026),
          ),
        ),
      );
      await pumpFlow(t);
      await found(t, ep('Studio'));
    }

    testWidgets('swipe left reveals delete; tapping it forgets the pairing', (
      t,
    ) async {
      await pairedStudio(t);
      expect(find.text(ja.delete), findsNothing);
      await t.drag(find.text('Studio'), const Offset(-200, 0));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text(ja.delete), findsOneWidget);
      await t.tap(find.byKey(const Key('delete_mac_$idA')));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump();
      expect(session.calls, ['forget']);
      expect(await t.runAsync(() => store.byId(idA)), isNull);
      expect(find.text(ja.tapToConnect), findsOneWidget);
    });

    testWidgets('tap while open closes the row without connecting', (t) async {
      await pairedStudio(t);
      await t.drag(find.text('Studio'), const Offset(-200, 0));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Studio'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(session.calls, isEmpty);
      expect(find.text(ja.delete), findsNothing);
    });

    testWidgets('small swipe snaps back; unpaired rows have no delete', (
      t,
    ) async {
      await pairedStudio(t);
      await found(t, ep('Air', id: '0123456789abcdef'));
      await t.drag(find.text('Studio'), const Offset(-20, 0));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text(ja.delete), findsNothing);
      await t.drag(find.text('Air'), const Offset(-200, 0));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text(ja.delete), findsNothing);
    });
  });

  testWidgets('paired mac tap resumes', (t) async {
    await t.runAsync(
      () => store.save(
        PairedMac(
          id: idA,
          name: 'Studio',
          publicKey: List.filled(32, 1),
          pairedAt: DateTime.utc(2026),
        ),
      ),
    );
    await pumpFlow(t);
    await found(t, ep('Studio'));
    await t.tap(find.text('Studio'));
    await t.pump();
    await t.pump();
    expect(session.calls, ['resume']);
  });

  group('connecting status', () {
    Future<void> savePaired(WidgetTester t) => t.runAsync(
      () => store.save(
        PairedMac(
          id: idA,
          name: 'Studio',
          publicKey: List.filled(32, 1),
          pairedAt: DateTime.utc(2026),
        ),
      ),
    );

    testWidgets('shows in the tapped row itself, not as a second row', (
      t,
    ) async {
      await savePaired(t);
      await pumpFlow(t);
      await found(t, ep('Studio'));
      await t.tap(find.text('Studio'));
      await t.pump();
      await t.pump();
      expect(find.text('Studio'), findsOneWidget);
      expect(find.text(ja.connecting), findsOneWidget);
      expect(find.byKey(const Key('connecting_mac_name')), findsNothing);
      await t.tap(find.text(ja.stop));
      await t.pump();
      expect(session.calls, ['resume', 'disconnect']);
      expect(find.text(ja.paired), findsOneWidget);
    });

    testWidgets('reconnecting shows in the row too', (t) async {
      await savePaired(t);
      await pumpFlow(t);
      await found(t, ep('Studio'));
      session.emit(
        const SessionStatus(
          state: SessionState.reconnecting,
          macId: idA,
          macName: 'Studio',
        ),
      );
      await t.pump();
      expect(find.text('Studio'), findsOneWidget);
      expect(find.text(ja.reconnecting), findsOneWidget);
    });

    testWidgets('a Mac not in the list still gets its own row', (t) async {
      await pumpFlow(t);
      session.emit(
        const SessionStatus(
          state: SessionState.reconnecting,
          macId: 'ffffffffffffffff',
          macName: 'Far Mac',
        ),
      );
      await t.pump();
      expect(find.byKey(const Key('connecting_mac_name')), findsOneWidget);
      expect(find.text('Far Mac'), findsOneWidget);
    });
  });

  testWidgets('tap unpaired mac → pairing screen with grouped sas "482 913"', (
    t,
  ) async {
    await pumpFlow(t);
    await found(t, ep('Air'));
    await t.tap(find.text('Air'));
    await t.pump();
    await t.pump();
    expect(session.calls, ['pair']);
    session.emit(
      const SessionStatus(
        state: SessionState.awaitingApproval,
        macName: 'Air',
        sas: '482913',
      ),
    );
    await t.pump();
    expect(find.byType(PairingScreen), findsOneWidget);
    expect(find.text(ja.allowOnMac), findsOneWidget);
    expect(find.text('482 913'), findsOneWidget);
    await t.tap(find.text(ja.cancel));
    await t.pump();
    expect(session.calls.last, 'disconnect');
    expect(find.byType(PairingScreen), findsNothing);
  });

  for (final f in [SessionFailure.denied, SessionFailure.timeout]) {
    testWidgets('denialAndTimeoutReturnToListWithReason ${f.name}', (t) async {
      await pumpFlow(t);
      await found(t, ep('Air'));
      await t.tap(find.text('Air'));
      await t.pump();
      session.emit(
        const SessionStatus(
          state: SessionState.awaitingApproval,
          macName: 'Air',
          sas: '482913',
        ),
      );
      await t.pump();
      session.emit(SessionStatus(state: SessionState.failed, failure: f));
      await t.pump();
      await t.pump();
      expect(find.byType(PairingScreen), findsNothing);
      expect(find.text(ja.nearbyPcs), findsOneWidget);
      expect(find.text(failureMessage(ja, f)), findsOneWidget);
    });
  }

  testWidgets('localNetworkDeniedShowsSettingsHint', (t) async {
    await pumpFlow(t);
    browser.emitError();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.text(ja.localNetworkNeeded), findsOneWidget);
    await t.tap(find.text(ja.openSettings));
    expect(opened, 'app-settings:');
  });

  testWidgets('manual entry rejects junk and connects valid input', (t) async {
    await pumpFlow(t);
    await t.tap(find.text(ja.manualConnect));
    await settle(t);
    await t.enterText(find.byType(TextField), 'banana');
    await t.tap(find.text(ja.connect));
    await t.pump();
    expect(find.text(ja.manualInvalid), findsOneWidget);
    expect(session.calls, isEmpty);
    await t.enterText(find.byType(TextField), '192.168.1.5:8765');
    await t.tap(find.text(ja.connect));
    await settle(t);
    expect(session.calls, ['pair']);
    expect(session.pairedAt!.host, '192.168.1.5');
  });

  testWidgets('manual sheet submits once even if triggered twice', (t) async {
    // Same path as two QR detections arriving before the sheet closes.
    await pumpFlow(t);
    await t.tap(find.text(ja.manualConnect));
    await settle(t);
    await t.enterText(find.byType(TextField), '192.168.1.5:8765');
    final button = t.widget<FilledButton>(
      find.ancestor(
        of: find.text(ja.connect),
        matching: find.byType(FilledButton),
      ),
    );
    button.onPressed!();
    button.onPressed!();
    await settle(t);
    expect(session.calls, ['pair']);
    expect(t.takeException(), isNull);
    // The second pop must not have removed the screen under the sheet.
    expect(find.byType(ConnectFlow), findsOneWidget);
  });

  testWidgets('busy shows takeover dialog; confirm calls takeover()', (
    t,
  ) async {
    await pumpFlow(t);
    session.emit(
      const SessionStatus(
        state: SessionState.connecting,
        macName: 'Air',
        busyHolder: 'Pixel',
      ),
    );
    await t.pump();
    await t.pump();
    expect(find.text(ja.busyMessage('Pixel')), findsOneWidget);
    await t.tap(find.text(ja.switchDevice));
    await settle(t);
    expect(session.calls, ['takeover']);
    expect(find.text(ja.busyMessage('Pixel')), findsNothing);
  });

  testWidgets('busy dialog: やめる disconnects; closes itself when busy ends', (
    t,
  ) async {
    await pumpFlow(t);
    session.emit(
      const SessionStatus(state: SessionState.connecting, busyHolder: 'Pixel'),
    );
    await t.pump();
    await t.pump();
    await t.tap(find.text(ja.stopSwitch));
    await settle(t);
    expect(session.calls, ['disconnect']);

    session.calls.clear();
    session.emit(
      const SessionStatus(state: SessionState.connecting, busyHolder: 'Pixel'),
    );
    await t.pump();
    await t.pump();
    expect(find.text(ja.busyMessage('Pixel')), findsOneWidget);
    session.emit(const SessionStatus(state: SessionState.connected));
    await settle(t);
    expect(find.text(ja.busyMessage('Pixel')), findsNothing);
    expect(session.calls, isEmpty);
  });

  testWidgets('storageFailed shows even when connected', (t) async {
    await pumpFlow(t);
    session.emit(
      const SessionStatus(
        state: SessionState.connected,
        failure: SessionFailure.storageFailed,
      ),
    );
    await t.pump();
    await t.pump();
    expect(
      find.text(failureMessage(ja, SessionFailure.storageFailed)),
      findsOneWidget,
    );
  });

  testWidgets('two busy emissions in one frame open one dialog', (t) async {
    await pumpFlow(t);
    const busy = SessionStatus(
      state: SessionState.connecting,
      busyHolder: 'Pixel',
    );
    session.emit(busy);
    session.emit(busy);
    await t.pump();
    await t.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('macIdentityChanged while reconnecting shows a banner', (
    t,
  ) async {
    await pumpFlow(t);
    session.emit(
      const SessionStatus(
        state: SessionState.reconnecting,
        failure: SessionFailure.macIdentityChanged,
      ),
    );
    await t.pump();
    await t.pump();
    expect(
      find.text(failureMessage(ja, SessionFailure.macIdentityChanged)),
      findsOneWidget,
    );
    expect(find.byType(MaterialBanner), findsOneWidget);
  });

  test('every SessionFailure has a message', () {
    for (final f in SessionFailure.values) {
      expect(failureMessage(ja, f), isNotEmpty, reason: f.name);
    }
  });
}
