// Single-line label rule: at 375x667, in Japanese and English, no label
// wraps or gets truncated, and nothing overflows.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/l10n/app_localizations.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/protocol/handshake.dart';
import 'package:remodeck/screens/connect_screen.dart';
import 'package:remodeck/screens/control_screen.dart';
import 'package:remodeck/screens/pairing_screen.dart';
import 'package:remodeck/screens/settings_screen.dart';
import 'package:remodeck/services/discovery_service.dart';
import 'package:remodeck/services/identity_store.dart';
import 'package:remodeck/services/paired_mac_store.dart';
import 'package:remodeck/services/pro_service.dart';
import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/widgets/session_listener.dart';
import 'package:remodeck/widgets/usage_timer_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/harness.dart';

/// 40-character Mac / device names.
const name40 = 'MacBook Pro (Design Studio) 16-inch 2024';
const name40ja = 'デザイン部のとても長い名前の MacBook Pro 16 インチ 2024 年';

class _Browser implements BonjourBrowser {
  final _f = StreamController<MacEndpoint>.broadcast();
  final _e = StreamController<Object>.broadcast();
  @override
  Stream<MacEndpoint> get found => _f.stream;
  @override
  Stream<String> get lost => const Stream.empty();
  @override
  Stream<Object> get errors => _e.stream;
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
}

class _Session implements RemoteSession {
  _Session(this.cur, [this.paired]);
  final PairedMacStore? paired;
  final ctl = StreamController<SessionStatus>.broadcast();
  SessionStatus cur;
  void emit(SessionStatus s) {
    cur = s;
    ctl.add(s);
  }

