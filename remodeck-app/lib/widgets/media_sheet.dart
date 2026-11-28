import 'package:flutter/material.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/theme.dart';

/// Media sheet — playback controls + volume row.
class MediaSheet extends StatefulWidget {
  final void Function(RemoDeckMessage message) onMessage;

  const MediaSheet({super.key, required this.onMessage});

  @override
  State<MediaSheet> createState() => _MediaSheetState();
}

class _MediaSheetState extends State<MediaSheet> {
  double _volume = 0.5;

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
                onPressed: () => _sendMedia('prev'),
                size: 48,
              ),
              const SizedBox(width: 24),
              _controlButton(
                icon: Icons.play_arrow,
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

          // Volume row
          Row(
            children: [
              IconButton(
                icon: Icon(
                  _volume == 0 ? Icons.volume_off : Icons.volume_mute,
                  color: _c.textMuted,
                  size: 28,
                ),
                onPressed: () {
                  Haptics.light();
                  _sendMedia('mute');
                  setState(() => _volume = 0);
                },
              ),
              IconButton(
                icon: Icon(Icons.remove, color: _c.textMuted, size: 20),
                onPressed: () {
                  Haptics.light();
                  _sendMedia('vol_down');
                  setState(() => _volume = (_volume - 0.05).clamp(0.0, 1.0));
                },
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    activeTrackColor: _c.primary,
                    inactiveTrackColor: _c.border,
                    thumbColor: _c.primary,
                    trackHeight: 4,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 8,
                    ),
                  ),
                  child: Slider(
                    value: _volume,
                    onChanged: (v) {
                      setState(() => _volume = v);
                    },
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.add, color: _c.textMuted, size: 20),
                onPressed: () {
                  Haptics.light();
                  _sendMedia('vol_up');
                  setState(() => _volume = (_volume + 0.05).clamp(0.0, 1.0));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _controlButton({
    required IconData icon,
    required VoidCallback onPressed,
    required double size,
    bool isPrimary = false,
  }) {
    return SizedBox(
      width: size,
      height: size,
      child: IconButton(
        icon: Icon(icon, size: size * 0.6),
        onPressed: () {
          Haptics.medium();
          onPressed();
        },
        color: isPrimary ? _c.primary : _c.text,
        style: IconButton.styleFrom(
          backgroundColor: isPrimary
              ? _c.primary.withValues(alpha: 0.15)
              : _c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(size / 2),
            side: BorderSide(
              color: isPrimary
                  ? _c.primary.withValues(alpha: 0.3)
                  : _c.border,
            ),
          ),
        ),
      ),
    );
  }
}
