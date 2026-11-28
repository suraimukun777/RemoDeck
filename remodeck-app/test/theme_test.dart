import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/l10n/app_localizations.dart';
import 'package:remodeck/models/message.dart';
import 'package:remodeck/screens/control_screen.dart';
import 'package:remodeck/services/remote_session.dart';
import 'package:remodeck/services/settings_store.dart';
import 'package:remodeck/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session implements RemoteSession {
  @override
  SessionStatus get current => const SessionStatus(
    state: SessionState.connected,
    macName: 'Studio',
    macOs: 'macos',
  );
  @override
  Stream<SessionStatus> get status => const Stream.empty();
  @override
  Stream<String> get clipboardFromMac => const Stream.empty();
  @override
  void send(RemoDeckMessage m) {}
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

double _lum(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  Widget app(ThemeMode mode, void Function(BuildContext) probe) => MaterialApp(
    themeMode: mode,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    home: Builder(
      builder: (c) {
        probe(c);
        return const Scaffold();
      },
    ),
  );

  testWidgets('light and dark themes apply RemoDeckColors', (t) async {
    expect(
      buildTheme(Brightness.dark).extension<RemoDeckColors>(),
      RemoDeckColors.dark,
    );
    expect(
      buildTheme(Brightness.light).extension<RemoDeckColors>(),
      RemoDeckColors.light,
    );

    late RemoDeckColors c;
    late ThemeData theme;
    await t.pumpWidget(
      app(ThemeMode.light, (ctx) {
        c = RemoDeckColors.of(ctx);
        theme = Theme.of(ctx);
      }),
    );
    expect(c, RemoDeckColors.light);
    expect(theme.brightness, Brightness.light);
    expect(theme.scaffoldBackgroundColor, RemoDeckColors.light.background);

    await t.pumpWidget(
      app(ThemeMode.dark, (ctx) {
        c = RemoDeckColors.of(ctx);
        theme = Theme.of(ctx);
      }),
    );
    await t.pumpAndSettle();
    expect(c, RemoDeckColors.dark);
    expect(theme.scaffoldBackgroundColor, const Color(0xFF0F1117));
  });

  test('dark matches DESIGN.md; primary and status colors are shared', () {
    const d = RemoDeckColors.dark, l = RemoDeckColors.light;
    expect(d.background, const Color(0xFF0F1117));
    expect(d.surface, const Color(0xFF1A1D27));
    expect(d.surfaceHover, const Color(0xFF242836));
    expect(d.border, const Color(0xFF2A2E3B));
    expect(d.primary, const Color(0xFF3B82F6));
    expect(d.primaryDim, const Color(0xFF2563EB));
    expect(d.text, const Color(0xFFE2E8F0));
    expect(d.textMuted, const Color(0xFF64748B));
    expect(d.success, const Color(0xFF22C55E));
    expect(d.warning, const Color(0xFFF59E0B));
    expect(d.error, const Color(0xFFEF4444));
    for (final pick in <Color Function(RemoDeckColors)>[
      (c) => c.primary,
      (c) => c.primaryDim,
      (c) => c.success,
      (c) => c.warning,
      (c) => c.error,
    ]) {
      expect(pick(l), pick(d));
    }
    expect(l.background, isNot(d.background));
  });

  test('light text meets WCAG AA (4.5:1) on background and surface', () {
    const l = RemoDeckColors.light;
    for (final fg in [l.text, l.textMuted]) {
      for (final bg in [l.background, l.surface]) {
        expect(
          contrast(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$fg on $bg',
        );
      }
    }
  });

  testWidgets('system mode follows platformBrightness', (t) async {
    late RemoDeckColors c;
    t.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
    await t.pumpWidget(
      app(ThemeMode.system, (ctx) => c = RemoDeckColors.of(ctx)),
    );
    expect(c, RemoDeckColors.light);

    t.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await t.pumpAndSettle();
    expect(c, RemoDeckColors.dark);
  });

  for (final b in Brightness.values) {
    testWidgets('control screen smoke render ($b)', (t) async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsStore(await SharedPreferences.getInstance());
      t.view.physicalSize = const Size(375 * 3, 667 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: buildTheme(b),
          home: ControlScreen(
            session: _Session(),
            settings: settings,
            onOpenSettings: () {},
            trackpadTouching: ValueNotifier(false),
          ),
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      final scaffold = t.widget<Material>(
        find
            .descendant(
              of: find.byType(Scaffold),
              matching: find.byType(Material),
            )
            .first,
      );
      final want =
          b == Brightness.dark
              ? RemoDeckColors.dark.background
              : RemoDeckColors.light.background;
      expect(scaffold.color, want);
      // Text in the top bar uses the palette's text color.
      final name = t.widget<Text>(find.byKey(const Key('mac_name')));
      expect(
        name.style?.color,
        b == Brightness.dark
            ? RemoDeckColors.dark.text
            : RemoDeckColors.light.text,
      );
    });
  }
}
