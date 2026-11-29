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

  test('dark matches DESIGN.md', () {
    const d = RemoDeckColors.dark, l = RemoDeckColors.light;
    expect(d.background, const Color(0xFF0F1117));
    expect(d.surface, const Color(0xFF1A1D27));
    expect(d.surfaceHover, const Color(0xFF242836));
    expect(d.border, const Color(0xFF2A2E3B));
    expect(d.primary, const Color(0xFF3B82F6));
    expect(d.primaryDim, const Color(0xFF2563EB));
    expect(d.text, const Color(0xFFE2E8F0));
    expect(d.textMuted, const Color(0xFF8B98AD));
    expect(d.textDim, const Color(0xFF7C8AA0));
    expect(d.primaryFill, const Color(0xFF2563EB));
    expect(d.success, const Color(0xFF22C55E));
    expect(d.warning, const Color(0xFFF59E0B));
    expect(d.error, const Color(0xFFF87171));
    expect(l.background, isNot(d.background));
  });

  group('light palette meets WCAG AA (4.5:1) for normal text', () {
    const l = RemoDeckColors.light;
    final bgs = {'background': l.background, 'surface': l.surface};
    final fgs = {
      'text': l.text,
      'textMuted': l.textMuted,
      'textSecondary': l.textSecondary,
      'textDim': l.textDim,
      'primary': l.primary,
      'primaryDim': l.primaryDim,
      'error': l.error,
      'warning': l.warning,
      'success': l.success,
    };
    for (final f in fgs.entries) {
      for (final b in bgs.entries) {
        test('${f.key} on ${b.key}', () {
          expect(contrast(f.value, b.value), greaterThanOrEqualTo(4.5));
        });
      }
    }
    for (final fill
        in {
          'primary': l.primary,
          'primaryDim': l.primaryDim,
          'errorFill': l.errorFill,
        }.entries) {
      test('onPrimary on ${fill.key}', () {
        expect(contrast(l.onPrimary, fill.value), greaterThanOrEqualTo(4.5));
      });
    }
  });

  group('dark palette meets WCAG AA (4.5:1) for normal text', () {
    const d = RemoDeckColors.dark;
    final bgs = {'background': d.background, 'surface': d.surface};
    final fgs = {
      'text': d.text,
      'textMuted': d.textMuted,
      'textSecondary': d.textSecondary,
      'textDim': d.textDim,
      'primary': d.primary,
      'error': d.error,
      'warning': d.warning,
      'success': d.success,
    };
    for (final f in fgs.entries) {
      for (final b in bgs.entries) {
        test('${f.key} on ${b.key}', () {
          expect(contrast(f.value, b.value), greaterThanOrEqualTo(4.5));
        });
      }
    }
    for (final fill
        in {'primaryFill': d.primaryFill, 'errorFill': d.errorFill}.entries) {
      test('onPrimary on ${fill.key}', () {
        expect(contrast(d.onPrimary, fill.value), greaterThanOrEqualTo(4.5));
      });
    }
  });

  test('light primaryFill keeps white text >= 4.5:1', () {
    const l = RemoDeckColors.light;
    expect(contrast(l.onPrimary, l.primaryFill), greaterThanOrEqualTo(4.5));
  });

  for (final b in Brightness.values) {
    test('filled buttons use primaryFill ($b)', () {
      final theme = buildTheme(b);
      final c = theme.extension<RemoDeckColors>()!;
      final bg = theme.filledButtonTheme.style!.backgroundColor!.resolve({});
      expect(bg, c.primaryFill);
      final ebg = theme.elevatedButtonTheme.style!.backgroundColor!.resolve({});
      expect(ebg, c.primaryFill);
    });
  }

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
