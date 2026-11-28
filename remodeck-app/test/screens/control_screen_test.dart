import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/screens/control_screen.dart';
import 'package:remodeck/screens/strings_tmp.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSession implements RemoteSession {
  final ctl = StreamController<SessionStatus>.broadcast();
  final clip = StreamController<String>.broadcast();
  SessionStatus cur = const SessionStatus(
    state: SessionState.connected,
    macName: 'とても長い名前のMacBook Proとても長い名前のMacBook Pro',
    macOs: 'macos',
  );
  final sent = <Map<String, dynamic>>[];
  @override
  Stream<SessionStatus> get status => ctl.stream;
  @override
  SessionStatus get current => cur;
  @override
  Stream<String> get clipboardFromMac => clip.stream;
  @override
  void send(RemoDeckMessage m) =>
      sent.add(jsonDecode(m.toJson()) as Map<String, dynamic>);
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

void main() {
  late FakeSession session;
  late SettingsStore settings;

  Future<void> pump(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(await SharedPreferences.getInstance());
    session = FakeSession();
    t.view.physicalSize = const Size(375 * 3, 800 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: ControlScreen(
        session: session,
        settings: settings,
        onOpenSettings: () {},
        trackpadTouching: ValueNotifier(false),
      ),
    ));
  }

  testWidgets('only L and R click buttons exist', (t) async {
    await pump(t);
    expect(find.byKey(const Key('btn_left_click')), findsOneWidget);
    expect(find.byKey(const Key('btn_right_click')), findsOneWidget);
    expect(find.byKey(const Key('btn_middle_click')), findsNothing);
  });

  testWidgets('action bar opens shortcuts/media/clipboard sheets', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('action_shortcuts')));
    await t.pumpAndSettle();
    expect(find.text('コピー'), findsOneWidget);
    expect(find.text('Mission Control'), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('action_media')));
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('action_clipboard')));
    await t.pumpAndSettle();
    expect(find.text(kSendToMac), findsOneWidget);
  });

  testWidgets('tapping a shortcut sends key_combo with os modifier', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('action_shortcuts')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('shortcut_copy')));
    expect(session.sent.last, {'type': 'key_combo', 'keys': ['cmd', 'c']});
    await t.tap(find.byKey(const Key('shortcut_mission_control')));
    expect(session.sent.last, {'type': 'key_press', 'key': 'mission_control'});
    await t.tap(find.byKey(const Key('shortcut_desktop_left')));
    expect(session.sent.last, {'type': 'key_combo', 'keys': ['ctrl', 'left']});
  });

  testWidgets('windows mac os uses ctrl', (t) async {
    await pump(t);
    session.cur = const SessionStatus(
        state: SessionState.connected, macName: 'PC', macOs: 'windows');
    session.ctl.add(session.cur);
    await t.pump();
    await t.tap(find.byKey(const Key('action_shortcuts')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('shortcut_copy')));
    expect(session.sent.last['keys'], ['ctrl', 'c']);
  });

  testWidgets('sensitivity change applies without leaving screen', (t) async {
    await pump(t);
    Future<double> moveDx() async {
      session.sent.clear();
      final g = await t.startGesture(const Offset(150, 300));
      await t.pump(const Duration(milliseconds: 30));
      await g.moveBy(const Offset(10, 0));
      await t.pump(const Duration(milliseconds: 30));
      await g.up();
      await t.pump(const Duration(milliseconds: 400));
      return (session.sent.firstWhere((m) => m['type'] == 'mouse_move')['dx']
              as num)
          .toDouble();
    }

    final before = await moveDx();
    await settings.setSensitivity(2.0);
    final after = await moveDx();
    expect(after, closeTo(before * 2, 0.001));
  });

  testWidgets('banner shows when accessibility permission missing', (t) async {
    await pump(t);
    expect(find.text(kAccessibilityBanner), findsNothing);
    session.cur = const SessionStatus(
        state: SessionState.connected, macPermissionMissing: true);
    session.ctl.add(session.cur);
    await t.pump();
    expect(find.text(kAccessibilityBanner), findsOneWidget);
  });

  testWidgets('open sheet is closed when ControlScreen is disposed', (t) async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(await SharedPreferences.getInstance());
    session = FakeSession();
    final showControl = ValueNotifier(true);
    await t.pumpWidget(MaterialApp(
      home: ValueListenableBuilder<bool>(
        valueListenable: showControl,
        builder: (_, v, __) => v
            ? ControlScreen(
                session: session,
                settings: settings,
                onOpenSettings: () {},
                trackpadTouching: ValueNotifier(false),
              )
            : const Scaffold(body: Text('connect')),
      ),
    ));
    await t.tap(find.byKey(const Key('action_shortcuts')));
    await t.pumpAndSettle();
    expect(find.text('コピー'), findsOneWidget);
    showControl.value = false; // same Navigator stays alive
    await t.pumpAndSettle();
    expect(find.text('コピー'), findsNothing);
    expect(find.text('connect'), findsOneWidget);
  });
}
