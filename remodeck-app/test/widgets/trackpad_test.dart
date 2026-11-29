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
}
