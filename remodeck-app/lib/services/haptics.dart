import 'package:flutter/services.dart';

/// Haptic feedback gated by the user's haptics setting.
///
/// [SettingsStore] keeps [enabled] in sync with the stored preference.
class Haptics {
  Haptics._();

  static bool enabled = true;

  static void light() {
    if (enabled) HapticFeedback.lightImpact();
  }

  static void medium() {
    if (enabled) HapticFeedback.mediumImpact();
  }

  static void selection() {
    if (enabled) HapticFeedback.selectionClick();
  }
}
