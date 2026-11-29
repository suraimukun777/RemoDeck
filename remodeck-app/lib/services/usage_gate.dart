import 'package:flutter/foundation.dart';

/// Defers the 10-minute ad gate until the finger lifts from the trackpad.
class UsageGate {
  UsageGate({
    required this.touching,
    required this.isPro,
    required this.show,
    this.canShow = _always,
  });

  static bool _always() => true;

  /// False while the control screen is not showing (not connected).
  final bool Function() canShow;

  final ValueListenable<bool> touching;
  final bool Function() isPro;
  final VoidCallback show;
  bool _waiting = false;
  bool _deferred = false;

  /// Call when the control screen is showing again; shows a deferred gate.
  void onBecameShowable() {
    if (!_deferred) return;
    _deferred = false;
    maybeShowUsageGate();
  }

  /// Called when the usage timer expires (or the gate must reappear).
  void maybeShowUsageGate() {
    if (isPro()) return;
    if (!canShow()) {
      _deferred = true;
      return;
    }
    if (touching.value) {
      if (_waiting) return;
      _waiting = true;
      touching.addListener(_onTouchChanged);
      return;
    }
    show();
  }

  void _onTouchChanged() {
    if (touching.value) return;
    touching.removeListener(_onTouchChanged);
    _waiting = false;
    if (isPro()) return;
    if (canShow()) {
      show();
    } else {
      _deferred = true;
    }
  }

  void dispose() {
    touching.removeListener(_onTouchChanged);
    _waiting = false;
    _deferred = false;
  }
}
