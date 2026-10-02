// Design recipes: the finite, named set of ways a thing can look.
//
// A recipe has four axes, spelled exactly like the web kernel (Book 1) and the Figma
// variants (Book 3): intent, tone, surface and density. Widgets ask the recipe for their
// colours, padding and type; they never invent a colour or a size of their own.
import 'package:flutter/material.dart';

import 'tokens.g.dart';

enum RecipeIntent { row, card, detail, stat, form, sheet }

enum Tone { neutral, info, success, warning, danger, primary }

enum Surface { flat, bordered, raised, inset }

enum Density { compact, comfortable, spacious }

Tone toneFromName(String? name) =>
    Tone.values.firstWhere((t) => t.name == name, orElse: () => Tone.neutral);

@immutable
class RecipeVariants {
  const RecipeVariants({
    this.intent = RecipeIntent.card,
    this.tone = Tone.neutral,
    this.surface = Surface.bordered,
    this.density = Density.comfortable,
  });

  final RecipeIntent intent;
  final Tone tone;
  final Surface surface;
  final Density density;

  RecipeVariants copyWith({RecipeIntent? intent, Tone? tone, Surface? surface, Density? density}) =>
      RecipeVariants(
        intent: intent ?? this.intent,
        tone: tone ?? this.tone,
        surface: surface ?? this.surface,
        density: density ?? this.density,
      );
}

/// The theme extension every kernel widget reads with `context.recipe`.
@immutable
class RecipeTheme extends ThemeExtension<RecipeTheme> {
  const RecipeTheme({required this.tokens, required this.dark});

  final AcTokens tokens;
  final bool dark;

  // ---- colour by meaning ------------------------------------------------------------
  Color tone(Tone t) => switch (t) {
        Tone.neutral => tokens.mutedForeground,
        Tone.info => tokens.info,
        Tone.success => tokens.success,
        Tone.warning => tokens.warning,
        Tone.danger => tokens.danger,
        Tone.primary => tokens.foreground,
      };

  Color surfaceColor(Surface s) => switch (s) {
        Surface.inset => tokens.muted,
        Surface.flat => Colors.transparent,
        _ => tokens.card,
      };

  // ---- space ------------------------------------------------------------------------
  double pad(Density d) => switch (d) {
        Density.compact => tokens.densityCompactPad,
        Density.comfortable => tokens.densityComfortablePad,
        Density.spacious => tokens.densitySpaciousPad,
      };

  double gap(Density d) => switch (d) {
        Density.compact => tokens.densityCompactGap,
        Density.comfortable => tokens.densityComfortableGap,
        Density.spacious => tokens.densitySpaciousGap,
      };

  // ---- type -------------------------------------------------------------------------
  /// Text and icons on the checker-plate bar. In light mode the bar is primary blue; in
  /// dark mode it is the DEEP blue, so its text must be the light foreground, not
  /// primaryForeground (which is dark in the dark palette).
  Color get onBar => dark ? tokens.foreground : tokens.primaryForeground;

  /// Screen titles only: paint sprayed through a stencil.
  TextStyle get title => TextStyle(
      fontFamily: AcFonts.title, fontWeight: FontWeight.w800, fontSize: 40, height: 1,
      letterSpacing: 0.8, color: onBar);

  /// Plates, job numbers, money and stamps.
  TextStyle figure(double size, {Color? color, FontWeight weight = FontWeight.w800}) => TextStyle(
      fontFamily: AcFonts.figure, fontWeight: weight, fontSize: size, height: 1,
      letterSpacing: size * 0.05, color: color ?? tokens.foreground,
      fontFeatures: const [FontFeature.tabularFigures()]);

  /// Everything people read.
  TextStyle body({double size = 15, FontWeight weight = FontWeight.w400, Color? color}) => TextStyle(
      fontFamily: AcFonts.body, fontSize: size, fontWeight: weight, height: 1.35,
      color: color ?? tokens.foreground);

  TextStyle get meta => body(size: 13.5, color: tokens.mutedForeground);
  TextStyle get label => body(size: 12.5, weight: FontWeight.w600, color: tokens.mutedForeground);

  @override
  RecipeTheme copyWith({AcTokens? tokens, bool? dark}) =>
      RecipeTheme(tokens: tokens ?? this.tokens, dark: dark ?? this.dark);

  @override
  RecipeTheme lerp(covariant RecipeTheme? other, double t) =>
      other == null ? this : RecipeTheme(tokens: AcTokens.lerp(tokens, other.tokens, t), dark: t < .5 ? dark : other.dark);
}

extension RecipeContext on BuildContext {
  RecipeTheme get recipe => Theme.of(this).extension<RecipeTheme>()!;
  AcTokens get tokens => recipe.tokens;
}
