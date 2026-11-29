import 'package:flutter/material.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:remodeck/theme.dart';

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
  ];

  final Set<String> armed;
  final ValueChanged<String> onModifier;
  final ValueChanged<String> onKey;

  /// Key labels, keyed by PROTOCOL §6.3 key name (symbols; not translated).
  static const labels = <String, String>{
    'esc': 'esc',
    'tab': 'tab',
    'cmd': '⌘',
    'opt': '⌥',
    'ctrl': '⌃',
    'shift': '⇧',
    'left': '←',
    'up': '↑',
    'down': '↓',
    'right': '→',
    'backspace': '⌫',
  };

  @override
  Widget build(BuildContext context) {
    final c = RemoDeckColors.of(context);
    return SizedBox(
      height: 44,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            for (final k in keys) ...[
              _key(c, k),
              if (k != keys.last) const SizedBox(width: 4),
            ],
          ],
        ),
      ),
    );
  }

  Widget _key(RemoDeckColors c, String name) {
    final isMod = modifiers.contains(name);
    final on = isMod && armed.contains(name);
    final label = labels[name]!;
    return Semantics(
      key: Key('acc_${name}_sem'),
      button: true,
      toggled: isMod ? on : null,
      label: name,
      child: Material(
        color: on ? c.primaryFill : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: on ? c.primary : c.border),
        ),
        child: InkWell(
          key: Key('acc_$name'),
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            Haptics.selection();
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
                    color: on ? c.onPrimary : c.text,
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
