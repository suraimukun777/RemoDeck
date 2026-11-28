import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/models/message.dart';

void main() {
  group('RemoDeckMessage', () {
    test('mouseMove creates correct JSON', () {
      final msg = RemoDeckMessage.mouseMove(10.5, -3.2);
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_move');
      expect(json['dx'], 10.5);
      expect(json['dy'], -3.2);
    });

    test('mouseClick creates correct JSON', () {
      final msg = RemoDeckMessage.mouseClick('left');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_click');
      expect(json['button'], 'left');
    });

    test('mouseDoubleClick creates correct JSON', () {
      final msg = RemoDeckMessage.mouseDoubleClick('left');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_double_click');
      expect(json['button'], 'left');
    });

    test('scroll creates correct JSON', () {
      final msg = RemoDeckMessage.scroll(0, -3);
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'scroll');
      expect(json['dx'], 0);
      expect(json['dy'], -3);
    });

    test('mouseDown creates correct JSON', () {
      final msg = RemoDeckMessage.mouseDown('left');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_down');
      expect(json['button'], 'left');
    });

    test('mouseUp creates correct JSON', () {
      final msg = RemoDeckMessage.mouseUp('left');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'mouse_up');
      expect(json['button'], 'left');
    });

    test('keyPress creates correct JSON', () {
      final msg = RemoDeckMessage.keyPress('a');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'key_press');
      expect(json['key'], 'a');
    });

    test('keyCombo creates correct JSON', () {
      final msg = RemoDeckMessage.keyCombo(['ctrl', 'c']);
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'key_combo');
      expect(json['keys'], ['ctrl', 'c']);
    });

    test('media creates correct JSON', () {
      final msg = RemoDeckMessage.media('play_pause');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'media');
      expect(json['action'], 'play_pause');
    });

    test('textInput creates correct JSON', () {
      final msg = RemoDeckMessage.textInput('hello world');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'text_input');
      expect(json['text'], 'hello world');
    });

    test('clipboardSync creates correct JSON', () {
      final msg = RemoDeckMessage.clipboardSync('copied text');
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'clipboard_sync');
      expect(json['text'], 'copied text');
    });

    test('takeover creates correct JSON', () {
      final msg = RemoDeckMessage.takeover();
      expect(jsonDecode(msg.toJson()), {'type': 'takeover'});
      expect(msg.type, 'takeover');
    });

    test('type and text getters', () {
      final msg = RemoDeckMessage.clipboardSync('hi');
      expect(msg.type, 'clipboard_sync');
      expect(msg.text, 'hi');
      expect(RemoDeckMessage.ping().text, isNull);
    });

    test('ping creates correct JSON', () {
      final msg = RemoDeckMessage.ping();
      final json = jsonDecode(msg.toJson());
      expect(json['type'], 'ping');
    });
  });

  group('ServerMessage', () {
    test('parses connected message', () {
      final msg = ServerMessage.fromJson(
        '{"type":"connected","hostname":"MacBook","os":"macos"}',
      );
      expect(msg.type, 'connected');
      expect(msg.hostname, 'MacBook');
      expect(msg.os, 'macos');
    });

    test('parses pong', () {
      final msg = ServerMessage.fromJson('{"type":"pong"}');
      expect(msg.type, 'pong');
    });

    test('parses error', () {
      final msg = ServerMessage.fromJson(
        '{"type":"error","message":"bad pin"}',
      );
      expect(msg.type, 'error');
      expect(msg.error, 'bad pin');
    });

    test('parses clipboard_sync', () {
      final msg = ServerMessage.fromJson(
        '{"type":"clipboard_sync","text":"from pc"}',
      );
      expect(msg.type, 'clipboard_sync');
      expect(msg.clipboardText, 'from pc');
    });
  });
}
