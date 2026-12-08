import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/screens/settings_screen.dart';
import 'package:remodeck/protocol/handshake.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/harness.dart';

class FakeSession implements RemoteSession {
  FakeSession(this.paired, this.cur);
  final PairedMacStore paired;
  SessionStatus cur;
  int disconnects = 0;
  final forgotten = <String>[];
  @override
  SessionStatus get current => cur;
  @override
  Stream<SessionStatus> get status => const Stream.empty();
  @override
  void disconnect() => disconnects++;
  @override
  Future<void> forget(String id) async {
    forgotten.add(id);
    await paired.remove(id);
  }

  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class FakePurchase implements PurchaseGateway {
  FakePurchase(this.price);
  @override
  final String? price;
  int buys = 0, restores = 0;
  bool throwOnBuy = false, restoreResult = true;
  final ctl = StreamController<PurchaseEvent>.broadcast();
  @override
  Stream<PurchaseEvent> get statusStream => ctl.stream;
  @override
  Stream<PurchaseEvent> get userEvents => ctl.stream;
  @override
  Future<void> buyPro() async {
    buys++;
    if (throwOnBuy) throw StateError('x');
  }

  @override
  Future<bool> restorePurchases() async {
    restores++;
    return restoreResult;
  }
}

PairedMac mac(int seed, String name) {
  final pk = List.filled(32, seed);
  return PairedMac(
    id: macIdFromPublicKey(pk),
    name: name,
    publicKey: pk,
    pairedAt: DateTime.utc(2026),
  );
}

void main() {
  late SharedPreferences prefs;
  late SettingsStore settings;
  late ProService pro;
  late MemorySecureKV kv;
  late PairedMacStore paired;
  late IdentityStore identity;
  late FakeSession session;
  late int refreshes;
  final opened = <String>[];

  Future<void> pump(
    WidgetTester t, {
    PurchaseGateway? purchase,
    SessionStatus? status,
    Map<String, Object> prefsInit = const {},
    List<PairedMac> macs = const [],
    ValueListenable<bool>? adPrivacyRequired,
    Future<void> Function()? onAdPrivacyOptions,
  }) async {
    SharedPreferences.setMockInitialValues(prefsInit);
    prefs = await SharedPreferences.getInstance();
    settings = SettingsStore(prefs);
    pro = ProService(prefs);
    kv = MemorySecureKV();
    paired = PairedMacStore(kv);
    for (final m in macs) {
      await paired.save(m);
    }
    identity = IdentityStore(kv, modelName: () async => 'iPhone 15');
    session = FakeSession(paired, status ?? SessionStatus.idle);
    refreshes = 0;
    opened.clear();
    t.view.physicalSize = const Size(375 * 3, 800 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      harness(
        SettingsScreen(
          settingsStore: settings,
          proService: pro,
          purchaseService: purchase,
          session: session,
          paired: paired,
          identity: identity,
          onPairedChanged: () => refreshes++,
          openUrl: (u) async => opened.add(u),
          adPrivacyRequired: adPrivacyRequired,
          onAdPrivacyOptions: onAdPrivacyOptions,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('settings has no acceleration or lock icons', (t) async {
    await pump(t);
    expect(find.byIcon(Icons.lock), findsNothing);
    expect(find.textContaining('加速'), findsNothing);
    expect(find.textContaining('Acceleration'), findsNothing);
    expect(find.textContaining('Dark Mode'), findsNothing);
  });

  testWidgets('theme selector persists', (t) async {
    await pump(t);
    await t.tap(find.text(ja.themeDark));
    await t.pumpAndSettle();
    expect(settings.themeMode.value, ThemeMode.dark);
    await t.tap(find.text(ja.themeLight));
    await t.pumpAndSettle();
    expect(settings.themeMode.value, ThemeMode.light);
  });

  testWidgets('haptics switch and sensitivity slider write to store', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const Key('haptics_switch')));
    await t.pumpAndSettle();
    expect(settings.haptics.value, isFalse);
    await t.drag(
      find.byKey(const Key('sensitivity_slider')),
      const Offset(400, 0),
    );
    await t.pumpAndSettle();
    expect(settings.sensitivity.value, 3.0);
  });

  testWidgets('reverse scroll switch writes to store', (t) async {
    await pump(t);
    expect(settings.invertScroll.value, isFalse);
    await t.ensureVisible(find.byKey(const Key('invert_scroll_switch')));
    await t.tap(find.byKey(const Key('invert_scroll_switch')));
    await t.pumpAndSettle();
    expect(settings.invertScroll.value, isTrue);
  });

  testWidgets('version row shows kAppVersion (same as pubspec)', (t) async {
    await pump(t);
    await t.scrollUntilVisible(
      find.text(kAppVersion),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      pubspec,
      contains('version: $kAppVersion+'),
      reason: 'kAppVersion must match pubspec.yaml version',
    );
  });

  testWidgets('no disconnect row when not connected', (t) async {
    await pump(t);
    expect(find.text(ja.disconnectFromMac), findsNothing);
  });

  testWidgets('disconnect row calls disconnect when connected', (t) async {
    await pump(
      t,
      status: const SessionStatus(
        state: SessionState.connected,
        macName: 'My Mac',
      ),
    );
    expect(find.text('My Mac'), findsOneWidget);
    await t.tap(find.text(ja.disconnectFromMac));
    await t.pumpAndSettle();
    expect(session.disconnects, 1);
  });

  for (final state in [SessionState.connecting, SessionState.reconnecting]) {
    testWidgets('disconnect row also shows while ${state.name}', (t) async {
      await pump(t, status: SessionStatus(state: state, macName: 'My Mac'));
      expect(find.text('My Mac'), findsOneWidget);
      await t.tap(find.text(ja.disconnectFromMac));
      await t.pumpAndSettle();
      expect(session.disconnects, 1);
    });
  }

  testWidgets('forget paired mac removes it from list and store', (t) async {
    final a = mac(1, 'Mac A'), b = mac(2, 'Mac B');
    await pump(t, macs: [a, b]);
    expect(find.text('Mac A'), findsOneWidget);
    expect(find.text('Mac B'), findsOneWidget);
    await t.tap(find.byKey(Key('forget_${a.id}')));
    await t.pumpAndSettle();
    // Confirmation first; cancel keeps the Mac.
    expect(find.text(ja.forgetMacConfirm), findsOneWidget);
    await t.tap(find.text(ja.cancel));
    await t.pumpAndSettle();
    expect(session.forgotten, isEmpty);
    expect(find.text('Mac A'), findsOneWidget);

    await t.tap(find.byKey(Key('forget_${a.id}')));
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(ja.delete),
      ),
    );
    await t.pumpAndSettle();
    expect(session.forgotten, [a.id]);
    expect(find.text('Mac A'), findsNothing);
    expect(find.text('Mac B'), findsOneWidget);
    expect((await paired.all()).map((m) => m.id), [b.id]);
    expect(refreshes, 1);
  });

