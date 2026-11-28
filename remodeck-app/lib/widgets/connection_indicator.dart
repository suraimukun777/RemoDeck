import 'package:flutter/material.dart';
import 'package:remodeck/services/remote_session.dart';

/// Small status dot: green connected, amber connecting/reconnecting, red off.
class ConnectionIndicator extends StatelessWidget {
  final SessionState status;

  const ConnectionIndicator({super.key, required this.status});

  static Color colorFor(SessionState s) => switch (s) {
    SessionState.connected => const Color(0xFF22C55E),
    SessionState.connecting ||
    SessionState.awaitingApproval ||
    SessionState.reconnecting => const Color(0xFFF59E0B),
    SessionState.idle || SessionState.failed => const Color(0xFFEF4444),
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('connection_dot'),
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: colorFor(status), shape: BoxShape.circle),
    );
  }
}
