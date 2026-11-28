import 'package:flutter/material.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/theme.dart';

/// Bottom bar under the trackpad: keyboard / shortcuts / media / clipboard.
class ActionBar extends StatelessWidget {
  const ActionBar({
    super.key,
    required this.onKeyboard,
    required this.onShortcuts,
    required this.onMedia,
    required this.onClipboard,
  });

  final VoidCallback onKeyboard;
  final VoidCallback onShortcuts;
  final VoidCallback onMedia;
  final VoidCallback onClipboard;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = RemoDeckColors.of(context);
    return Row(
      children: [
        _item(c, const Key('action_keyboard'), Icons.keyboard, l.keyboard, onKeyboard),
        _item(c, const Key('action_shortcuts'), Icons.bolt, l.shortcuts, onShortcuts),
        _item(c, const Key('action_media'), Icons.music_note, l.media, onMedia),
        _item(c, const Key('action_clipboard'), Icons.content_paste, l.clipboard, onClipboard),
      ],
    );
  }

  Widget _item(
    RemoDeckColors c,
    Key key,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return Expanded(
      child: InkWell(
        key: key,
        onTap: () {
          Haptics.light();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: c.text, size: 24),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textSecondary, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
