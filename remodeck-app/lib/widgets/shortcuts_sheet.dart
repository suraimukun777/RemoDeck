import 'package:flutter/material.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:remodeck/input/shortcuts.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/theme.dart';

/// Grid of one-tap shortcuts for the connected Mac's OS (as a sheet body).
class ShortcutsSheet extends StatelessWidget {
  const ShortcutsSheet({super.key, required this.os, required this.onMessage});

  final String? os;
  final void Function(RemoDeckMessage message) onMessage;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ShortcutsGrid(os: os, onMessage: onMessage),
    );
  }
}

/// Non-modal panel shown inline under the trackpad: drag handle + close
/// button, then the scrollable [ShortcutsGrid]. Height is capped by the
/// caller (the grid scrolls inside).
class ShortcutsPanel extends StatelessWidget {
  const ShortcutsPanel({
    super.key,
    required this.os,
    required this.onMessage,
    required this.onClose,
    required this.maxHeight,
  });

  final String? os;
  final void Function(RemoDeckMessage message) onMessage;
  final VoidCallback onClose;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final c = RemoDeckColors.of(context);
    final l = AppLocalizations.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // Swipe down on the handle to dismiss.
                  onVerticalDragEnd: (d) {
                    if ((d.primaryVelocity ?? 0) > 200) onClose();
                  },
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.textMuted.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    key: const Key('shortcuts_close'),
                    tooltip: l.closeShortcuts,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 44,
                      height: 36,
                    ),
                    icon: Icon(Icons.keyboard_arrow_down, color: c.textMuted),
                    onPressed: onClose,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: ShortcutsGrid(os: os, onMessage: onMessage),
            ),
          ),
        ],
      ),
    );
  }
}

/// The shortcut tiles themselves, shared by the sheet and the inline panel.
class ShortcutsGrid extends StatelessWidget {
  const ShortcutsGrid({super.key, required this.os, required this.onMessage});

  final String? os;
  final void Function(RemoDeckMessage message) onMessage;

  @override
  Widget build(BuildContext context) {
    final items = shortcutsFor(os);
    final l = AppLocalizations.of(context);
    final c = RemoDeckColors.of(context);
    return GridView.count(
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
                      style: TextStyle(color: c.text, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
