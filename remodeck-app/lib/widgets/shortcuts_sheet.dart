import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/input/shortcuts.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/screens/strings_tmp.dart';

/// Grid of one-tap shortcuts for the connected Mac's OS.
class ShortcutsSheet extends StatelessWidget {
  const ShortcutsSheet({super.key, required this.os, required this.onMessage});

  final String? os;
  final void Function(RemoDeckMessage message) onMessage;

  @override
  Widget build(BuildContext context) {
    final items = shortcutsFor(os);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.5,
        children: [
          for (final s in items)
            Material(
              color: const Color(0xFF1A1D27),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                key: Key('shortcut_${s.labelKey}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  HapticFeedback.lightImpact();
                  onMessage(
                    s.keys.length == 1
                        ? RemoDeckMessage.keyPress(s.keys.first)
                        : RemoDeckMessage.keyCombo(s.keys),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(s.icon, color: const Color(0xFF3B82F6), size: 22),
                      const SizedBox(height: 4),
                      Text(
                        kShortcutLabels[s.labelKey]!,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFE2E8F0),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
