import 'dart:async';

import 'package:remodeck/services/purchase_service.dart';
import 'package:remodeck/services/remote_session.dart';

/// The free-tier usage countdown (implemented by `AdService`).
abstract class UsageClock {
  /// Fresh full countdown; [running] false arms it paused.
  void startUsageTimer({bool running = true});
  void pauseUsageTimer();
  void resumeUsageTimer();
}

/// Free-tier rules: the 10-minute usage timer counts only while connected
/// and in the foreground, and an upgrade started from the usage gate can never
/// leave the gate bypassed.
class FreeTierController {
  FreeTierController({
    required this.isPro,
    required this.isConnected,
    required this.showGate,
    this.purchase,
    this.purchaseTimeout = const Duration(minutes: 5),
  });

  final bool Function() isPro;
  final bool Function() isConnected;

  /// Shows (or defers) the usage gate.
  final void Function() showGate;
  final PurchaseGateway? purchase;

  /// A gate purchase with no store answer by then shows the gate again.
  final Duration purchaseTimeout;

  /// Null once Pro (or if ads failed to initialize).
  UsageClock? clock;

  bool _timerStarted = false;
  bool _awaiting = false;
  Timer? _timeout;

  /// True while a purchase started from the gate waits for the store.
  bool get awaitingGatePurchase => _awaiting;

  void onSessionState(SessionState s) {
    if (isPro()) return;
    switch (s) {
      case SessionState.connected:
        if (!_timerStarted) {
          _timerStarted = true;
          clock?.startUsageTimer();
        } else {
          clock?.resumeUsageTimer();
        }
      case _:
        clock?.pauseUsageTimer();
    }
  }

  /// Time in the background is not usage.
  void onAppPaused() => clock?.pauseUsageTimer();

  /// Resumes only if still connected; otherwise the next connected status
  /// resumes the timer.
  void onAppResumed() {
    if (isPro() || !isConnected()) return;
    clock?.resumeUsageTimer();
  }

  /// "Upgrade to Pro" from the usage gate.
  Future<void> upgradeFromGate() async {
    final p = purchase;
    if (p == null) return showGate();
    _awaiting = true;
    _timeout?.cancel();
    _timeout = Timer(purchaseTimeout, () => _resolve(showGateAgain: true));
    try {
      await p.buyPro();
    } catch (_) {
      _resolve(showGateAgain: true);
    }
  }

  /// Every store event (from [PurchaseGateway.statusStream]).
  void onPurchaseEvent(PurchaseEvent e) {
    if (!_awaiting) return;
    if (e == PurchaseEvent.activated || isPro()) {
      _resolve(showGateAgain: false);
    } else if (e == PurchaseEvent.pending) {
      // Ask to Buy: let the user keep going for another period; approval
      // arrives later as `activated`.
      _resolve(showGateAgain: false);
      clock?.startUsageTimer(running: isConnected());
    } else {
      _resolve(showGateAgain: true);
    }
  }

  void _resolve({required bool showGateAgain}) {
    if (!_awaiting) return;
    _awaiting = false;
    _timeout?.cancel();
    _timeout = null;
    if (showGateAgain && !isPro()) showGate();
  }

  void dispose() {
    _timeout?.cancel();
    _timeout = null;
    _awaiting = false;
  }
}
