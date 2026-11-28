import 'package:flutter/material.dart';
import 'package:remodeck/l10n/messages.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/theme.dart';

/// Small status dot: green connected, amber connecting/reconnecting, red off.
class ConnectionIndicator extends StatelessWidget {
  final SessionState status;

  const ConnectionIndicator({super.key, required this.status});

  static Color colorFor(
    SessionState s, [
    RemoDeckColors c = RemoDeckColors.dark,
  ]) => switch (s) {
    SessionState.connected => c.success,
    SessionState.connecting ||
    SessionState.awaitingApproval ||
    SessionState.reconnecting => c.warning,
    SessionState.idle || SessionState.failed => c.error,
  };

  static String labelFor(SessionState s, AppLocalizations l) => switch (s) {
    SessionState.connected => l.connectionConnected,
    SessionState.connecting ||
    SessionState.awaitingApproval ||
    SessionState.reconnecting => l.connectionConnecting,
    SessionState.idle || SessionState.failed => l.connectionDisconnected,
  };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: const Key('connection_dot_sem'),
      label: labelFor(status, AppLocalizations.of(context)),
      excludeSemantics: true,
      child: Container(
        key: const Key('connection_dot'),
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: colorFor(status, RemoDeckColors.of(context)),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
