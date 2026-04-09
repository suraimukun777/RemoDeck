import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/widgets/keyboard_panel.dart';

void main() {
  testWidgets('KeyboardPanel renders text field and special keys', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: KeyboardPanel(onMessage: (_) {}, isPro: false)),
    ));
    expect(find.byType(KeyboardPanel), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Enter'), findsOneWidget);
    expect(find.text('Tab'), findsOneWidget);
    expect(find.text('Esc'), findsOneWidget);
  });

  testWidgets('KeyboardPanel sends text input on submit', (tester) async {
    String? lastMessage;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: KeyboardPanel(onMessage: (msg) => lastMessage = msg, isPro: false),
      ),
    ));
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    expect(lastMessage, isNotNull);
    expect(lastMessage!, contains('text_input'));
    expect(lastMessage!, contains('hello'));
  });
}
