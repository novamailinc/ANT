/// ANT design system. Black and white only, in both themes.
/// Hierarchy comes from weight, size and spacing, never from colour.
library;

import 'package:flutter/material.dart';

class AntColors {
  const AntColors({
    required this.background,
    required this.card,
    required this.cardBorder,
    required this.text,
    required this.quiet,
    required this.primaryFill,
    required this.primaryText,
    required this.secondaryFill,
    required this.tabBar,
    required this.tabSelected,
  });

  final Color background;
  final Color card;
  final Color cardBorder;
  final Color text;
  final Color quiet;
  final Color primaryFill;
  final Color primaryText;
  final Color secondaryFill;
  final Color tabBar;
  final Color tabSelected;

  static const dark = AntColors(
    background: Color(0xFF000000),
    card: Color(0xFF161618),
    cardBorder: Color(0xFF2A2A2E),
    text: Color(0xFFFFFFFF),
    quiet: Color(0xFF9A9AA3),
    primaryFill: Color(0xFFFFFFFF),
    primaryText: Color(0xFF000000),
    secondaryFill: Color(0xFF232327),
    tabBar: Color(0xFF161618),
    tabSelected: Color(0xFF2A2A2E),
  );

  static const light = AntColors(
    background: Color(0xFFF6F6F8),
    card: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE4E4E9),
    text: Color(0xFF000000),
    quiet: Color(0xFF6E6E78),
    primaryFill: Color(0xFF000000),
    primaryText: Color(0xFFFFFFFF),
    secondaryFill: Color(0xFFEDEDF1),
    tabBar: Color(0xFFFFFFFF),
    tabSelected: Color(0xFFEDEDF1),
  );
}

extension AntThemeX on BuildContext {
  AntColors get ant => Theme.of(this).brightness == Brightness.dark
      ? AntColors.dark
      : AntColors.light;
}

ThemeData buildAntTheme(Brightness brightness) {
  final colors =
      brightness == Brightness.dark ? AntColors.dark : AntColors.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: colors.primaryFill,
    onPrimary: colors.primaryText,
    secondary: colors.text,
    onSecondary: colors.background,
    error: colors.text,
    onError: colors.background,
    surface: colors.background,
    onSurface: colors.text,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: colors.background,
    fontFamily: 'Roboto',
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textTheme: TextTheme(
      displayLarge: TextStyle(
        color: colors.text,
        fontSize: 52,
        fontWeight: FontWeight.w800,
        letterSpacing: -1.2,
        height: 1.05,
      ),
      headlineLarge: TextStyle(
        color: colors.text,
        fontSize: 38,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
      ),
      headlineMedium: TextStyle(
        color: colors.text,
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
      titleLarge: TextStyle(
        color: colors.text,
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
      ),
      titleMedium: TextStyle(
        color: colors.text,
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: TextStyle(color: colors.text, fontSize: 16, height: 1.35),
      bodyMedium: TextStyle(color: colors.quiet, fontSize: 15, height: 1.4),
      labelLarge: TextStyle(
        color: colors.quiet,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: InputBorder.none,
      hintStyle: TextStyle(color: colors.quiet, fontSize: 17),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: colors.primaryFill,
      contentTextStyle: TextStyle(
        color: colors.primaryText,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
