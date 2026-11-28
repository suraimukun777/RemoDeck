import 'package:flutter/foundation.dart';

/// Defers the 15-minute ad gate until the finger lifts from the trackpad.
class UsageGate {
  UsageGate({
    required this.touching,
    required this.isPro,
    required this.show,
  });

  final ValueListenable<bool> touching;
  final bool Function() isPro;
  final VoidCallback show;
  bool _waiting = false;

  /// Called when the usage timer expires (or the gate must reappear).
  void maybeShowUsageGate() {
    if (isPro()) return;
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
    if (!isPro()) show();
  }

  void dispose() {
    touching.removeListener(_onTouchChanged);
    _waiting = false;
  }
}
