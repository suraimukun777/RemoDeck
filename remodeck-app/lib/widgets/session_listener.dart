import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/messages.dart';
import '../theme.dart';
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
  bool _busyShowing = false; // set synchronously: one dialog at a time
  bool _busyCancelled = false; // busy ended before the dialog was built
  bool _bannerShown = false;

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

    final l = AppLocalizations.of(context);
    final f = s.failure;
    if (f != null &&
        f != prev.failure &&
        (s.state == SessionState.failed || f == SessionFailure.storageFailed)) {
      final m = ScaffoldMessenger.maybeOf(context);
      m?.hideCurrentSnackBar();
      m?.showSnackBar(
        SnackBar(
          content: Text(failureMessage(l, f)),
          backgroundColor: RemoDeckColors.of(context).errorFill,
        ),
      );
    }

    // A different Mac answering at the pinned address: non-blocking banner
    // (the final-failure SnackBar does not cover the reconnecting case).
    final m = ScaffoldMessenger.maybeOf(context);
    if (s.failure == SessionFailure.macIdentityChanged &&
        s.state != SessionState.failed &&
        !_bannerShown) {
      _bannerShown = true;
      m?.showMaterialBanner(
        MaterialBanner(
          content: Text(
            failureMessage(l, SessionFailure.macIdentityChanged),
          ),
          actions: [
            TextButton(
              onPressed: () => m.hideCurrentMaterialBanner(),
              child: Text(l.close, maxLines: 1, softWrap: false),
            ),
          ],
        ),
      );
    } else if (_bannerShown &&
        (s.state == SessionState.connected || s.state == SessionState.idle)) {
      _bannerShown = false;
      m?.hideCurrentMaterialBanner();
    }

    if (s.busyHolder != null && !_busyShowing) {
      _busyShowing = true;
      _showBusy(s.busyHolder!);
    } else if (s.busyHolder == null && _busyShowing) {
      final c = _dialogContext;
      _dialogContext = null;
      if (c != null && c.mounted) {
        Navigator.of(c).pop(null);
      } else {
        _busyCancelled = true;
      }
    }
  }

  Future<void> _showBusy(String holder) async {
    final answer = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dc) {
        _dialogContext = dc;
        if (_busyCancelled) {
          _busyCancelled = false;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (dc.mounted) Navigator.of(dc).pop(null);
          });
        }
        final l = AppLocalizations.of(dc);
        return AlertDialog(
          content: Text(l.busyMessage(holder), key: const Key('busy_body')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dc).pop(false),
              child: Text(l.stopSwitch, maxLines: 1, softWrap: false),
            ),
            TextButton(
              onPressed: () => Navigator.of(dc).pop(true),
              child: Text(l.switchDevice, maxLines: 1, softWrap: false),
            ),
          ],
        );
      },
    );
    _dialogContext = null;
    _busyShowing = false;
    _busyCancelled = false;
    if (answer == true) {
      widget.session.takeover();
    } else if (answer == false) {
      widget.session.disconnect();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
