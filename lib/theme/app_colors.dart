import 'package:flutter/material.dart';

/// Shared color tokens, kept in one place so screens stay in sync.
///
/// The palette is the logo's - calm dusk, an indigo sky lit by one warm
/// streetlight: deep indigo, midnight navy, cool lilac blue, one warm amber
/// accent and off-white. Use only these (and blends between them). Keep
/// [indigo]/[offWhite] in step with pubspec.yaml's flutter_launcher_icons
/// colors, web/manifest.json and
/// android/app/src/main/res/values/imprimur_colors.xml.
class AppColors {
  const AppColors._();

  /// Deep indigo: the main color (logo background, filled buttons, app bar
  /// accents).
  static const indigo = Color(0xFF3A3F7A);

  /// Midnight navy: the darkest color, for text, outlines and frame
  /// mouldings.
  static const navy = Color(0xFF1C1E33);

  /// Cool lilac blue: soft secondary color for fills and containers.
  static const lilac = Color(0xFFB7C3E3);

  /// Warm amber: the single warm highlight - used sparingly (the frame
  /// being dragged, the logo's dot).
  static const amber = Color(0xFFE39B3A);

  /// Off-white: page background and negative space.
  static const offWhite = Color(0xFFF5F6FA);

  /// Page background.
  static const background = offWhite;

  static ThemeData get theme {
    // Lilac washed into off-white: raised surfaces (cards, dialogs, fields).
    Color wash(double t) => Color.lerp(offWhite, lilac, t)!;
    final scheme = ColorScheme.fromSeed(seedColor: indigo).copyWith(
      primary: indigo,
      onPrimary: offWhite,
      primaryContainer: lilac,
      onPrimaryContainer: navy,
      secondary: indigo,
      onSecondary: offWhite,
      secondaryContainer: lilac,
      onSecondaryContainer: navy,
      tertiary: amber,
      onTertiary: navy,
      tertiaryContainer: amber,
      onTertiaryContainer: navy,
      surface: offWhite,
      onSurface: navy,
      onSurfaceVariant: Color.lerp(navy, indigo, 0.5),
      surfaceContainerLowest: offWhite,
      surfaceContainerLow: wash(0.15),
      surfaceContainer: wash(0.25),
      surfaceContainerHigh: wash(0.35),
      surfaceContainerHighest: wash(0.45),
      surfaceTint: Colors.transparent,
      outline: indigo,
      outlineVariant: lilac,
      inversePrimary: lilac,
      inverseSurface: navy,
      onInverseSurface: offWhite,
      shadow: navy,
    );
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: offWhite,
      appBarTheme: const AppBarTheme(
        backgroundColor: offWhite,
        foregroundColor: navy,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
