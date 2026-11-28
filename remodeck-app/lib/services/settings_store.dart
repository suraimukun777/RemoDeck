import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore {
  static const _keySensitivity = 'mouse_sensitivity';
  static const _keyAcceleration = 'mouse_acceleration';
  static const _keyDarkMode = 'dark_mode';

  final SharedPreferences _prefs;

  SettingsStore(this._prefs)
    : sensitivityListenable = ValueNotifier(
        _prefs.getDouble(_keySensitivity) ?? 1.0,
      );

  /// Live sensitivity for widgets that must react without rebuilding.
  /// (Minimal addition; Task 8 rewrites this store.)
  final ValueNotifier<double> sensitivityListenable;

  double get sensitivity => _prefs.getDouble(_keySensitivity) ?? 1.0;
  bool get acceleration => _prefs.getBool(_keyAcceleration) ?? true;
  bool get darkMode => _prefs.getBool(_keyDarkMode) ?? false;

  Future<void> setSensitivity(double value) {
    sensitivityListenable.value = value;
    return _prefs.setDouble(_keySensitivity, value);
  }
  Future<void> setAcceleration(bool value) =>
      _prefs.setBool(_keyAcceleration, value);
  Future<void> setDarkMode(bool value) =>
      _prefs.setBool(_keyDarkMode, value);
}
