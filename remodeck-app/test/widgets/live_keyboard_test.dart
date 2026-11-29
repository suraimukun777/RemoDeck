import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/input/live_input_differ.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/widgets/live_keyboard.dart';
import '../support/harness.dart';

const s = LiveInputDiffer.sentinel;
const field = Key('live_input');

void main() {
  late List<Map<String, dynamic>> sent;

  Future<void> pump(WidgetTester t) async {
    sent = [];
    t.view.physicalSize = const Size(375 * 3, 800 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      harness(
        Scaffold(
          body: Column(
            children: [
              const Spacer(),
              LiveKeyboard(
                onMessage:
                    (RemoDeckMessage m) => sent.add(
                      jsonDecode(m.toJson()) as Map<String, dynamic>,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
    await t.pump();
  }

  TextEditingController ctl(WidgetTester t) =>
      t.widget<TextField>(find.byKey(field)).controller!;

  Future<void> type(
    WidgetTester t,
    String text, {
    TextRange composing = TextRange.empty,
  }) async {
    t.testTextInput.updateEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
        composing: composing,
      ),
    );
    await t.pump();
  }

  testWidgets('autofocuses and starts with the sentinel', (t) async {
    await pump(t);
    expect(t.testTextInput.isVisible, isTrue);
    expect(ctl(t).text, s);
  });

  testWidgets('typing sends text_input immediately and resets', (t) async {
    await pump(t);
    await type(t, '${s}a');
    expect(sent, [
      {'type': 'text_input', 'text': 'a'},
    ]);
    expect(ctl(t).value.text, s);
  });

  testWidgets('composition is sent once on commit', (t) async {
    await pump(t);
    await type(t, '$sにほん', composing: const TextRange(start: 1, end: 4));
    await type(t, '$s日本', composing: const TextRange(start: 1, end: 3));
    await type(t, '$s二本', composing: const TextRange(start: 1, end: 3));
    expect(sent, isEmpty);
    await type(t, '$s二本');
    expect(sent, [
      {'type': 'text_input', 'text': '二本'},
    ]);
    expect(ctl(t).value.text, s);
  });

  testWidgets('backspace on sentinel sends key_press backspace', (t) async {
    await pump(t);
    await type(t, '');
    expect(sent, [
      {'type': 'key_press', 'key': 'backspace'},
    ]);
    expect(ctl(t).value.text, s);
  });

  testWidgets('enter sends key_press enter', (t) async {
    await pump(t);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(sent, [
      {'type': 'key_press', 'key': 'enter'},
    ]);
    final f = t.widget<TextField>(find.byKey(field)).focusNode!;
    expect(f.hasFocus, isTrue, reason: 'focus kept after enter');
  });

  testWidgets('cmd then c sends key_combo [cmd, c] and clears modifier', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const Key('acc_cmd')));
    await t.pump();
    expect(sent, isEmpty);
    await type(t, '${s}C'); // iOS may auto-capitalize
    expect(sent, [
      {
        'type': 'key_combo',
        'keys': ['cmd', 'c'],
      },
    ]);
    await type(t, '${s}c');
    expect(sent.last, {'type': 'text_input', 'text': 'c'});
  });

  testWidgets('tapping a modifier twice cancels it', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('acc_cmd')));
    await t.tap(find.byKey(const Key('acc_cmd')));
    await t.pump();
    await type(t, '${s}c');
    expect(sent, [
      {'type': 'text_input', 'text': 'c'},
    ]);
  });

  testWidgets('multiple modifiers combine; armed state is shown', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('acc_cmd')));
    await t.tap(find.byKey(const Key('acc_shift')));
    await t.pump();
    bool armed(String k) =>
        t
            .widget<Semantics>(find.byKey(Key('acc_${k}_sem')))
            .properties
            .toggled!;
    expect(armed('cmd'), isTrue);
    expect(armed('shift'), isTrue);
    expect(armed('opt'), isFalse);
    await type(t, '${s}4');
    expect(sent, [
      {
        'type': 'key_combo',
        'keys': ['cmd', 'shift', '4'],
      },
    ]);
    expect(armed('cmd'), isFalse);
    expect(armed('shift'), isFalse);
  });

  testWidgets('modifier + special key from the bar', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('acc_left')));
    expect(sent.last, {'type': 'key_press', 'key': 'left'});
    await t.tap(find.byKey(const Key('acc_opt')));
    await t.tap(find.byKey(const Key('acc_left')));
    expect(sent.last, {
      'type': 'key_combo',
      'keys': ['opt', 'left'],
    });
    await t.tap(find.byKey(const Key('acc_esc')));
    expect(sent.last, {'type': 'key_press', 'key': 'esc'});
  });

  testWidgets('modifier + backspace / enter from the iPhone keyboard', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const Key('acc_cmd')));
    await type(t, '');
    expect(sent.last, {
      'type': 'key_combo',
      'keys': ['cmd', 'backspace'],
    });
    await t.tap(find.byKey(const Key('acc_cmd')));
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    expect(sent.last, {
      'type': 'key_combo',
      'keys': ['cmd', 'enter'],
    });
  });

  testWidgets('shifted ASCII symbol with modifier adds shift', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('acc_cmd')));
    await type(t, '$s?');
    expect(sent.last, {
      'type': 'key_combo',
      'keys': ['cmd', 'shift', '/'],
    });
  });

  testWidgets('cmd then backslash sends key_combo [cmd, \\]', (t) async {
    await pump(t);
    await t.tap(find.byKey(const Key('acc_cmd')));
    await type(t, '$s\\');
    expect(sent.last, {
      'type': 'key_combo',
      'keys': ['cmd', '\\'],
    });
    await t.tap(find.byKey(const Key('acc_cmd')));
    await type(t, '$s|');
    expect(sent.last, {
      'type': 'key_combo',
      'keys': ['cmd', 'shift', '\\'],
    });
  });

  testWidgets('field uses done action (no newline insertion)', (t) async {
    await pump(t);
    final tf = t.widget<TextField>(find.byKey(field));
    expect(tf.textInputAction, TextInputAction.done);
    expect(tf.maxLines, 1);
  });

  testWidgets('hint is hidden while composing', (t) async {
    await pump(t);
    expect(find.byKey(const Key('live_hint')), findsOneWidget);
    await type(t, '$sあ', composing: const TextRange(start: 1, end: 2));
    expect(find.byKey(const Key('live_hint')), findsNothing);
    await type(t, '$sあ');
    expect(find.byKey(const Key('live_hint')), findsOneWidget);
  });

  testWidgets('non-ASCII with modifier is sent as text and clears modifier', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const Key('acc_ctrl')));
    await type(t, '$sあ');
    expect(sent.last, {'type': 'text_input', 'text': 'あ'});
    await type(t, '${s}a');
    expect(sent.last, {'type': 'text_input', 'text': 'a'});
  });

  testWidgets('large paste is split into several text_input', (t) async {
    await pump(t);
    final big = 'あ' * 9000;
    await type(t, '$s$big');
    expect(sent.length, 3);
    expect(sent.every((m) => m['type'] == 'text_input'), isTrue);
    expect(sent.map((m) => m['text']).join(), big);
    for (final m in sent) {
      expect(
        (m['text'] as String).length,
        lessThanOrEqualTo(LiveInputDiffer.maxChunkUnits),
      );
    }
  });

  testWidgets('accessory bar fits 375pt with single-line keys', (t) async {
    await pump(t);
    for (final k in [
      'esc',
      'tab',
      'cmd',
      'opt',
      'ctrl',
      'shift',
      'left',
      'up',
      'down',
      'right',
      'backspace',
    ]) {
      expect(find.byKey(Key('acc_$k')), findsOneWidget);
    }
    expect(t.takeException(), isNull);
  });
}