  testWidgets('device name: prefilled, saved, invalid shows inline error', (
    t,
  ) async {
    await pump(t);
    final field = find.byKey(const Key('device_name_field'));
    expect(t.widget<TextField>(field).controller!.text, 'iPhone 15');
    await t.enterText(field, 'My Phone');
    await t.tap(find.byKey(const Key('device_name_save')));
    await t.pumpAndSettle();
    expect(await identity.displayName(), 'My Phone');

    await t.enterText(field, '');
    await t.tap(find.byKey(const Key('device_name_save')));
    await t.pumpAndSettle();
    expect(find.text(ja.deviceNameInvalid), findsOneWidget);
    expect(await identity.displayName(), 'My Phone');
  });

  testWidgets('pro section shows the store price', (t) async {
    await pump(t, purchase: FakePurchase('¥480'));
    expect(find.text('広告を消す — ¥480'), findsOneWidget);
    expect(find.text(ja.restorePurchases), findsOneWidget);
  });

  testWidgets('pro section shows no made-up price without a store price', (
    t,
  ) async {
    await pump(t);
    expect(find.text('広告を消す'), findsOneWidget);
    expect(find.textContaining('\$'), findsNothing);
  });

  testWidgets('pro buttons call the purchase service', (t) async {
    final p = FakePurchase('\$2.99');
    await pump(t, purchase: p);
    await t.tap(find.text('広告を消す — \$2.99'));
    await t.tap(find.text(ja.restorePurchases));
    expect(p.buys, 1);
    expect(p.restores, 1);
  });

