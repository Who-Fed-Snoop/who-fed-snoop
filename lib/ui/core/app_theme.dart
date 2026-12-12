import 'package:flutter/material.dart';

import 'snoop_palette.dart';

export 'snoop_palette.dart';

/// Shared typography, color tokens, and Material 3 Light/Dark themes for "Who Fed Snoop?".
abstract final class AppTheme {
  static const String displayFontFamily = 'Fredoka';
  static const String bodyFontFamily = 'PlusJakartaSans';

  // Legacy light static aliases retained for callers/constants referencing base brand colors.
  static const Color hungryPrimary = Color(0xFFD97706);
  static const Color hungrySurface = Color(0xFFFFFBEB);
  static const Color hungryBorder = Color(0xFFFCD34D);

  static const Color fedPrimary = Color(0xFF059669);
  static const Color fedSurface = Color(0xFFECFDF5);
  static const Color fedBorder = Color(0xFF6EE7B7);

  static const Color inkDark = Color(0xFF1C1917);
  static const Color inkMuted = Color(0xFF57534E);
  static const Color pageBackground = Color(0xFFFAF8F5);

  static const Color snoopCoatBlack = Color(0xFF1E1B18);
  static const Color snoopCurlHighlight = Color(0xFF3D3732);
  static const Color snoopTonguePink = Color(0xFFFF6B8B);
  static const Color snoopCollarGold = Color(0xFFFBBF24);
  static const Color snoopSkyAccent = Color(0xFF38BDF8);
  static const Color creamCard = Color(0xFFFFFDF8);

  /// Display typography helper backed by bundled [displayFontFamily] (`Fredoka`).
  static TextStyle displayStyle({
    required double fontSize,
    Color? color,
    FontWeight fontWeight = FontWeight.w700,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: displayFontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Neo-brutalist comic card decoration (defaults to light ink tokens when no [SnoopPalette] is passed).
  static BoxDecoration comicCardDecoration({
    Color color = creamCard,
    Color borderColor = inkDark,
    double borderRadius = 24,
    double borderWidth = 2.5,
    double shadowOffset = 4,
    Color shadowColor = inkDark,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(borderRadius),
      border: Border.all(color: borderColor, width: borderWidth),
      boxShadow: shadowOffset <= 0
          ? const <BoxShadow>[]
          : <BoxShadow>[
              BoxShadow(
                color: shadowColor,
                offset: Offset(0, shadowOffset),
                blurRadius: 0,
              ),
            ],
    );
  }

  /// Rounded pill decoration with a crisp comic border.
  static BoxDecoration comicPillDecoration({
    required Color color,
    Color borderColor = inkDark,
    double borderWidth = 2,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: borderColor, width: borderWidth),
    );
  }

  static ThemeData get lightTheme => _buildTheme(SnoopPalette.light, Brightness.light);

  static ThemeData get darkTheme => _buildTheme(SnoopPalette.dark, Brightness.dark);

  static ThemeData _buildTheme(SnoopPalette palette, Brightness brightness) {
    final baseColorScheme = ColorScheme.fromSeed(
      seedColor: palette.hungryPrimary,
      brightness: brightness,
      primary: palette.hungryPrimary,
      onPrimary: palette.onHungryPrimary,
      secondary: palette.fedPrimary,
      onSecondary: palette.onFedPrimary,
      surface: palette.cardSurface,
      onSurface: palette.inkPrimary,
    );

    final baseTextTheme = ThemeData(brightness: brightness).textTheme.apply(
          fontFamily: bodyFontFamily,
          bodyColor: palette.inkPrimary,
          displayColor: palette.inkPrimary,
        );

    final textTheme = baseTextTheme.copyWith(
      displayLarge: baseTextTheme.displayLarge?.copyWith(fontFamily: displayFontFamily),
      displayMedium: baseTextTheme.displayMedium?.copyWith(fontFamily: displayFontFamily),
      displaySmall: baseTextTheme.displaySmall?.copyWith(fontFamily: displayFontFamily),
      headlineLarge: baseTextTheme.headlineLarge?.copyWith(
        fontFamily: displayFontFamily,
        fontWeight: FontWeight.w700,
      ),
      headlineMedium: baseTextTheme.headlineMedium?.copyWith(
        fontFamily: displayFontFamily,
        fontWeight: FontWeight.w700,
      ),
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(
        fontFamily: displayFontFamily,
        fontWeight: FontWeight.w700,
      ),
      titleLarge: baseTextTheme.titleLarge?.copyWith(
        fontFamily: displayFontFamily,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: baseTextTheme.titleMedium?.copyWith(
        fontFamily: displayFontFamily,
        fontWeight: FontWeight.w600,
      ),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: bodyFontFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: palette.pageBackground,
      colorScheme: baseColorScheme,
      extensions: <ThemeExtension<dynamic>>[palette],
      appBarTheme: AppBarTheme(
        backgroundColor: palette.pageBackground,
        foregroundColor: palette.inkPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: palette.hungryPrimary,
          foregroundColor: palette.onHungryPrimary,
          textStyle: const TextStyle(
            fontFamily: displayFontFamily,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: palette.borderColor, width: 2),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: palette.inkPrimary,
          textStyle: const TextStyle(
            fontFamily: bodyFontFamily,
            fontWeight: FontWeight.w800,
          ),
          side: BorderSide(color: palette.borderColor, width: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: palette.inkPrimary,
          textStyle: const TextStyle(
            fontFamily: bodyFontFamily,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: palette.cardSurface,
        selectedColor: palette.collarGold.withValues(alpha: palette.isDark ? 0.25 : 0.35),
        labelStyle: TextStyle(
          fontFamily: bodyFontFamily,
          color: palette.inkPrimary,
          fontWeight: FontWeight.w800,
        ),
        side: BorderSide(color: palette.borderColor, width: 2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.inputFill,
        labelStyle: TextStyle(
          fontFamily: bodyFontFamily,
          color: palette.inkMuted,
          fontWeight: FontWeight.w700,
        ),
        hintStyle: TextStyle(
          fontFamily: bodyFontFamily,
          color: palette.inkMuted.withValues(alpha: 0.8),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: palette.borderColor, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: palette.hungryPrimary, width: 2.5),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: palette.borderColor, width: 2),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: palette.cardSurface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: palette.borderColor, width: 2.5),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: palette.pageBackground,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: palette.darkCardSurface,
        contentTextStyle: const TextStyle(
          fontFamily: bodyFontFamily,
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: palette.collarGold, width: 2),
        ),
      ),
    );
  }
}
