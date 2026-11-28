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

  testWidgets('onTapOverride replaces the click for a plain tap', (t) async {
    final sent = <RemoDeckMessage>[];
    var overrides = 0;
    await t.pumpWidget(harness(Scaffold(
      body: Trackpad(onMessage: sent.add, onTapOverride: () => overrides++),
    )));
    await t.tapAt(const Offset(150, 200));
    await t.pump(const Duration(milliseconds: 500));
    expect(overrides, 1);
    expect(sent.where((m) => m.type == 'mouse_click'), isEmpty);
    // L/R buttons still click.
    await t.tap(find.byKey(const Key('btn_left_click')));
    await t.pump();
    expect(sent.where((m) => m.type == 'mouse_click'), hasLength(1));
  });

  testWidgets('without onTapOverride a tap clicks', (t) async {
    final sent = <RemoDeckMessage>[];
    await t.pumpWidget(harness(Scaffold(body: Trackpad(onMessage: sent.add))));
    await t.tapAt(const Offset(150, 200));
    await t.pump(const Duration(milliseconds: 500));
    expect(sent.where((m) => m.type == 'mouse_click'), hasLength(1));
  });
}
