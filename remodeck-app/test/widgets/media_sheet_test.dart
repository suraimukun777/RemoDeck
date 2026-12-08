import 'dart:convert';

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

  testWidgets(
    'every button sends an action the Mac accepts (PROTOCOL.md 6.2)',
    (tester) async {
      final sent = <String>[];
      await tester.pumpWidget(
        harness(
          Scaffold(
            body: MediaSheet(
              onMessage:
                  (m) => sent.add(jsonDecode(m.toJson())['action'] as String),
            ),
          ),
        ),
      );
      for (final icon in [
        Icons.skip_previous,
        Icons.play_arrow,
        Icons.skip_next,
        Icons.volume_off,
        Icons.remove,
        Icons.add,
      ]) {
        await tester.tap(find.byIcon(icon));
        await tester.pump();
      }
      expect(sent, [
        'previous',
        'play_pause',
        'next',
        'mute',
        'volume_down',
        'volume_up',
      ]);
    },
  );

  testWidgets('no volume slider: the Mac volume cannot be read back', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(Scaffold(body: MediaSheet(onMessage: (_) {}))),
    );
    expect(find.byType(Slider), findsNothing);
  });

  testWidgets('play button shows pause after a press, play after the next', (
    tester,
  ) async {
    final sent = <String>[];
    final playing = ValueNotifier(false);
    await tester.pumpWidget(
      harness(
        Scaffold(
          body: MediaSheet(
            onMessage:
                (m) => sent.add(jsonDecode(m.toJson())['action'] as String),
            playing: playing,
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(playing.value, isTrue);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(sent, ['play_pause', 'play_pause']);
  });

  testWidgets('reopening the sheet keeps the play/pause icon', (tester) async {
    final playing = ValueNotifier(true);
    await tester.pumpWidget(
      harness(Scaffold(body: MediaSheet(onMessage: (_) {}, playing: playing))),
    );
    expect(find.byIcon(Icons.pause), findsOneWidget);
  });
}
