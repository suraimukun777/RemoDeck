import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/widgets/trackpad.dart';
import '../support/harness.dart';

void main() {
  testWidgets('Trackpad renders only L and R click buttons', (tester) async {
    await tester.pumpWidget(
      harness(Scaffold(body: Trackpad(onMessage: (_) {}))),
    );
    expect(find.byKey(const Key('btn_left_click')), findsOneWidget);
    expect(find.byKey(const Key('btn_right_click')), findsOneWidget);
    expect(find.byKey(const Key('btn_middle_click')), findsNothing);
    expect(find.textContaining('Space'), findsNothing);
  });

  testWidgets('Left click button sends message', (tester) async {
    RemoDeckMessage? last;
    await tester.pumpWidget(
      harness(Scaffold(body: Trackpad(onMessage: (m) => last = m))),
    );
    await tester.tap(find.byKey(const Key('btn_left_click')));
    await tester.pump();
    expect(last!.type, 'mouse_click');
    expect(last!.toJson(), contains('left'));
  });

  testWidgets('touching notifier follows fingers', (tester) async {
    final touching = ValueNotifier(false);
    await tester.pumpWidget(
      harness(Scaffold(body: Trackpad(onMessage: (_) {}, touching: touching))),
    );
    final g = await tester.startGesture(const Offset(100, 100));
    expect(touching.value, isTrue);
    await g.up();
    expect(touching.value, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('touching is false after pointer cancel', (tester) async {
    final touching = ValueNotifier(false);
    await tester.pumpWidget(
      harness(Scaffold(body: Trackpad(onMessage: (_) {}, touching: touching))),
    );
    final g = await tester.startGesture(const Offset(100, 100));
    expect(touching.value, isTrue);
    await g.cancel();
    expect(touching.value, isFalse);
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets(
    'dispose while touching resets touching, even if notifier is gone',
    (tester) async {
      final touching = ValueNotifier(false);
      await tester.pumpWidget(
        harness(
          Scaffold(body: Trackpad(onMessage: (_) {}, touching: touching)),
        ),
      );
      await tester.startGesture(const Offset(100, 100));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
      expect(touching.value, isFalse);

      // Owner disposes the notifier right after the trackpad: no throw.
      final t2 = ValueNotifier(false);
      await tester.pumpWidget(
        harness(Scaffold(body: Trackpad(onMessage: (_) {}, touching: t2))),
      );
      await tester.startGesture(const Offset(100, 100));
      await tester.pumpWidget(const SizedBox());
      t2.dispose();
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(milliseconds: 500));
    },
  );

  testWidgets('dispose while dragging sends mouse_up', (tester) async {
    final sent = <RemoDeckMessage>[];
    await tester.pumpWidget(
      harness(Scaffold(body: Trackpad(onMessage: sent.add))),
    );
    await tester.startGesture(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 350));
    expect(sent.map((m) => m.type), contains('mouse_down'));
    await tester.pumpWidget(const SizedBox());
    expect(sent.last.type, 'mouse_up');
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('a hold-drag with a tiny move sends no extra click', (
    tester,
  ) async {
    final sent = <RemoDeckMessage>[];
    await tester.pumpWidget(
      harness(Scaffold(body: Trackpad(onMessage: sent.add))),
    );
    final g = await tester.startGesture(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 350));
    await g.moveBy(const Offset(6, 0));
    await g.up();
    await tester.pump(const Duration(seconds: 1));
    final types = sent.map((m) => m.type).where((t) => t != 'mouse_move');
    expect(types, ['mouse_down', 'mouse_up']);
  });

  testWidgets('a hold then a quick tap is not a double click', (tester) async {
    final sent = <RemoDeckMessage>[];
    await tester.pumpWidget(
      harness(Scaffold(body: Trackpad(onMessage: sent.add))),
    );
    final g = await tester.startGesture(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 350));
    await g.up();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(const Offset(100, 100));
    await tester.pump(const Duration(seconds: 1));
    expect(sent.map((m) => m.type), isNot(contains('mouse_double_click')));
  });

  testWidgets('a normal tap after a drag still clicks', (tester) async {
    final sent = <RemoDeckMessage>[];
    await tester.pumpWidget(
      harness(Scaffold(body: Trackpad(onMessage: sent.add))),
    );
    final g = await tester.startGesture(const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 350));
    await g.up();
    await tester.pump(const Duration(seconds: 1));
    sent.clear();
    await tester.tapAt(const Offset(100, 100));
    await tester.pump(const Duration(seconds: 1));
    expect(sent.map((m) => m.type), ['mouse_click']);
  });

  Future<List<Map<String, dynamic>>> twoFingerDragDown(
    WidgetTester tester, {
    ValueListenable<bool>? invert,
  }) async {
    final sent = <Map<String, dynamic>>[];
    await tester.pumpWidget(
      harness(
        Scaffold(
          body: Trackpad(
            onMessage:
                (m) => sent.add(jsonDecode(m.toJson()) as Map<String, dynamic>),
            invertScroll: invert,
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    final a = await tester.startGesture(const Offset(100, 100), pointer: 1);
    final b = await tester.startGesture(const Offset(160, 100), pointer: 2);
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await a.moveBy(const Offset(0, 12));
      await b.moveBy(const Offset(0, 12));
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 500));
    return sent.where((m) => m['type'] == 'scroll').toList();
  }

  testWidgets('natural scrolling by default: fingers down -> positive dy', (
    tester,
  ) async {
    final scrolls = await twoFingerDragDown(tester);
    expect(scrolls, isNotEmpty);
    expect(scrolls.every((m) => (m['dy'] as num) > 0), isTrue);
  });

  testWidgets('reverse switch flips the scroll direction', (tester) async {
    final scrolls = await twoFingerDragDown(
      tester,
      invert: ValueNotifier(true),
    );
    expect(scrolls, isNotEmpty);
    expect(scrolls.every((m) => (m['dy'] as num) < 0), isTrue);
  });

  group('scroll feel', () {
    Future<List<Map<String, dynamic>>> pumpPad(WidgetTester tester) async {
      final sent = <Map<String, dynamic>>[];
      await tester.pumpWidget(
        harness(
          Scaffold(
            body: Trackpad(
              onMessage:
                  (m) =>
                      sent.add(jsonDecode(m.toJson()) as Map<String, dynamic>),
            ),
          ),
        ),
      );
      return sent;
    }

    double totalDy(List<Map<String, dynamic>> sent) => sent
        .where((m) => m['type'] == 'scroll')
        .fold(0.0, (a, m) => a + (m['dy'] as num).toDouble());

    testWidgets('fast two-finger moves lose no distance (1:1 with fingers)', (
      tester,
    ) async {
      final sent = await pumpPad(tester);
      final a = await tester.startGesture(const Offset(100, 100), pointer: 1);
      final b = await tester.startGesture(const Offset(160, 100), pointer: 2);
      // 20 moves of 5pt per finger with no time between them: all but the
      // first fall inside the send interval and must be carried over.
      for (var i = 0; i < 20; i++) {
        await a.moveBy(const Offset(0, 5));
        await b.moveBy(const Offset(0, 5));
      }
      await a.up();
      await b.up();
      await tester.pump(const Duration(seconds: 3));
      expect(totalDy(sent), closeTo(100, 1));
    });

    testWidgets('a quick flick keeps scrolling after the lift, then stops', (
      tester,
    ) async {
      final sent = await pumpPad(tester);
      var t = Duration.zero;
      final a = await tester.startGesture(const Offset(100, 100), pointer: 1);
      final b = await tester.startGesture(const Offset(160, 100), pointer: 2);
      for (var i = 0; i < 6; i++) {
        t += const Duration(milliseconds: 16);
        await a.moveBy(const Offset(0, 20), timeStamp: t);
        await b.moveBy(const Offset(0, 20), timeStamp: t);
      }
      await a.up(timeStamp: t);
      await b.up(timeStamp: t);
      final atLift = totalDy(sent);
      expect(atLift, closeTo(120, 1));
      await tester.pump(const Duration(milliseconds: 300));
      final mid = totalDy(sent);
      expect(mid, greaterThan(atLift + 50), reason: 'momentum after lift');
      await tester.pump(const Duration(seconds: 5));
      final end = totalDy(sent);
      await tester.pump(const Duration(seconds: 1));
      expect(totalDy(sent), end, reason: 'the fling has stopped');
    });

    testWidgets('touching again stops the fling', (tester) async {
      final sent = await pumpPad(tester);
      var t = Duration.zero;
      final a = await tester.startGesture(const Offset(100, 100), pointer: 1);
      final b = await tester.startGesture(const Offset(160, 100), pointer: 2);
      for (var i = 0; i < 6; i++) {
        t += const Duration(milliseconds: 16);
        await a.moveBy(const Offset(0, 20), timeStamp: t);
        await b.moveBy(const Offset(0, 20), timeStamp: t);
      }
      await a.up(timeStamp: t);
      await b.up(timeStamp: t);
      await tester.pump(const Duration(milliseconds: 100));
      final c = await tester.startGesture(const Offset(120, 120), pointer: 3);
      final caught = totalDy(sent);
      await tester.pump(const Duration(seconds: 2));
      expect(totalDy(sent), caught);
      await c.up();
      await tester.pump(const Duration(milliseconds: 500));
    });
  });
}
