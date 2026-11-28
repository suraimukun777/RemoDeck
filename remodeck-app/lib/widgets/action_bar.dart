import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/screens/strings_tmp.dart';

/// Bottom bar under the trackpad: キーボード / ショートカット / メディア / コピペ.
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
    return Row(
      children: [
        _item(const Key('action_keyboard'), Icons.keyboard, kKeyboard, onKeyboard),
        _item(const Key('action_shortcuts'), Icons.bolt, kShortcuts, onShortcuts),
        _item(const Key('action_media'), Icons.music_note, kMedia, onMedia),
        _item(const Key('action_clipboard'), Icons.content_paste, kClipboard, onClipboard),
      ],
    );
  }

  Widget _item(Key key, IconData icon, String label, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        key: key,
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: const Color(0xFFE2E8F0), size: 24),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
