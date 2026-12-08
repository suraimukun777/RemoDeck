import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/widgets/clipboard_sheet.dart';

import '../support/harness.dart';

void main() {
  late int reads;
  late String? clip;

  setUp(() {
    reads = 0;
    clip = 'hello mac';
  });

  Future<List<RemoDeckMessage>> pump(WidgetTester t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          reads++;
          return clip == null ? null : {'text': clip};
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final sent = <RemoDeckMessage>[];
    await t.pumpWidget(
      harness(
        Scaffold(
          body: ClipboardSheet(
            onMessage: sent.add,
            lastReceived: ValueNotifier<String?>(null),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return sent;
  }

  testWidgets('opening the sheet does not read the clipboard', (t) async {
    await pump(t);
    expect(reads, 0);
    expect(find.text('hello mac'), findsNothing);
  });

  testWidgets('send reads the clipboard once and sends it', (t) async {
    final sent = await pump(t);
    await t.tap(find.text(ja.sendToMac));
    await t.pumpAndSettle();
    expect(reads, 1);
    expect(sent.single.type, 'clipboard_sync');
    expect(sent.single.text, 'hello mac');
    expect(
      find.text('hello mac'),
      findsOneWidget,
      reason: 'shows what was sent',
    );
  });

  testWidgets('send with an empty clipboard sends nothing', (t) async {
    clip = null;
    final sent = await pump(t);
    await t.tap(find.text(ja.sendToMac));
    await t.pumpAndSettle();
    expect(reads, 1);
    expect(sent, isEmpty);
    expect(find.text(ja.clipboardEmpty), findsOneWidget);
  });

  testWidgets('too large for one frame: nothing sent, the sheet says so', (
    t,
  ) async {
    clip = 'a' * 70000;
    final sent = await pump(t);
    await t.tap(find.text(ja.sendToMac));
    await t.pumpAndSettle();
    expect(sent, isEmpty);
    expect(find.text(ja.clipboardTooLarge), findsOneWidget);
  });
}