  @override
  Stream<SessionStatus> get status => ctl.stream;
  @override
  SessionStatus get current => cur;
  @override
  Stream<String> get clipboardFromMac => const Stream.empty();
  @override
  void send(RemoDeckMessage m) => jsonDecode(m.toJson());
  @override
  void disconnect() {}
  @override
  void takeover() {}
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _Purchase implements PurchaseGateway {
  @override
  String? get price => '¥480';
  @override
  Stream<PurchaseEvent> get statusStream => const Stream.empty();
  @override
  Stream<PurchaseEvent> get userEvents => const Stream.empty();
  @override
  Future<void> buyPro() async {}
  @override
  Future<bool> restorePurchases() async => false;
}

PairedMac _mac(int seed, String name) {
  final pk = List.filled(32, seed);
  return PairedMac(
    id: macIdFromPublicKey(pk),
    name: name,
    publicKey: pk,
    pairedAt: DateTime.utc(2026),
  );
}

bool _keyEnds(Widget w, String suffix) {
  final k = w.key;
  return k is ValueKey<String> && k.value.endsWith(suffix);
}

List<RenderParagraph> _paragraphsUnder(Element e) {
  final out = <RenderParagraph>[];
  void visit(RenderObject r) {
    if (r is RenderParagraph) out.add(r);
    r.visitChildren(visit);
  }

  final r = e.renderObject;
  if (r != null) visit(r);
  return out;
}

/// Checks every RenderParagraph currently in the tree.
///
/// - Text keyed `*_name` (user-chosen Mac / device names) may be ellipsized,
///   but must still be single-line.
/// - Text keyed `*_body` (explanations, clipboard contents) may wrap.
/// - Everything else is a label: `maxLines == 1` and not truncated.
void expectSingleLineLabels(WidgetTester t, String where) {
  expect(t.takeException(), isNull, reason: '$where: exception (overflow?)');
  final names = <RenderParagraph>{};
  final bodies = <RenderParagraph>{};
  for (final e in find.byType(Icon, skipOffstage: false).evaluate()) {
    bodies.addAll(_paragraphsUnder(e)); // glyphs, not labels
  }
  for (final e in find.byType(Text, skipOffstage: false).evaluate()) {
    if (_keyEnds(e.widget, '_name')) names.addAll(_paragraphsUnder(e));
    if (_keyEnds(e.widget, '_body')) bodies.addAll(_paragraphsUnder(e));
  }
  var checked = 0;
  for (final p in t.allRenderObjects.whereType<RenderParagraph>()) {
    if (bodies.contains(p) || !p.attached || !p.hasSize) continue;
    final text = p.text.toPlainText();
    if (text.trim().isEmpty) continue;
    checked++;
    expect(p.maxLines, 1, reason: '$where: "$text" is not maxLines: 1');
    if (names.contains(p)) continue;
    expect(p.didExceedMaxLines, isFalse, reason: '$where: "$text" truncated');
    // softWrap: false lays out unconstrained and clips: compare widths too.
    expect(
      p.getMaxIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(p.size.width + 0.5),
      reason: '$where: "$text" clipped',
    );
  }
  expect(checked, greaterThan(0), reason: '$where: nothing checked');
}

Future<void> _setView(WidgetTester t) async {
  t.view.physicalSize = const Size(375 * 3, 667 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

/// Real iOS text (SF Pro) runs a little wider than Roboto: measure with a
/// 5% margin.
const _margin = 1.05;

void main() {
  setUpAll(loadRoboto);

  for (final locale in const [Locale('ja'), Locale('en')]) {
    final AppLocalizations l = locale.languageCode == 'ja' ? ja : en;
    final macName = locale.languageCode == 'ja' ? name40ja : name40;
    final tag = locale.languageCode;

    test('[$tag] 40-char fixtures', () {
      expect(name40.length, 40);
      expect(name40ja.length, 40);
    });

    group('noLabelWrapsAt375ptInJaAndEn [$tag]', () {
      late SharedPreferences prefs;
      late PairedMacStore store;

      setUp(() async {
        SharedPreferences.setMockInitialValues({
          'local_network_explained': true,
        });
        prefs = await SharedPreferences.getInstance();
        store = PairedMacStore(MemorySecureKV());
      });

      Future<_Session> pumpConnect(
        WidgetTester t, {
        SessionStatus status = SessionStatus.idle,
        bool deny = false,
      }) async {
        await _setView(t);
        final browser = _Browser();
        final discovery = DiscoveryService(
          browser,
          store,
          denyAfter: Duration.zero,
        );
        final session = _Session(status);
        await t.pumpWidget(
          harness(
            SessionListener(
              session: session,
              child: ConnectFlow(
                session: session,
                discovery: discovery,
                paired: store,
                prefs: prefs,
                openUrl: (_) async {},
              ),
            ),
            locale: locale,
            textScale: _margin,
          ),
        );
        await t.pump();
        if (deny) browser._e.add('boom');
        return session;
      }

      testWidgets('local network explanation', (t) async {
        SharedPreferences.setMockInitialValues({});
        prefs = await SharedPreferences.getInstance();
        await pumpConnect(t);
        await _settle(t);
        expect(find.text(l.explainLocalNetwork), findsOneWidget);
        expectSingleLineLabels(t, 'explanation');
      });

      testWidgets('connect list empty', (t) async {
        await pumpConnect(t);
        await _settle(t);
        expect(find.text(l.nothingFound), findsOneWidget);
        expectSingleLineLabels(t, 'connect empty');
      });

      testWidgets('connect list rows', (t) async {
        await t.runAsync(() => store.save(_mac(1, macName)));
        final pairedId = (await t.runAsync(() => store.all()))!.single.id;
        await _setView(t);
        final browser = _Browser();
        final discovery = DiscoveryService(browser, store);
        final session = _Session(SessionStatus.idle);
        await t.pumpWidget(
          harness(
            SessionListener(
              session: session,
              child: ConnectFlow(
                session: session,
                discovery: discovery,
                paired: store,
                prefs: prefs,
                openUrl: (_) async {},
              ),
            ),
            locale: locale,
            textScale: _margin,
          ),
        );
        await t.pump();
        for (final e in [
          MacEndpoint(
            name: macName,
            host: '10.0.0.2',
            port: 8765,
            id: pairedId,
            txtVersion: '1',
          ),
          MacEndpoint(
            name: '$macName 2'.substring(1),
            host: '10.0.0.3',
            port: 8765,
            id: '0123456789abcdef',
            txtVersion: '1',
          ),
          MacEndpoint(
            name: '$macName 3'.substring(2),
            host: '10.0.0.4',
            port: 8765,
            id: 'fedcba9876543210',
            txtVersion: '2',
          ),
        ]) {
          browser._f.add(e);
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await t.pump();
        }
        expect(find.text(l.paired), findsOneWidget);
        expect(find.text(l.tapToConnect), findsOneWidget);
        expect(find.text(l.versionMismatchRow), findsOneWidget);
        expectSingleLineLabels(t, 'connect rows');

        session.emit(
          SessionStatus(state: SessionState.reconnecting, macName: macName),
        );
        await _settle(t);
        expect(find.text(l.reconnecting), findsOneWidget);
        expectSingleLineLabels(t, 'connect reconnecting');

        // Manual entry sheet (with the validation error shown).
        await t.tap(find.text(l.manualConnect));
        await _settle(t); // the search spinner never settles
        expect(find.text(l.scanQr), findsOneWidget);
        expectSingleLineLabels(t, 'manual sheet');
        await t.tap(find.text(l.connect));
        await t.pump();
        expect(find.text(l.manualInvalid), findsOneWidget);
        expectSingleLineLabels(t, 'manual sheet invalid');
      });

      testWidgets('local network denied hint', (t) async {
        await pumpConnect(t, deny: true);
        await _settle(t);
        // Re-evaluated after denyAfter.
        await t.pump(const Duration(seconds: 2));
        expect(find.text(l.localNetworkNeeded), findsOneWidget);
        expectSingleLineLabels(t, 'denied');
      });

      testWidgets('pairing screen', (t) async {
        await _setView(t);
        await t.pumpWidget(
          harness(
            PairingScreen(macName: macName, sas: '482913', onCancel: () {}),
            locale: locale,
            textScale: _margin,
          ),
        );
        expect(find.text(l.allowOnMac), findsOneWidget);
        expectSingleLineLabels(t, 'pairing');
      });

      Future<void> pumpControl(WidgetTester t) async {
        await _setView(t);
        final settings = SettingsStore(prefs);
        final session = _Session(
          SessionStatus(
            state: SessionState.connected,
            macName: macName,
            macOs: 'macos',
            macPermissionMissing: true,
          ),
        );
        await t.pumpWidget(
          harness(
            ControlScreen(
              session: session,
              settings: settings,
              onOpenSettings: () {},
              trackpadTouching: ValueNotifier(false),
            ),
            locale: locale,
            textScale: _margin,
          ),
        );
        await t.pump();
      }

      testWidgets('control screen, keyboard closed and open', (t) async {
        await pumpControl(t);
        expect(find.text(l.keyboard), findsOneWidget);
        expect(find.text(l.accessibilityBanner), findsOneWidget);
        expectSingleLineLabels(t, 'control');

        await t.tap(find.byKey(const Key('action_keyboard')));
        await t.pump();
        expect(find.byKey(const Key('live_input')), findsOneWidget);
        expectSingleLineLabels(t, 'control + keyboard');
      });

      testWidgets('control screen with inline shortcuts panel', (t) async {
        await pumpControl(t);
        await t.tap(find.byKey(const Key('action_shortcuts')));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('shortcuts_panel')), findsOneWidget);
        expectSingleLineLabels(t, 'control + shortcuts panel');
      });

      testWidgets('control screen reconnecting banner', (t) async {
        await _setView(t);
        final session = _Session(
          SessionStatus(
            state: SessionState.reconnecting,
            macName: macName,
            failure: SessionFailure.unreachable,
          ),
        );
        await t.pumpWidget(
          harness(
            ControlScreen(
              session: session,
              settings: SettingsStore(prefs),
              onOpenSettings: () {},
              trackpadTouching: ValueNotifier(false),
            ),
            locale: locale,
            textScale: _margin,
          ),
        );
        await t.pump();
        expect(find.text(l.reconnectingShort), findsOneWidget);
        expect(find.text(l.chooseMac), findsOneWidget);
        expectSingleLineLabels(t, 'control reconnecting');
      });

      for (final sheet in ['media', 'clipboard']) {
        testWidgets('$sheet sheet', (t) async {
          await pumpControl(t);
          await t.tap(find.byKey(Key('action_$sheet')));
          await t.pumpAndSettle();
          expectSingleLineLabels(t, '$sheet sheet');
        });
      }

      Future<void> pumpSettings(WidgetTester t, {required bool pro}) async {
        SharedPreferences.setMockInitialValues({if (pro) 'is_pro': true});
        prefs = await SharedPreferences.getInstance();
        await _setView(t);
        final kv = MemorySecureKV();
        final paired = PairedMacStore(kv);
        await t.runAsync(() async {
          await paired.save(_mac(1, macName));
          await paired.save(_mac(2, '${macName.substring(1)}X'));
        });
        final identity = IdentityStore(kv, modelName: () async => 'iPhone 15');
        await t.pumpWidget(
          harness(
            SettingsScreen(
              settingsStore: SettingsStore(prefs),
              proService: ProService(prefs),
              purchaseService: _Purchase(),
              session: _Session(
                SessionStatus(state: SessionState.connected, macName: macName),
                paired,
              ),
              paired: paired,
              identity: identity,
              openUrl: (_) async {},
            ),
            locale: locale,
            textScale: _margin,
          ),
        );
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pumpAndSettle();
      }

      Future<void> scrollThrough(WidgetTester t, String where) async {
        for (var i = 0; i < 8; i++) {
          expectSingleLineLabels(t, '$where @$i');
          await t.drag(find.byType(ListView), const Offset(0, -250));
          await t.pumpAndSettle();
        }
      }

      testWidgets('settings (free)', (t) async {
        await pumpSettings(t, pro: false);
        expect(find.text(l.settings), findsOneWidget);
        await scrollThrough(t, 'settings');
        expect(find.text(l.removeAds('¥480')), findsOneWidget);
      });

      testWidgets('settings (pro, name error)', (t) async {
        await pumpSettings(t, pro: true);
        await t.ensureVisible(find.byKey(const Key('device_name_save')));
        await t.pumpAndSettle();
        await t.enterText(find.byKey(const Key('device_name_field')), '');
        await t.tap(find.byKey(const Key('device_name_save')));
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pumpAndSettle();
        expect(find.text(l.deviceNameInvalid), findsOneWidget);
        await scrollThrough(t, 'settings pro');
      });

      testWidgets('ad gate dialog', (t) async {
        await _setView(t);
        await t.pumpWidget(
          harness(
            Builder(
              builder:
                  (c) => Scaffold(
                    body: Center(
                      child: TextButton(
                        onPressed:
                            () => showDialog<void>(
                              context: c,
                              builder:
                                  (_) => UsageTimerDialog(
                                    onWatchAd: () {},
                                    onUpgradePro: () {},
                                  ),
                            ),
                        child: const Text('open', maxLines: 1),
                      ),
                    ),
                  ),
            ),
            locale: locale,
            textScale: _margin,
          ),
        );
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        expect(find.text(l.usageGateWatchAd), findsOneWidget);
        expectSingleLineLabels(t, 'ad gate');
      });

      testWidgets('takeover dialog', (t) async {
        final session = await pumpConnect(t);
        await _settle(t);
        session.emit(
          SessionStatus(
            state: SessionState.connecting,
            macName: macName,
            busyHolder: macName,
          ),
        );
        await _settle(t);
        expect(find.text(l.busyMessage(macName)), findsOneWidget);
        expectSingleLineLabels(t, 'takeover');
      });
    });
  }
}
