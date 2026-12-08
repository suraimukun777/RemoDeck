// Store-screenshot generator, not a unit test: it seeds prefs the same way tests do.
// ignore_for_file: invalid_use_of_visible_for_testing_member
// App Store screenshot generator (NOT part of the default `flutter test`).
// Run: flutter test screenshot_gen/store_screenshots_test.dart [--dart-define=SHOT_LANG=en]
// Renders the real widgets at 1320x2868 (440x956 @3x), ja (default) or en, dark.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:remodeck/l10n/app_localizations.dart';
import 'package:remodeck/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'ja');
const en = lang == 'en';
const outDir = '/Users/kugeraihikaru/アプリ/app5/screenshots/v1/$lang';
const cjkFont = '/System/Library/Fonts/ヒラギノ角ゴシック W4.ttc';
const boldFont = '/System/Library/Fonts/ヒラギノ角ゴシック W6.ttc';
const macName = en ? "Alex's MacBook Air" : '山田のMacBook Air';

class _Browser implements BonjourBrowser {
  final _f = StreamController<MacEndpoint>.broadcast();
  @override
  Stream<MacEndpoint> get found => _f.stream;
  @override
  Stream<String> get lost => const Stream.empty();
  @override
  Stream<Object> get errors => const Stream.empty();
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  void emit(MacEndpoint e) => _f.add(e);
}

class _Session implements RemoteSession {
  _Session(this.cur, [this.paired]);
  final PairedMacStore? paired;
  SessionStatus cur;
  @override
  Stream<SessionStatus> get status => const Stream.empty();
  @override
  SessionStatus get current => cur;
  @override
  Stream<String> get clipboardFromMac => const Stream.empty();
  @override
  void send(RemoDeckMessage m) {}
  @override
  void disconnect() {}
  @override
  void takeover() {}
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _Purchase implements PurchaseGateway {
  @override
  String? get price => en ? r'$2.99' : '¥480';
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

Future<void> _loadFonts() async {
  Future<void> reg(String family, List<String> paths) async {
    final l = FontLoader(family);
    for (final p in paths) {
      l.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
    }
    await l.load();
  }

  // Tests render with Roboto (Android default); back it with a CJK font so
  // Japanese is real glyphs. Bold weights come from W6.
  await reg('Roboto', [cjkFont]);
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  final icons =
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  await reg('MaterialIcons', [icons]);
}

final _boundary = GlobalKey();

Widget _app(Widget home) => RepaintBoundary(
  key: _boundary,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale(lang),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    theme: buildTheme(Brightness.dark),
    home: home,
  ),
);

Future<void> _view(WidgetTester t) async {
  t.view.physicalSize = const Size(1320, 2868);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
}

Future<void> _shot(WidgetTester t, String name) async {
  await t.pump(const Duration(milliseconds: 600));
  await t.runAsync(() async {
    final ro =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    Directory(outDir).createSync(recursive: true);
    final img = await ro.toImage(pixelRatio: 3.0);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$outDir/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('01 connect', (t) async {
    SharedPreferences.setMockInitialValues({'local_network_explained': true});
    final prefs = await SharedPreferences.getInstance();
    await _view(t);
    final store = PairedMacStore(MemorySecureKV());
    await t.runAsync(() => store.save(_mac(1, macName)));
    final id = (await t.runAsync(() => store.all()))!.single.id;
    final browser = _Browser();
    final discovery = DiscoveryService(browser, store);
    final session = _Session(SessionStatus.idle);
    await t.pumpWidget(
      _app(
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
      ),
    );
    await t.pump();
    browser.emit(
      MacEndpoint(
        name: macName,
        host: '10.0.0.2',
        port: 8765,
        id: id,
        txtVersion: '1',
      ),
    );
    browser.emit(
      MacEndpoint(
        name: 'Studio Mac',
        host: '10.0.0.3',
        port: 8765,
        id: '0123456789abcdef',
        txtVersion: '1',
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump();
    await _shot(t, '01-connect.png');
  });

  testWidgets('02 pairing', (t) async {
    await _view(t);
    await t.pumpWidget(
      _app(
        PairingScreen(macName: 'Studio Mac', sas: '482913', onCancel: () {}),
      ),
    );
    await _shot(t, '02-pairing.png');
  });

  Future<void> pumpControl(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await _view(t);
    await t.pumpWidget(
      _app(
        ControlScreen(
          session: _Session(
            const SessionStatus(
              state: SessionState.connected,
              macName: macName,
              macOs: 'macos',
            ),
          ),
          settings: SettingsStore(prefs),
          onOpenSettings: () {},
          trackpadTouching: ValueNotifier(false),
        ),
      ),
    );
    await t.pump();
  }

  testWidgets('03 trackpad', (t) async {
    await pumpControl(t);
    await _shot(t, '03-trackpad.png');
  });

  testWidgets('04 shortcuts', (t) async {
    await pumpControl(t);
    await t.tap(find.byKey(const Key('action_shortcuts')));
    await t.pumpAndSettle();
    await _shot(t, '04-shortcuts.png');
  });

  testWidgets('05 media', (t) async {
    await pumpControl(t);
    await t.tap(find.byKey(const Key('action_media')));
    await t.pumpAndSettle();
    await _shot(t, '05-media.png');
  });

  testWidgets('06 settings', (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await _view(t);
    final kv = MemorySecureKV();
    final paired = PairedMacStore(kv);
    await t.runAsync(() async {
      await paired.save(_mac(1, macName));
      await paired.save(_mac(2, 'Studio Mac'));
    });
    final identity = IdentityStore(kv, modelName: () async => 'iPhone 15');
    await t.pumpWidget(
      _app(
        SettingsScreen(
          settingsStore: SettingsStore(prefs),
          proService: ProService(prefs),
          purchaseService: _Purchase(),
          session: _Session(SessionStatus.idle, paired),
          paired: paired,
          identity: identity,
          openUrl: (_) async {},
        ),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pumpAndSettle();
    await _shot(t, '06-settings.png');
  });

  testWidgets('iap-review', (t) async {
    await _view(t);
    await t.pumpWidget(
      _app(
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
                    child: const Text('open'),
                  ),
                ),
              ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await _shot(t, 'iap-review.png');
  });
}
