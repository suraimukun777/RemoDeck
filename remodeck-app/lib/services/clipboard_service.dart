import 'package:flutter/services.dart';
import 'package:remodeck/models/message.dart';

class ClipboardService {
  String _lastClipboard = '';

  Future<RemoDeckMessage?> checkAndSync() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text != _lastClipboard && text.isNotEmpty) {
      _lastClipboard = text;
      return RemoDeckMessage.clipboardSync(text);
    }
    return null;
  }

  Future<void> receiveFromPC(String text) async {
    _lastClipboard = text;
    await Clipboard.setData(ClipboardData(text: text));
  }
}
