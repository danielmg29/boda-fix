// Builds Flutter's ThemeData from the generated tokens. Material widgets are only the
// primitive layer; everything with personality comes from RecipeTheme.
import 'package:flutter/material.dart';

import 'recipes.dart';
import 'tokens.g.dart';

ThemeData buildTheme(AcTokens t, {required bool dark}) {
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: t.primary,
    onPrimary: t.primaryForeground,
    secondary: t.accent,
    onSecondary: t.accentForeground,
    error: t.danger,
    onError: t.primaryForeground,
    surface: t.card,
    onSurface: t.foreground,
    surfaceContainerHighest: t.muted,
    outline: t.border,
    outlineVariant: t.border,
  );
  final radius = BorderRadius.circular(t.radiusBase);
  const labelStyle = TextStyle(fontFamily: AcFonts.body, fontWeight: FontWeight.w700, fontSize: 15);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.background,
    fontFamily: AcFonts.body,
    splashFactory: InkSparkle.splashFactory,
    dividerTheme: DividerThemeData(color: t.border, thickness: 1.5, space: 1.5),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: labelStyle,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        foregroundColor: t.foreground,
        side: BorderSide(color: t.foreground, width: 2),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: labelStyle,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.card,
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: t.input, width: 1.5)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: t.input, width: 1.5)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: t.ring, width: 2.5)),
      errorBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: t.danger, width: 1.5)),
      labelStyle: TextStyle(fontFamily: AcFonts.body, color: t.mutedForeground, fontWeight: FontWeight.w600),
      floatingLabelStyle: TextStyle(fontFamily: AcFonts.body, color: t.foreground, fontWeight: FontWeight.w600),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: t.card,
      selectedColor: dark ? t.accent : t.foreground,
      side: BorderSide(color: t.border, width: 1.5),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(fontFamily: AcFonts.body, fontWeight: FontWeight.w600, fontSize: 13, color: t.foreground),
      secondaryLabelStyle: TextStyle(
          fontFamily: AcFonts.body, fontWeight: FontWeight.w600, fontSize: 13,
          color: dark ? t.accentForeground : t.background),
      showCheckmark: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.card,
      indicatorColor: dark ? t.accent.withValues(alpha: 0.22) : t.primary.withValues(alpha: 0.12),
      labelTextStyle: WidgetStatePropertyAll(
          TextStyle(fontFamily: AcFonts.body, fontWeight: FontWeight.w600, fontSize: 12, color: t.foreground)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.foreground,
      contentTextStyle: TextStyle(fontFamily: AcFonts.body, color: t.background, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    extensions: [RecipeTheme(tokens: t, dark: dark)],
  );
}
