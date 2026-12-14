import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

abstract final class GidaColors {
  static const primary = Color(0xFF2B547E);
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFF1E3F66);
  static const secondary = Color(0xFF146A5E);
  static const onSecondary = Color(0xFFFFFFFF);
  static const secondaryContainer = Color(0xFFA4F1E2);
  static const onSecondaryContainer = Color(0xFF1E7064);
  static const tertiary = Color(0xFF005E81);
  static const tertiaryContainer = Color(0xFFC5E7FF);
  static const onTertiaryContainer = Color(0xFF00344A);
  static const error = Color(0xFFBA1A1A);
  static const onError = Color(0xFFFFFFFF);
  static const errorContainer = Color(0xFFFFDAD6);
  static const onErrorContainer = Color(0xFF93000A);
  static const background = Color(0xFFFFF8F6);
  static const onBackground = Color(0xFF241915);
  static const surface = Color(0xFFFFF8F6);
  static const surfaceLow = Color(0xFFFFF1EC);
  static const surfaceContainer = Color(0xFFFFEAE2);
  static const surfaceHigh = Color(0xFFF9E4DD);
  static const surfaceHighest = Color(0xFFF3DED7);
  static const surfaceVariant = Color(0xFFFBDCD1);
  static const onSurface = Color(0xFF241915);
  static const onSurfaceVariant = Color(0xFF57423A);
  static const outline = Color(0xFF8A7269);
  static const outlineVariant = Color(0xFFDEC0B6);
  static const warning = Color(0xFFB45309);
  static const warningContainer = Color(0xFFFEF3C7);
  static const onWarningContainer = Color(0xFF78350F);
  static const white = Color(0xFFFFFFFF);
  static const teal = Color(0xFF146A5E);
  static const sky = Color(0xFFC5E7FF);
  static const peach = Color(0xFFFFEAE2);

  // Kept separate so a dark theme can be added without changing widget colors.
  static const darkBackground = Color(0xFF1B110D);
  static const darkSurface = Color(0xFF241915);
  static const darkOnSurface = Color(0xFFF3DED7);
  static const darkPrimary = Color(0xFFFFB599);
  static const darkSecondary = Color(0xFF89D4C6);
}

abstract final class GidaTypography {
  static const display = 'Bricolage Grotesque';
  static const body = 'Lato';
  static const mono = 'Spline Sans Mono';
}

abstract final class GidaTheme {
  static ThemeData get light {
    final base = ColorScheme.fromSeed(
      seedColor: GidaColors.primary,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: base.copyWith(
        primary: GidaColors.primary,
        onPrimary: GidaColors.onPrimary,
        primaryContainer: GidaColors.primaryContainer,
        secondary: GidaColors.secondary,
        onSecondary: GidaColors.onSecondary,
        secondaryContainer: GidaColors.secondaryContainer,
        onSecondaryContainer: GidaColors.onSecondaryContainer,
        tertiary: GidaColors.tertiary,
        error: GidaColors.error,
        onError: GidaColors.onError,
        errorContainer: GidaColors.errorContainer,
        onErrorContainer: GidaColors.onErrorContainer,
        surface: GidaColors.surface,
        onSurface: GidaColors.onSurface,
        surfaceContainerHighest: GidaColors.surfaceVariant,
        onSurfaceVariant: GidaColors.onSurfaceVariant,
        outline: GidaColors.outline,
        outlineVariant: GidaColors.outlineVariant,
      ),
      scaffoldBackgroundColor: GidaColors.background,
      textTheme: TextTheme(
        displayLarge: _font(
          GidaTypography.display,
          size: 40,
          weight: FontWeight.w700,
          height: 1.15,
          spacing: -0.5,
        ),
        displayMedium: _font(
          GidaTypography.display,
          size: 30,
          weight: FontWeight.w700,
          height: 1.2,
          spacing: -0.25,
        ),
        headlineLarge: _font(
          GidaTypography.display,
          size: 28,
          weight: FontWeight.w700,
          height: 1.22,
          spacing: -0.25,
        ),
        headlineMedium: _font(
          GidaTypography.display,
          size: 22,
          weight: FontWeight.w600,
          height: 1.27,
        ),
        titleLarge: _font(
          GidaTypography.body,
          size: 18,
          weight: FontWeight.w700,
          height: 1.33,
        ),
        titleMedium: _font(
          GidaTypography.body,
          size: 16,
          weight: FontWeight.w700,
          height: 1.38,
        ),
        bodyLarge: _font(
          GidaTypography.body,
          size: 16,
          weight: FontWeight.w400,
          height: 1.5,
        ),
        bodyMedium: _font(
          GidaTypography.body,
          size: 14,
          weight: FontWeight.w400,
          height: 1.43,
          spacing: 0.1,
        ),
        bodySmall: _font(
          GidaTypography.body,
          size: 12,
          weight: FontWeight.w400,
          height: 1.4,
        ),
        labelLarge: _font(
          GidaTypography.body,
          size: 14,
          weight: FontWeight.w700,
          height: 1.43,
          spacing: 0.1,
        ),
        labelMedium: _font(
          GidaTypography.body,
          size: 12,
          weight: FontWeight.w600,
          height: 1.33,
          spacing: 0.2,
        ),
        labelSmall: _font(
          GidaTypography.body,
          size: 11,
          weight: FontWeight.w600,
          height: 1.27,
          spacing: 0.3,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: GidaColors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 13,
        ),
        hintStyle: const TextStyle(color: GidaColors.outline),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GidaColors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GidaColors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GidaColors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GidaColors.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: GidaColors.error, width: 1.5),
        ),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }

  static TextStyle _font(
    String family, {
    required double size,
    required FontWeight weight,
    required double height,
    double spacing = 0,
  }) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: const ['sans-serif', 'Roboto'],
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: spacing,
    color: GidaColors.onSurface,
  );
}
