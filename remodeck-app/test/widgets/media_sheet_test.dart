import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/widgets/media_sheet.dart';
import '../support/harness.dart';

void main() {
  testWidgets('MediaSheet renders controls', (tester) async {
    await tester.pumpWidget(
      harness(Scaffold(body: MediaSheet(onMessage: (_) {}))),
    );
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.skip_previous), findsOneWidget);
    expect(find.byIcon(Icons.skip_next), findsOneWidget);
  });

  testWidgets('Play button sends message', (tester) async {
    RemoDeckMessage? last;
    await tester.pumpWidget(
      harness(Scaffold(body: MediaSheet(onMessage: (m) => last = m))),
    );
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(last!.toJson(), contains('play_pause'));
  });
}
