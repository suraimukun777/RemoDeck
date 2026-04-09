import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/widgets/trackpad.dart';

void main() {
  testWidgets('Trackpad renders with click buttons', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Trackpad(onMessage: (_) {})),
    ));
    expect(find.byType(Trackpad), findsOneWidget);
    expect(find.byKey(const Key('btn_left_click')), findsOneWidget);
    expect(find.byKey(const Key('btn_right_click')), findsOneWidget);
  });

  testWidgets('Left click button sends message', (tester) async {
    String? lastMessage;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Trackpad(onMessage: (msg) => lastMessage = msg)),
    ));
    await tester.tap(find.byKey(const Key('btn_left_click')));
    await tester.pump();
    expect(lastMessage, isNotNull);
    expect(lastMessage!, contains('mouse_click'));
    expect(lastMessage!, contains('left'));
  });
}
