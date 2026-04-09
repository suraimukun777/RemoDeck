import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/widgets/media_panel.dart';

void main() {
  testWidgets('MediaPanel renders controls', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: MediaPanel(onMessage: (_) {})),
    ));
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.skip_previous), findsOneWidget);
    expect(find.byIcon(Icons.skip_next), findsOneWidget);
  });

  testWidgets('Play button sends message', (tester) async {
    String? lastMessage;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: MediaPanel(onMessage: (msg) => lastMessage = msg)),
    ));
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(lastMessage, isNotNull);
    expect(lastMessage!, contains('play_pause'));
  });
}
