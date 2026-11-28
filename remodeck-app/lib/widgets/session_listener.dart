import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/strings_tmp.dart';
import '../services/remote_session.dart';

/// Shows session-level feedback regardless of the current screen: failure
/// reasons (SnackBar) and the takeover dialog when another device is using
/// the Mac. Place it inside the app's Navigator (e.g. as the home route).
class SessionListener extends StatefulWidget {
  const SessionListener({
    super.key,
    required this.session,
    required this.child,
  });

  final RemoteSession session;
  final Widget child;

  @override
  State<SessionListener> createState() => _SessionListenerState();
}

class _SessionListenerState extends State<SessionListener> {
  StreamSubscription<SessionStatus>? _sub;
  late SessionStatus _prev;
  BuildContext? _dialogContext;

  @override
  void initState() {
    super.initState();
    _prev = widget.session.current;
    _sub = widget.session.status.listen(_onStatus);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _onStatus(SessionStatus s) {
    final prev = _prev;
    _prev = s;
    if (!mounted) return;

    final f = s.failure;
    if (f != null &&
        f != prev.failure &&
        (s.state == SessionState.failed || f == SessionFailure.storageFailed)) {
      final m = ScaffoldMessenger.maybeOf(context);
      m?.hideCurrentSnackBar();
      m?.showSnackBar(
        SnackBar(
          content: Text(failureMessage(f)),
          backgroundColor: const Color(0xFFB91C1C),
        ),
      );
    }

    if (s.busyHolder != null && _dialogContext == null) {
      _showBusy(s.busyHolder!);
    } else if (s.busyHolder == null && _dialogContext != null) {
      final c = _dialogContext!;
      _dialogContext = null;
      if (c.mounted) Navigator.of(c).pop(null); // closed by status, no action
    }
  }

  Future<void> _showBusy(String holder) async {
    final answer = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dc) {
        _dialogContext = dc;
        return AlertDialog(
          content: Text(busyMessage(holder)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dc).pop(false),
              child: const Text(kStopSwitch, maxLines: 1, softWrap: false),
            ),
            TextButton(
              onPressed: () => Navigator.of(dc).pop(true),
              child: const Text(kSwitch, maxLines: 1, softWrap: false),
            ),
          ],
        );
      },
    );
    _dialogContext = null;
    if (answer == true) {
      widget.session.takeover();
    } else if (answer == false) {
      widget.session.disconnect();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
