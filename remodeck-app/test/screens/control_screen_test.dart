import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/screens/control_screen.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/widgets/trackpad.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../support/harness.dart';

class FakeSession implements RemoteSession {
  final ctl = StreamController<SessionStatus>.broadcast();
  final clip = StreamController<String>.broadcast();
  SessionStatus cur = const SessionStatus(
    state: SessionState.connected,
    macName: 'とても長い名前のMacBook Proとても長い名前のMacBook Pro',
    macOs: 'macos',
  );
  final sent = <Map<String, dynamic>>[];
  int disconnects = 0;
  @override
  void disconnect() => disconnects++;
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
    await t.pumpWidget(
      harness(
        ControlScreen(
          session: session,
          settings: settings,
          onOpenSettings: () {},
          trackpadTouching: ValueNotifier(false),
        ),
      ),
    );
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
    expect(find.text(ja.sendToMac), findsOneWidget);
  });

  testWidgets('tapping a shortcut sends key_combo with os modifier', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('action_shortcuts')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('shortcut_copy')));
    expect(session.sent.last, {
      'type': 'key_combo',
      'keys': ['cmd', 'c'],
    });
    await t.ensureVisible(find.byKey(const Key('shortcut_mission_control')));
    await t.pump();
    await t.tap(find.byKey(const Key('shortcut_mission_control')));
    expect(session.sent.last, {'type': 'key_press', 'key': 'mission_control'});
    await t.ensureVisible(find.byKey(const Key('shortcut_desktop_left')));
    await t.pump();
    await t.tap(find.byKey(const Key('shortcut_desktop_left')));
    expect(session.sent.last, {
      'type': 'key_combo',
      'keys': ['ctrl', 'left'],
    });
  });

  testWidgets('windows mac os uses ctrl', (t) async {
    await pump(t);
    session.cur = const SessionStatus(
      state: SessionState.connected,
      macName: 'PC',
      macOs: 'windows',
    );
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
      // The trackpad throttles moves by wall clock (16 ms): let real time
      // pass so the second gesture is not dropped (was flaky).
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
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

  testWidgets('keyboard button toggles the live keyboard; trackpad stays', (
    t,
  ) async {
    await pump(t);
    expect(find.byKey(const Key('live_input')), findsNothing);
    final fullHeight = t.getSize(find.byType(Trackpad)).height;

    await t.tap(find.byKey(const Key('action_keyboard')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('live_input')), findsOneWidget);
    expect(t.testTextInput.isVisible, isTrue);
    // Simulate the iPhone keyboard taking the bottom of the screen.
    t.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    await t.pumpAndSettle();
    final shrunk = t.getSize(find.byType(Trackpad)).height;
    expect(shrunk, lessThan(fullHeight));
    expect(shrunk, greaterThan(120), reason: 'trackpad still usable');
    expect(t.takeException(), isNull);

    t.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '\u200Bx',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    await t.pump();
    expect(session.sent.last, {'type': 'text_input', 'text': 'x'});

    t.view.resetViewInsets();
    await t.tap(find.byKey(const Key('action_keyboard')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('live_input')), findsNothing);
  });

  testWidgets('banner shows when accessibility permission missing', (t) async {
    await pump(t);
    expect(find.text(ja.accessibilityBanner), findsNothing);
    session.cur = const SessionStatus(
      state: SessionState.connected,
      macPermissionMissing: true,
    );
    session.ctl.add(session.cur);
    await t.pump();
    expect(find.text(ja.accessibilityBanner), findsOneWidget);
  });

  testWidgets('reconnect banner: label, failure reason, choose-Mac button', (
    t,
  ) async {
    await pump(t);
    expect(find.byKey(const Key('reconnect_banner')), findsNothing);

    session.cur = const SessionStatus(
      state: SessionState.reconnecting,
      macName: 'Studio',
    );
    session.ctl.add(session.cur);
    await t.pump();
    expect(find.byKey(const Key('reconnect_banner')), findsOneWidget);
    expect(find.text(ja.reconnectingShort), findsOneWidget);
    expect(find.text(ja.failureUnreachable), findsNothing);

    session.cur = const SessionStatus(
      state: SessionState.reconnecting,
      macName: 'Studio',
      failure: SessionFailure.unreachable,
    );
    session.ctl.add(session.cur);
    await t.pump();
    await t.pump();
    expect(find.text(ja.failureUnreachable), findsOneWidget);

    await t.tap(find.text(ja.chooseMac));
    await t.pump();
    expect(session.disconnects, 1);

    session.cur = const SessionStatus(
      state: SessionState.connected,
      macName: 'Studio',
    );
    session.ctl.add(session.cur);
    await t.pump();
    expect(find.byKey(const Key('reconnect_banner')), findsNothing);
  });

  testWidgets('reconnect banner also shows while connecting', (t) async {
    await pump(t);
    session.cur = const SessionStatus(
      state: SessionState.connecting,
      macName: 'Studio',
    );
    session.ctl.add(session.cur);
    await t.pump();
    expect(find.byKey(const Key('reconnect_banner')), findsOneWidget);
    expect(find.text(ja.chooseMac), findsOneWidget);
  });

  testWidgets('open sheet is closed when ControlScreen is disposed', (t) async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(await SharedPreferences.getInstance());
    session = FakeSession();
    final showControl = ValueNotifier(true);
    await t.pumpWidget(
      harness(
        ValueListenableBuilder<bool>(
          valueListenable: showControl,
          builder:
              (_, v, __) =>
                  v
                      ? ControlScreen(
                        session: session,
                        settings: settings,
                        onOpenSettings: () {},
                        trackpadTouching: ValueNotifier(false),
                      )
                      : const Scaffold(body: Text('connect')),
        ),
      ),
    );
    await t.tap(find.byKey(const Key('action_shortcuts')));
    await t.pumpAndSettle();
    expect(find.text('コピー'), findsOneWidget);
    showControl.value = false; // same Navigator stays alive
    await t.pumpAndSettle();
    expect(find.text('コピー'), findsNothing);
    expect(find.text('connect'), findsOneWidget);
  });

  testWidgets(
    'connection dot and sheet barrier have localized semantics',
    (t) async {
      final handle = t.ensureSemantics();
      await pump(t);
      expect(find.bySemanticsLabel(ja.connectionConnected), findsOneWidget);
      await t.tap(find.byKey(const Key('action_media')));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(ja.closeSheet), findsOneWidget);
      handle.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets('English locale shows English labels', (t) async {
    await pump(t);
    await t.pumpWidget(
      harness(
        ControlScreen(
          session: session,
          settings: settings,
          onOpenSettings: () {},
          trackpadTouching: ValueNotifier(false),
        ),
        locale: const Locale('en'),
      ),
    );
    expect(find.text('Keyboard'), findsOneWidget);
    expect(find.text('Shortcuts'), findsOneWidget);
    expect(find.text('Clipboard'), findsOneWidget);
  });

  testWidgets('tap on trackpad clicks and keeps the keyboard open', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('action_keyboard')));
    await t.pumpAndSettle();
    session.sent.clear();
    await t.tapAt(const Offset(150, 150));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('live_input')), findsOneWidget);
    expect(session.sent.where((m) => m['type'] == 'mouse_click'), hasLength(1));
  });

  testWidgets('tap on trackpad clicks when keyboard is closed', (t) async {
    await pump(t);
    await t.tapAt(const Offset(150, 150));
    await t.pump(const Duration(milliseconds: 500));
    expect(session.sent.where((m) => m['type'] == 'mouse_click'), hasLength(1));
  });

  testWidgets('moving and L/R buttons still work with keyboard open', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const Key('action_keyboard')));
    await t.pumpAndSettle();
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    final g = await t.startGesture(const Offset(150, 150));
    await t.pump(const Duration(milliseconds: 30));
    await g.moveBy(const Offset(10, 0));
    await t.pump(const Duration(milliseconds: 30));
    await g.up();
    await t.pump(const Duration(milliseconds: 400));
    expect(session.sent.any((m) => m['type'] == 'mouse_move'), isTrue);
    expect(find.byKey(const Key('live_input')), findsOneWidget);
    session.sent.clear();
    await t.tap(find.byKey(const Key('btn_left_click')));
    await t.pump();
    expect(session.sent.single['type'], 'mouse_click');
    expect(find.byKey(const Key('live_input')), findsOneWidget);
  });

  group('inline shortcuts panel', () {
    Finder panel() => find.byKey(const Key('shortcuts_panel'));
    int clicks() =>
        session.sent.where((m) => m['type'] == 'mouse_click').length;

    testWidgets('toggle opens/closes; not a modal sheet', (t) async {
      await pump(t);
      expect(panel(), findsNothing);
      await t.tap(find.byKey(const Key('action_shortcuts')));
      await t.pumpAndSettle();
      expect(panel(), findsOneWidget);
      expect(find.byType(ModalBottomSheetRoute), findsNothing);
      expect(find.byKey(const Key('shortcut_copy')), findsOneWidget);
      await t.tap(find.byKey(const Key('action_shortcuts')));
      await t.pumpAndSettle();
      expect(panel(), findsNothing);
    });

    testWidgets('close control closes the panel', (t) async {
      await pump(t);
      await t.tap(find.byKey(const Key('action_shortcuts')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('shortcuts_close')));
      await t.pumpAndSettle();
      expect(panel(), findsNothing);
    });

    testWidgets('only one inline panel at a time', (t) async {
      await pump(t);
      await t.tap(find.byKey(const Key('action_keyboard')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('action_shortcuts')));
      await t.pumpAndSettle();
      expect(panel(), findsOneWidget);
      expect(find.byKey(const Key('live_input')), findsNothing);
      await t.tap(find.byKey(const Key('action_keyboard')));
      await t.pumpAndSettle();
      expect(panel(), findsNothing);
      expect(find.byKey(const Key('live_input')), findsOneWidget);
    });

    testWidgets('trackpad works while open: tap clicks, panel stays', (
      t,
    ) async {
      await pump(t);
      await t.tap(find.byKey(const Key('action_shortcuts')));
      await t.pumpAndSettle();
      session.sent.clear();
      await t.tapAt(const Offset(150, 150));
      await t.pump(const Duration(milliseconds: 500));
      expect(clicks(), 1);
      expect(panel(), findsOneWidget);
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      final g = await t.startGesture(const Offset(150, 150));
      await t.pump(const Duration(milliseconds: 30));
      await g.moveBy(const Offset(30, 0));
      await t.pump(const Duration(milliseconds: 30));
      await g.up();
      await t.pump(const Duration(milliseconds: 400));
      expect(session.sent.any((m) => m['type'] == 'mouse_move'), isTrue);
    });

    testWidgets('shortcut tap sends and leaves panel open', (t) async {
      await pump(t);
      await t.tap(find.byKey(const Key('action_shortcuts')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('shortcut_copy')));
      await t.pump();
      expect(session.sent.last, {
        'type': 'key_combo',
        'keys': ['cmd', 'c'],
      });
      expect(panel(), findsOneWidget);
    });

    testWidgets('panel capped at 45% of height; trackpad stays big', (t) async {
      await pump(t);
      final full = t.getSize(find.byType(Trackpad)).height;
      await t.tap(find.byKey(const Key('action_shortcuts')));
      await t.pumpAndSettle();
      expect(t.getSize(panel()).height, lessThanOrEqualTo(800 * 0.45 + 0.5));
      final shrunk = t.getSize(find.byType(Trackpad)).height;
      expect(shrunk, lessThan(full));
      expect(shrunk, greaterThan(150));
      expect(t.takeException(), isNull);
    });

    testWidgets('action bar marks the open panel/keyboard', (t) async {
      await pump(t);
      final handle = t.ensureSemantics();
      bool active(String k) => t
          .getSemantics(find.byKey(Key(k)))
          // ignore: deprecated_member_use
          .hasFlag(SemanticsFlag.isSelected);
      expect(active('action_shortcuts'), isFalse);
      await t.tap(find.byKey(const Key('action_shortcuts')));
      await t.pumpAndSettle();
      expect(active('action_shortcuts'), isTrue);
      expect(active('action_keyboard'), isFalse);
      await t.tap(find.byKey(const Key('action_keyboard')));
      await t.pumpAndSettle();
      expect(active('action_shortcuts'), isFalse);
      expect(active('action_keyboard'), isTrue);
      handle.dispose();
    });
  });
}
