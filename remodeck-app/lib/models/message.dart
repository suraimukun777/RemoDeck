import 'dart:convert';

class RemoDeckMessage {
  final Map<String, dynamic> _data;

  RemoDeckMessage._(this._data);

  factory RemoDeckMessage.mouseMove(double dx, double dy) =>
      RemoDeckMessage._({"type": "mouse_move", "dx": dx, "dy": dy});

  factory RemoDeckMessage.mouseClick(String button) =>
      RemoDeckMessage._({"type": "mouse_click", "button": button});

  factory RemoDeckMessage.mouseDoubleClick(String button) =>
      RemoDeckMessage._({"type": "mouse_double_click", "button": button});

  factory RemoDeckMessage.scroll(double dx, double dy) =>
      RemoDeckMessage._({"type": "scroll", "dx": dx, "dy": dy});

  factory RemoDeckMessage.mouseDown(String button) =>
      RemoDeckMessage._({"type": "mouse_down", "button": button});

  factory RemoDeckMessage.mouseUp(String button) =>
      RemoDeckMessage._({"type": "mouse_up", "button": button});

  factory RemoDeckMessage.keyPress(String key) =>
      RemoDeckMessage._({"type": "key_press", "key": key});

  factory RemoDeckMessage.keyCombo(List<String> keys) =>
      RemoDeckMessage._({"type": "key_combo", "keys": keys});

  factory RemoDeckMessage.media(String action) =>
      RemoDeckMessage._({"type": "media", "action": action});

  factory RemoDeckMessage.textInput(String text) =>
      RemoDeckMessage._({"type": "text_input", "text": text});

  factory RemoDeckMessage.clipboardSync(String text) =>
      RemoDeckMessage._({"type": "clipboard_sync", "text": text});

  factory RemoDeckMessage.auth(String pin) =>
      RemoDeckMessage._({"type": "auth", "pin": pin});

  factory RemoDeckMessage.ping() => RemoDeckMessage._({"type": "ping"});

  String toJson() => jsonEncode(_data);
}

class ServerMessage {
  final String type;
  final String? hostname;
  final String? os;
  final String? error;
  final String? clipboardText;

  ServerMessage._({
    required this.type,
    this.hostname,
    this.os,
    this.error,
    this.clipboardText,
  });

  factory ServerMessage.fromJson(String raw) {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return ServerMessage._(
      type: data["type"] as String,
      hostname: data["hostname"] as String?,
      os: data["os"] as String?,
      error: data["message"] as String?,
      clipboardText: data["text"] as String?,
    );
  }
}
