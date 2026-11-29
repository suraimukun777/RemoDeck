import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/haptics.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('defaults', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SettingsStore(await SharedPreferences.getInstance());
    expect(s.themeMode.value, ThemeMode.system);
    expect(s.sensitivity.value, 1.0);
    expect(s.haptics.value, isTrue);
  });

  test('theme/sensitivity/haptics persist and notify', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final s = SettingsStore(prefs);
    final seen = <Object>[];
    s.themeMode.addListener(() => seen.add(s.themeMode.value));
    s.sensitivity.addListener(() => seen.add(s.sensitivity.value));
    s.haptics.addListener(() => seen.add(s.haptics.value));
    await s.setThemeMode(ThemeMode.dark);
    await s.setSensitivity(2.5);
    await s.setHaptics(false);
    expect(seen, [ThemeMode.dark, 2.5, false]);

    final again = SettingsStore(prefs);
    expect(again.themeMode.value, ThemeMode.dark);
    expect(again.sensitivity.value, 2.5);
    expect(again.haptics.value, isFalse);
  });

  test('sensitivity is clamped to 0.5..3.0', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SettingsStore(await SharedPreferences.getInstance());
    await s.setSensitivity(9);
    expect(s.sensitivity.value, 3.0);
    await s.setSensitivity(0);
    expect(s.sensitivity.value, 0.5);
  });

  test('unknown stored theme falls back to system', () async {
    SharedPreferences.setMockInitialValues({'theme_mode': 'purple'});
    final s = SettingsStore(await SharedPreferences.getInstance());
    expect(s.themeMode.value, ThemeMode.system);
  });

  test('haptics toggle gates HapticFeedback calls', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SettingsStore(await SharedPreferences.getInstance());
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (c) async {
          if (c.method == 'HapticFeedback.vibrate') calls++;
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    Haptics.light();
    Haptics.medium();
    Haptics.selection();
    await Future<void>.delayed(Duration.zero);
    expect(calls, 3);
    await s.setHaptics(false);
    Haptics.light();
    Haptics.medium();
    Haptics.selection();
    await Future<void>.delayed(Duration.zero);
    expect(calls, 3);
    await s.setHaptics(true);
  });

  test('reverse scroll defaults off and persists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final s = SettingsStore(prefs);
    expect(s.invertScroll.value, isFalse);
    await s.setInvertScroll(true);
    expect(SettingsStore(prefs).invertScroll.value, isTrue);
  });
}
