import 'package:flutter/material.dart';
import 'package:remodeck/models/message.dart';

/// A single keyboard shortcut definition.
class ShortcutItem {
  final String label;
  final List<String> keys;

  const ShortcutItem({required this.label, required this.keys});
}

/// Default shortcut list.
const List<ShortcutItem> defaultShortcuts = [
  ShortcutItem(label: 'Copy', keys: ['ctrl', 'c']),
  ShortcutItem(label: 'Paste', keys: ['ctrl', 'v']),
  ShortcutItem(label: 'Undo', keys: ['ctrl', 'z']),
  ShortcutItem(label: 'Cut', keys: ['ctrl', 'x']),
  ShortcutItem(label: 'Redo', keys: ['ctrl', 'shift', 'z']),
  ShortcutItem(label: 'Save', keys: ['ctrl', 's']),
  ShortcutItem(label: 'Select All', keys: ['ctrl', 'a']),
  ShortcutItem(label: 'Find', keys: ['ctrl', 'f']),
];

/// Grid of shortcut chips. Free users see only the first 3 + a locked chip.
class ShortcutGrid extends StatelessWidget {
  final void Function(String jsonMessage) onMessage;
  final bool isPro;
  final List<ShortcutItem> shortcuts;

  // Design tokens
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);
  static const _border = Color(0xFF2A2E3B);

  const ShortcutGrid({
    super.key,
    required this.onMessage,
    required this.isPro,
    this.shortcuts = defaultShortcuts,
  });

  @override
  Widget build(BuildContext context) {
    final visible = isPro ? shortcuts : shortcuts.take(3).toList();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final shortcut in visible)
          ActionChip(
            key: Key('shortcut_${shortcut.label.toLowerCase().replaceAll(' ', '_')}'),
            label: Text(shortcut.label, style: const TextStyle(color: _text, fontSize: 13)),
            backgroundColor: _surface,
            side: BorderSide(color: _border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
            onPressed: () {
              onMessage(RemoDeckMessage.keyCombo(shortcut.keys).toJson());
            },
          ),
        if (!isPro)
          Chip(
            key: const Key('shortcut_locked'),
            avatar: Icon(Icons.lock, size: 14, color: _textMuted),
            label: Text('Pro', style: TextStyle(color: _textMuted, fontSize: 13)),
            backgroundColor: _surface,
            side: BorderSide(color: _border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
          ),
      ],
    );
  }
}
