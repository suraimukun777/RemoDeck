import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remodeck/models/message.dart';

/// Media panel — playback controls + volume row.
class MediaPanel extends StatefulWidget {
  final void Function(String jsonMessage) onMessage;

  const MediaPanel({super.key, required this.onMessage});

  @override
  State<MediaPanel> createState() => _MediaPanelState();
}

class _MediaPanelState extends State<MediaPanel> {
  double _volume = 0.5;

  // Design tokens
  static const _surface = Color(0xFF1A1D27);
  static const _primary = Color(0xFF3B82F6);
  static const _text = Color(0xFFE2E8F0);
  static const _textMuted = Color(0xFF64748B);
  static const _border = Color(0xFF2A2E3B);

  void _sendMedia(String action) {
    widget.onMessage(RemoDeckMessage.media(action).toJson());
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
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
          const SizedBox(height: 48),

          // Volume row
          Row(
            children: [
              IconButton(
                icon: Icon(
                  _volume == 0 ? Icons.volume_off : Icons.volume_mute,
                  color: _textMuted,
                  size: 28,
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _sendMedia('mute');
                  setState(() => _volume = 0);
                },
              ),
              IconButton(
                icon: Icon(Icons.remove, color: _textMuted, size: 20),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  _sendMedia('vol_down');
                  setState(() => _volume = (_volume - 0.05).clamp(0.0, 1.0));
                },
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderThemeData(
                    activeTrackColor: _primary,
                    inactiveTrackColor: _border,
                    thumbColor: _primary,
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
                icon: Icon(Icons.add, color: _textMuted, size: 20),
                onPressed: () {
                  HapticFeedback.lightImpact();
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
          HapticFeedback.mediumImpact();
          onPressed();
        },
        color: isPrimary ? _primary : _text,
        style: IconButton.styleFrom(
          backgroundColor: isPrimary
              ? _primary.withValues(alpha: 0.15)
              : _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(size / 2),
            side: BorderSide(
              color: isPrimary
                  ? _primary.withValues(alpha: 0.3)
                  : _border,
            ),
          ),
        ),
      ),
    );
  }
}
