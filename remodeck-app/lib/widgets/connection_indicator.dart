import 'package:flutter/material.dart';
import 'package:remodeck/services/remote_session.dart';

/// Pill-shaped badge showing the current connection status.
class ConnectionIndicator extends StatelessWidget {
  final SessionState status;
  final VoidCallback? onTap;

  const ConnectionIndicator({super.key, required this.status, this.onTap});

  @override
  Widget build(BuildContext context) {
    final config = _configFor(status);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: config.color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (config.showSpinner) ...[
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(config.color),
                ),
              ),
              const SizedBox(width: 6),
            ] else ...[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: config.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              config.label,
              style: TextStyle(
                color: config.color,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  _StatusConfig _configFor(SessionState status) {
    switch (status) {
      case SessionState.connected:
        return _StatusConfig(
          color: const Color(0xFF22C55E),
          label: 'Connected',
          showSpinner: false,
        );
      case SessionState.connecting:
      case SessionState.awaitingApproval:
        return _StatusConfig(
          color: const Color(0xFFF59E0B),
          label: 'Connecting',
          showSpinner: true,
        );
      case SessionState.reconnecting:
        return _StatusConfig(
          color: const Color(0xFFF59E0B),
          label: 'Reconnecting',
          showSpinner: true,
        );
      case SessionState.idle:
      case SessionState.failed:
        return _StatusConfig(
          color: const Color(0xFFEF4444),
          label: 'Disconnected',
          showSpinner: false,
        );
    }
  }
}

class _StatusConfig {
  final Color color;
  final String label;
  final bool showSpinner;

  const _StatusConfig({
    required this.color,
    required this.label,
    required this.showSpinner,
  });
}
