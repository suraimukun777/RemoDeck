import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/widgets/shortcut_grid.dart';

/// Keyboard panel — text input, special keys, modifier keys, and shortcut grid.
class KeyboardPanel extends StatefulWidget {
  final void Function(String jsonMessage) onMessage;
  final bool isPro;

  const KeyboardPanel({
    super.key,
    required this.onMessage,
    required this.isPro,
  });

  @override
  State<KeyboardPanel> createState() => _KeyboardPanelState();
}

class _KeyboardPanelState extends State<KeyboardPanel> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();

  // Design tokens
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);
  static const _border = Color(0xFF2A2E3B);

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _sendText() {
    final text = _controller.text;
    if (text.isEmpty) return;
    widget.onMessage(RemoDeckMessage.textInput(text).toJson());
    _controller.clear();
  }

  void _sendKey(String key) {
    widget.onMessage(RemoDeckMessage.keyPress(key).toJson());
  }

  void _dismissKeyboard() {
    _focusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _dismissKeyboard,
      behavior: HitTestBehavior.translucent,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Text input
            TextField(
              controller: _controller,
              focusNode: _focusNode,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _sendText(),
              style: const TextStyle(color: _text),
              decoration: InputDecoration(
                hintText: 'Type text...',
                hintStyle: TextStyle(color: _textMuted),
                filled: true,
                fillColor: _surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: _border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: _border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: _primary),
                ),
                suffixIcon: IconButton(
                  icon: Icon(Icons.send, color: _primary),
                  onPressed: _sendText,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Special keys row
            _sectionLabel('Special Keys'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final key in ['Enter', 'Tab', 'Esc', 'Backspace', 'Delete', 'Space'])
                  _specialKeyButton(key),
              ],
            ),
            const SizedBox(height: 16),

            // Arrow keys
            _sectionLabel('Arrow Keys'),
            const SizedBox(height: 8),
            _buildArrowKeys(),
            const SizedBox(height: 16),

            // Modifier keys row
            _sectionLabel('Modifiers'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final key in ['Ctrl', 'Alt', 'Shift', 'Cmd'])
                  _modifierKeyButton(key),
              ],
            ),
            const SizedBox(height: 16),

            // Shortcuts
            _sectionLabel('Shortcuts'),
            const SizedBox(height: 8),
            ShortcutGrid(
              onMessage: widget.onMessage,
              isPro: widget.isPro,
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        color: _textMuted,
        fontSize: 11,
        letterSpacing: 2,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _specialKeyButton(String label) {
    return SizedBox(
      height: 40,
      child: ElevatedButton(
        onPressed: () {
          HapticFeedback.lightImpact();
          _sendKey(label.toLowerCase());
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: _surface,
          foregroundColor: _text,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(color: _border),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          elevation: 0,
        ),
        child: Text(label, style: const TextStyle(fontSize: 13)),
      ),
    );
  }

  Widget _buildArrowKeys() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Column(
          children: [
            const SizedBox(height: 44),
            _arrowButton(Icons.arrow_left, 'left'),
          ],
        ),
        const SizedBox(width: 4),
        Column(
          children: [
            _arrowButton(Icons.arrow_drop_up, 'up'),
            const SizedBox(height: 4),
            _arrowButton(Icons.arrow_drop_down, 'down'),
          ],
        ),
        const SizedBox(width: 4),
        Column(
          children: [
            const SizedBox(height: 44),
            _arrowButton(Icons.arrow_right, 'right'),
          ],
        ),
      ],
    );
  }

  Widget _arrowButton(IconData icon, String key) {
    return SizedBox(
      width: 56,
      height: 40,
      child: ElevatedButton(
        onPressed: () {
          HapticFeedback.lightImpact();
          _sendKey(key);
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: _surface,
          foregroundColor: _text,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(color: _border),
          ),
          padding: EdgeInsets.zero,
          elevation: 0,
        ),
        child: Icon(icon, size: 24),
      ),
    );
  }

  Widget _modifierKeyButton(String label) {
    return SizedBox(
      height: 40,
      child: OutlinedButton(
        onPressed: () {
          HapticFeedback.lightImpact();
          _sendKey(label.toLowerCase());
        },
        style: OutlinedButton.styleFrom(
          foregroundColor: _primary,
          side: BorderSide(color: _primary),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Text(label, style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}
