import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/screens/strings_tmp.dart';

/// Mac modifier / special keys shown above the iPhone keyboard.
///
/// Modifiers (`cmd`, `opt`, `ctrl`, `shift`) are one-shot toggles whose state
/// is owned by the parent ([armed]); other keys are sent via [onKey].
class KeyAccessoryBar extends StatelessWidget {
  const KeyAccessoryBar({
    super.key,
    required this.armed,
    required this.onModifier,
    required this.onKey,
  });

  /// Canonical modifier order, also the order they are sent in `key_combo`.
  static const modifiers = ['cmd', 'opt', 'ctrl', 'shift'];
  static const keys = [
    'esc', 'tab', 'cmd', 'opt', 'ctrl', 'shift',
    'left', 'up', 'down', 'right', 'backspace',
  ];

  final Set<String> armed;
  final ValueChanged<String> onModifier;
  final ValueChanged<String> onKey;

  static const _surface = Color(0xFF1A1D27);
  static const _border = Color(0xFF2A2E3B);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            for (final k in keys) ...[
              _key(k),
              if (k != keys.last) const SizedBox(width: 4),
            ],
          ],
        ),
      ),
    );
  }

  Widget _key(String name) {
    final isMod = modifiers.contains(name);
    final on = isMod && armed.contains(name);
    final label = kAccessoryKeyLabels[name]!;
    return Semantics(
      key: Key('acc_${name}_sem'),
      button: true,
      toggled: isMod ? on : null,
      label: name,
      child: Material(
        color: on ? _primary : _surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: on ? _primary : _border),
        ),
        child: InkWell(
          key: Key('acc_$name'),
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            HapticFeedback.selectionClick();
            isMod ? onModifier(name) : onKey(name);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 40, minHeight: 36),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    color: on ? Colors.white : _text,
                    fontSize: 15,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
