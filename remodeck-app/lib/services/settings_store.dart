import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsStore {
  static const _keyTheme = 'theme_mode';
  static const _keySensitivity = 'mouse_sensitivity';
  static const _keyHaptics = 'haptics';
  static const _keyInvertScroll = 'invert_scroll';
  static const minSensitivity = 0.5;
  static const maxSensitivity = 3.0;

  final SharedPreferences _prefs;
  final ValueNotifier<ThemeMode> _theme;
  final ValueNotifier<double> _sensitivity;
  final ValueNotifier<bool> _haptics;
  final ValueNotifier<bool> _invertScroll;

  SettingsStore(this._prefs)
    : _theme = ValueNotifier(_readTheme(_prefs)),
      _sensitivity = ValueNotifier(
        (_prefs.getDouble(_keySensitivity) ?? 1.0).clamp(
          minSensitivity,
          maxSensitivity,
        ),
      ),
      _haptics = ValueNotifier(_prefs.getBool(_keyHaptics) ?? true),
      _invertScroll = ValueNotifier(_prefs.getBool(_keyInvertScroll) ?? false) {
    Haptics.enabled = _haptics.value;
  }

  static ThemeMode _readTheme(SharedPreferences p) {
    switch (p.getString(_keyTheme)) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  ValueListenable<ThemeMode> get themeMode => _theme;
  ValueListenable<double> get sensitivity => _sensitivity;
  ValueListenable<bool> get haptics => _haptics;

  /// Off = natural scrolling (content follows the fingers, the Mac default).
  ValueListenable<bool> get invertScroll => _invertScroll;

  Future<void> setThemeMode(ThemeMode mode) {
    _theme.value = mode;
    return _prefs.setString(_keyTheme, mode.name);
  }

  /// Live update for the trackpad while dragging; not persisted.
  void previewSensitivity(double value) {
    _sensitivity.value = value.clamp(minSensitivity, maxSensitivity).toDouble();
  }

  Future<void> setSensitivity(double value) {
    final v = value.clamp(minSensitivity, maxSensitivity).toDouble();
    _sensitivity.value = v;
    return _prefs.setDouble(_keySensitivity, v);
  }

  Future<void> setHaptics(bool on) {
    _haptics.value = on;
    Haptics.enabled = on;
    return _prefs.setBool(_keyHaptics, on);
  }

  Future<void> setInvertScroll(bool on) {
    _invertScroll.value = on;
    return _prefs.setBool(_keyInvertScroll, on);
  }

  void dispose() {
    _theme.dispose();
    _sensitivity.dispose();
    _haptics.dispose();
    _invertScroll.dispose();
  }
}
