import 'package:flutter/material.dart';

/// RemoDeck design tokens (see DESIGN.md → Color).
///
/// Dark is the DESIGN.md palette (muted/dim/error raised for AA); light keeps the same cool-slate
/// "Industrial/Premium" direction with darker light-only primary and status
/// shades so every text pair meets WCAG AA (4.5:1).
@immutable
class RemoDeckColors extends ThemeExtension<RemoDeckColors> {
  const RemoDeckColors({
    required this.background,
    required this.surface,
    required this.surfaceHover,
    required this.border,
    required this.primary,
    required this.primaryDim,
    required this.primaryFill,
    required this.text,
    required this.textMuted,
    required this.textSecondary,
    required this.textDim,
    required this.success,
    required this.warning,
    required this.error,
    required this.trackpadTop,
    required this.trackpadBottom,
  });

  final Color background;
  final Color surface;
  final Color surfaceHover;
  final Color border;
  final Color primary;
  final Color primaryDim;

  /// Filled buttons / selected chips carrying [onPrimary] text (>= 4.5:1).
  final Color primaryFill;
  final Color text;
  final Color textMuted;

  /// Small secondary labels (action bar captions).
  final Color textSecondary;

  /// Hint text (still information-carrying: >= 4.5:1 on background and
  /// surface).
  final Color textDim;
  final Color success;
  final Color warning;
  final Color error;

  /// Trackpad surface gradient (top-left → bottom-right).
  final Color trackpadTop;
  final Color trackpadBottom;

  /// Foreground on [primary] fills.
  Color get onPrimary => Colors.white;

  /// Filled error surfaces (SnackBars) with white text (6.5:1).
  Color get errorFill => const Color(0xFFB91C1C);

  /// Subtle glow / tint behind primary elements.
  Color get primaryGlow => primary.withValues(alpha: 0.15);

  static const dark = RemoDeckColors(
    background: Color(0xFF0F1117),
    surface: Color(0xFF1A1D27),
    surfaceHover: Color(0xFF242836),
    border: Color(0xFF2A2E3B),
    primary: Color(0xFF3B82F6),
    primaryDim: Color(0xFF2563EB),
    // #3B82F6 under white text is only 3.68:1; fills use the dim shade.
    primaryFill: Color(0xFF2563EB),
    text: Color(0xFFE2E8F0),
    textMuted: Color(0xFF8B98AD),
    textSecondary: Color(0xFF94A3B8),
    textDim: Color(0xFF7C8AA0),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    error: Color(0xFFF87171),
    trackpadTop: Color(0xFF1E2230),
    trackpadBottom: Color(0xFF1A1D27),
  );

  static const light = RemoDeckColors(
    background: Color(0xFFF3F5F9),
    surface: Color(0xFFFFFFFF),
    surfaceHover: Color(0xFFE8ECF3),
    border: Color(0xFFD4DAE4),
    // Light-only accent/status shades: >= 4.5:1 as text on background and
    // surface, and with white text on top (WCAG AA, see DESIGN.md).
    primary: Color(0xFF2563EB),
    primaryDim: Color(0xFF1D4ED8),
    primaryFill: Color(0xFF2563EB),
    text: Color(0xFF0F172A),
    textMuted: Color(0xFF526075),
    textSecondary: Color(0xFF334155),
    textDim: Color(0xFF5F6B7E),
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    error: Color(0xFFB91C1C),
    trackpadTop: Color(0xFFFFFFFF),
    trackpadBottom: Color(0xFFE9EDF4),
  );

  /// The palette of the current theme (falls back by brightness).
  static RemoDeckColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<RemoDeckColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  RemoDeckColors copyWith({
    Color? background,
    Color? surface,
    Color? surfaceHover,
    Color? border,
    Color? primary,
    Color? primaryDim,
    Color? primaryFill,
    Color? text,
    Color? textMuted,
    Color? textSecondary,
    Color? textDim,
    Color? success,
    Color? warning,
    Color? error,
    Color? trackpadTop,
    Color? trackpadBottom,
  }) => RemoDeckColors(
    background: background ?? this.background,
    surface: surface ?? this.surface,
    surfaceHover: surfaceHover ?? this.surfaceHover,
    border: border ?? this.border,
    primary: primary ?? this.primary,
    primaryDim: primaryDim ?? this.primaryDim,
    primaryFill: primaryFill ?? this.primaryFill,
    text: text ?? this.text,
    textMuted: textMuted ?? this.textMuted,
    textSecondary: textSecondary ?? this.textSecondary,
    textDim: textDim ?? this.textDim,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    error: error ?? this.error,
    trackpadTop: trackpadTop ?? this.trackpadTop,
    trackpadBottom: trackpadBottom ?? this.trackpadBottom,
  );

  @override
  RemoDeckColors lerp(RemoDeckColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return RemoDeckColors(
      background: l(background, other.background),
      surface: l(surface, other.surface),
      surfaceHover: l(surfaceHover, other.surfaceHover),
      border: l(border, other.border),
      primary: l(primary, other.primary),
      primaryDim: l(primaryDim, other.primaryDim),
      primaryFill: l(primaryFill, other.primaryFill),
      text: l(text, other.text),
      textMuted: l(textMuted, other.textMuted),
      textSecondary: l(textSecondary, other.textSecondary),
      textDim: l(textDim, other.textDim),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      error: l(error, other.error),
      trackpadTop: l(trackpadTop, other.trackpadTop),
      trackpadBottom: l(trackpadBottom, other.trackpadBottom),
    );
  }

  List<Color> get _all => [
    background,
    surface,
    surfaceHover,
    border,
    primary,
    primaryDim,
    primaryFill,
    text,
    textMuted,
    textSecondary,
    textDim,
    success,
    warning,
    error,
    trackpadTop,
    trackpadBottom,
  ];

  @override
  bool operator ==(Object other) {
    if (other is! RemoDeckColors) return false;
    final a = _all, b = other._all;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(_all);
}

/// The app theme for [b], carrying [RemoDeckColors] as an extension.
ThemeData buildTheme(Brightness b) {
  final c = b == Brightness.dark ? RemoDeckColors.dark : RemoDeckColors.light;
  final base =
      b == Brightness.dark
          ? const ColorScheme.dark()
          : const ColorScheme.light();
  final scheme = base.copyWith(
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondary: c.primary,
    onSecondary: c.onPrimary,
    secondaryContainer: c.primaryGlow,
    onSecondaryContainer: c.text,
    surface: c.surface,
    onSurface: c.text,
    onSurfaceVariant: c.textMuted,
    surfaceContainerLowest: c.background,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.surfaceHover,
    outline: c.border,
    outlineVariant: c.border,
    error: c.error,
    onError: Colors.white,
  );
  return ThemeData(
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.background,
    canvasColor: c.background,
    dividerColor: c.border,
    appBarTheme: AppBarTheme(
      backgroundColor: c.surface,
      foregroundColor: c.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.background,
      modalBackgroundColor: c.background,
      surfaceTintColor: Colors.transparent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.primaryFill,
        foregroundColor: c.onPrimary,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: c.primaryFill,
        foregroundColor: c.onPrimary,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
    ),
    extensions: [c],
  );
}
