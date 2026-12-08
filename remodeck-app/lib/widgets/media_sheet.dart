import 'package:flutter/material.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/theme.dart';

/// Media sheet — playback controls + volume keys.
///
/// Action names must match PROTOCOL.md §6.2; the Mac drops unknown ones.
class MediaSheet extends StatefulWidget {
  final void Function(RemoDeckMessage message) onMessage;

  const MediaSheet({super.key, required this.onMessage});

  @override
  State<MediaSheet> createState() => _MediaSheetState();
}

class _MediaSheetState extends State<MediaSheet> {
  RemoDeckColors get _c => RemoDeckColors.of(context);

  void _sendMedia(String action) {
    widget.onMessage(RemoDeckMessage.media(action));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Playback controls
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _controlButton(
                icon: Icons.skip_previous,
                onPressed: () => _sendMedia('previous'),
                size: 48,
              ),
              const SizedBox(width: 24),
              // The Mac's playback state can't be read, so this shows both
              // symbols like a keyboard's play/pause key instead of
              // guessing which one applies.
              _controlButton(
                key: const Key('media_play_pause'),
                icon: Icons.play_arrow,
                iconWidget: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.play_arrow, size: 24),
                    Icon(Icons.pause, size: 20),
                  ],
                ),
                onPressed: () => _sendMedia('play_pause'),
                size: 64,
                isPrimary: true,
              ),
              const SizedBox(width: 24),
              _controlButton(
                icon: Icons.skip_next,
                onPressed: () => _sendMedia('next'),
                size: 48,
              ),
            ],
          ),
          const SizedBox(height: 32),

          // Volume row: the Mac's volume can't be read back, so these are
          // plain keys (no slider that would only pretend to show it).
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _volumeButton(Icons.volume_off, 'mute'),
              const SizedBox(width: 24),
              _volumeButton(Icons.remove, 'volume_down'),
              const SizedBox(width: 24),
              _volumeButton(Icons.add, 'volume_up'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _volumeButton(IconData icon, String action) {
    return IconButton(
      icon: Icon(icon, color: _c.textMuted, size: 28),
      onPressed: () {
        Haptics.light();
        _sendMedia(action);
      },
    );
  }

  Widget _controlButton({
    Key? key,
    required IconData icon,
    Widget? iconWidget,
    required VoidCallback onPressed,
    required double size,
    bool isPrimary = false,
  }) {
    return SizedBox(
      key: key,
      width: size,
      height: size,
      child: IconButton(
        icon: iconWidget ?? Icon(icon, size: size * 0.6),
        onPressed: () {
          Haptics.medium();
          onPressed();
        },
        color: isPrimary ? _c.primary : _c.text,
        style: IconButton.styleFrom(
          backgroundColor:
              isPrimary ? _c.primary.withValues(alpha: 0.15) : _c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(size / 2),
            side: BorderSide(
              color: isPrimary ? _c.primary.withValues(alpha: 0.3) : _c.border,
            ),
          ),
        ),
      ),
    );
  }
}
