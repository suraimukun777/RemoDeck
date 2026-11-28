import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:remodeck/l10n/app_localizations.dart';
import 'package:remodeck/theme.dart';

/// Japanese strings (the template locale; tests default to it).
final ja = lookupAppLocalizations(const Locale('ja'));

/// English strings.
final en = lookupAppLocalizations(const Locale('en'));

/// A MaterialApp configured like the real app (theme + localizations).
Widget harness(
  Widget home, {
  Locale locale = const Locale('ja'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: buildTheme(brightness),
  builder:
      textScale == 1
          ? null
          : (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
  home: home,
);

/// Loads Roboto (bundled with the Flutter SDK) so Latin text is measured with
/// real glyph widths instead of the square test font. CJK glyphs fall back to
/// the square test font, which matches their full-width advance.
Future<void> loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final f in ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold']) {
    final file = File('$dir/$f.ttf');
    if (!file.existsSync()) return;
    final bytes = file.readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}
