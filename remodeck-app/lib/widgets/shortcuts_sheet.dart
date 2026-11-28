import 'package:flutter/material.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:remodeck/input/shortcuts.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/theme.dart';

/// Grid of one-tap shortcuts for the connected Mac's OS.
class ShortcutsSheet extends StatelessWidget {
  const ShortcutsSheet({super.key, required this.os, required this.onMessage});

  final String? os;
  final void Function(RemoDeckMessage message) onMessage;

  @override
  Widget build(BuildContext context) {
    final items = shortcutsFor(os);
    final l = AppLocalizations.of(context);
    final c = RemoDeckColors.of(context);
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
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: c.border),
              ),
              child: InkWell(
                key: Key('shortcut_${s.labelKey}'),
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  Haptics.light();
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
                      Icon(s.icon, color: c.primary, size: 22),
                      const SizedBox(height: 4),
                      Text(
                        shortcutLabel(l, s.labelKey),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.text,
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