  testWidgets('buy error shows a snackbar', (t) async {
    final p = FakePurchase('\$2.99')..throwOnBuy = true;
    await pump(t, purchase: p);
    await t.tap(find.text('広告を消す — \$2.99'));
    await t.pump();
    expect(find.text(ja.purchaseFailed), findsOneWidget);
  });

  testWidgets('no purchase service shows unavailable message', (t) async {
    await pump(t);
    await t.tap(find.text('広告を消す'));
    await t.pump();
    expect(find.text(ja.purchaseUnavailable), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 5));
    await t.tap(find.text(ja.restorePurchases));
    await t.pump();
    expect(find.text(ja.purchaseUnavailable), findsOneWidget);
  });

  testWidgets('restore with nothing restored says so', (t) async {
    final p = FakePurchase('\$2.99')..restoreResult = false;
    await pump(t, purchase: p);
    await t.tap(find.text(ja.restorePurchases));
    await t.pump();
    await t.pump();
    expect(find.text(ja.nothingToRestore), findsOneWidget);
  });

  testWidgets('saving device name shows confirmation', (t) async {
    await pump(t);
    await t.enterText(find.byKey(const Key('device_name_field')), 'Pad');
    await t.tap(find.byKey(const Key('device_name_save')));
    await t.pumpAndSettle();
    expect(find.text(ja.saved), findsOneWidget);
  });

  testWidgets('sensitivity persists on change end, not while dragging', (
    t,
  ) async {
    await pump(t);
    final g = await t.startGesture(
      t.getCenter(find.byKey(const Key('sensitivity_slider'))),
    );
    await g.moveBy(const Offset(200, 0));
    await t.pump();
    expect(settings.sensitivity.value, greaterThan(1.0));
    expect(prefs.getDouble('mouse_sensitivity'), isNull);
    await g.up();
    await t.pumpAndSettle();
    expect(prefs.getDouble('mouse_sensitivity'), settings.sensitivity.value);
  });

  testWidgets('purchased shows Pro 購入済み only', (t) async {
    await pump(
      t,
      prefsInit: {'is_pro': true},
      purchase: FakePurchase('\$2.99'),
    );
    expect(find.text(ja.proPurchased), findsOneWidget);
    expect(find.textContaining('広告を消す'), findsNothing);
    expect(find.text(ja.restorePurchases), findsNothing);
  });

  testWidgets('ad privacy row appears only where UMP requires it', (t) async {
    final required = ValueNotifier(false);
    var opened = 0;
    await pump(
      t,
      adPrivacyRequired: required,
      onAdPrivacyOptions: () async => opened++,
    );
    expect(find.text(ja.adPrivacySettings), findsNothing);
    required.value = true;
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text(ja.support),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(find.text(ja.adPrivacySettings));
    await t.pump();
    expect(opened, 1);
  });

  testWidgets('about links open privacy and support', (t) async {
    await pump(t);
    await t.scrollUntilVisible(
      find.text(ja.privacyPolicy),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.tap(find.text(ja.privacyPolicy));
    await t.scrollUntilVisible(
      find.text(ja.support),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(find.text(ja.support));
    await t.pumpAndSettle();
    await t.tap(find.text(ja.support));
    expect(opened, [
      'https://remodeck.vercel.app/privacy.html',
      'https://remodeck.vercel.app/',
    ]);
  });

  testWidgets('all features usable without pro (media, all shortcuts)', (
    t,
  ) async {
    // Pro is ad-free only: no gate in any control widget reads ProService.
    final src = [
      for (final f in [
        'lib/widgets/media_sheet.dart',
        'lib/widgets/shortcuts_sheet.dart',
        'lib/widgets/action_bar.dart',
        'lib/widgets/trackpad.dart',
        'lib/screens/control_screen.dart',
      ])
        _read(f),
    ];
    for (final s in src) {
      expect(s.contains('ProService'), isFalse);
      expect(s.contains('isPro'), isFalse);
      expect(s.contains('Icons.lock'), isFalse);
    }
  });
}

String _read(String p) => File(p).readAsStringSync();
