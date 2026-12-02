import 'package:flutter/material.dart';

/// TROVE design system — "Archival Precision".
///
/// The palette, spacing scale, corner radii and type ramp are carried over from
/// the LORE design system so the two applications read as one family. Only the
/// namespaces were renamed; the visual values are intentionally unchanged.
class TroveColors {
  TroveColors._();

  // Surface tones (warm archival paper)
  static const Color surface = Color(0xFFFBF9F5);
  static const Color surfaceBright = Color(0xFFFBF9F5);
  static const Color surfaceDim = Color(0xFFDBDAD6);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow = Color(0xFFF5F3F0);
  static const Color surfaceContainer = Color(0xFFEFEEEA);
  static const Color surfaceContainerHigh = Color(0xFFE9E8E4);
  static const Color surfaceContainerHighest = Color(0xFFE4E2DF);

  // Text / on-surface
  static const Color onSurface = Color(0xFF1B1C1A);
  static const Color onSurfaceVariant = Color(0xFF57423A);

  // Primary (burnt terracotta)
  static const Color primary = Color(0xFF974221);
  static const Color primaryContainer = Color(0xFFB75A36);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryContainer = Color(0xFFFFFBFF);
  static const Color primaryFixed = Color(0xFFFFDBCF);
  static const Color primaryFixedDim = Color(0xFFFFB59B);

  // Brand accent
  static const Color brandAccent = Color(0xFFE66D3D);

  // Secondary (neutral graphite)
  static const Color secondary = Color(0xFF605E5A);
  static const Color secondaryContainer = Color(0xFFE3DFD9);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color onSecondaryContainer = Color(0xFF64625E);

  // Tertiary / privacy (deep teal)
  static const Color tertiary = Color(0xFF006769);
  static const Color tertiaryContainer = Color(0xFF008285);
  static const Color onTertiary = Color(0xFFFFFFFF);
  static const Color privacyGreen = Color(0xFF2E6B4E);

  // Outline
  static const Color outline = Color(0xFF89726B);
  static const Color onSurfaceMuted = Color(0xFF6B574F);
  static const Color outlineVariant = Color(0xFFDCC1B8);

  // Error
  static const Color error = Color(0xFFBA1A1A);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color onErrorContainer = Color(0xFF93000A);

  // Inverse
  static const Color inverseSurface = Color(0xFF30312E);
  static const Color inverseOnSurface = Color(0xFFF2F1ED);
  static const Color inversePrimary = Color(0xFFFFB59B);

  // Structural lines
  static const Color structuralLine = Color(0xFFE6E4DC);

  /// Boundary tone for controls whose edge is the only thing identifying them.
  static const Color controlBorder = Color(0xFF8D7A73);
  static const Color canvasBase = Color(0xFFF6F5F0);
}

class TroveSpacing {
  TroveSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double gutterMobile = 12;
  static const double marginMobile = 16;
  static const double margin = 24;

  /// Minimum interactive target mandated by Android accessibility guidance.
  static const double minTouchTarget = 48;
}

class TroveRadius {
  TroveRadius._();

  static const double sm = 2;
  static const double base = 4;
  static const double md = 6;
  static const double lg = 8;
  static const double xl = 12;

  static BorderRadius borderSm = BorderRadius.circular(sm);
  static BorderRadius borderBase = BorderRadius.circular(base);
  static BorderRadius borderMd = BorderRadius.circular(md);
  static BorderRadius borderLg = BorderRadius.circular(lg);
  static BorderRadius borderXl = BorderRadius.circular(xl);
  static BorderRadius borderFull = BorderRadius.circular(9999);
}

/// The type ramp, built on the bundled Plus Jakarta Sans (interface) and
/// JetBrains Mono (labels and metadata) families. Both are shipped in
/// `assets/fonts`, so typography is identical offline and on first launch.
class TroveTypography {
  TroveTypography._();

  static const String sans = 'PlusJakartaSans';
  static const String mono = 'JetBrainsMono';

  static TextStyle headlineLg = const TextStyle(
    fontFamily: sans,
    fontSize: 30,
    fontWeight: FontWeight.w700,
    height: 38 / 30,
    letterSpacing: -0.025 * 30,
  );

  static TextStyle headlineLgMobile = const TextStyle(
    fontFamily: sans,
    fontSize: 26,
    fontWeight: FontWeight.w600,
    height: 34 / 26,
    letterSpacing: -0.02 * 26,
  );

  static TextStyle headlineMd = const TextStyle(
    fontFamily: sans,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 28 / 22,
    letterSpacing: -0.02 * 22,
  );

  static TextStyle headlineSm = const TextStyle(
    fontFamily: sans,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 24 / 18,
    letterSpacing: -0.015 * 18,
  );

  static TextStyle bodyLg = const TextStyle(
    fontFamily: sans,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 24 / 16,
    letterSpacing: -0.01 * 16,
  );

  static TextStyle bodyMd = const TextStyle(
    fontFamily: sans,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 20 / 14,
    letterSpacing: -0.005 * 14,
  );

  static TextStyle bodySm = const TextStyle(
    fontFamily: sans,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 16 / 12,
  );

  static TextStyle labelLg = const TextStyle(
    fontFamily: mono,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 18 / 13,
    letterSpacing: -0.01 * 13,
  );

  static TextStyle labelMd = const TextStyle(
    fontFamily: mono,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    height: 14 / 11,
    letterSpacing: 0.02 * 11,
  );

  static TextStyle labelSm = const TextStyle(
    fontFamily: mono,
    fontSize: 10,
    fontWeight: FontWeight.w600,
    height: 12 / 10,
    letterSpacing: 0.04 * 10,
  );
}

class TroveTheme {
  TroveTheme._();

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme.light(
        surface: TroveColors.surface,
        onSurface: TroveColors.onSurface,
        onSurfaceVariant: TroveColors.onSurfaceVariant,
        primary: TroveColors.primary,
        primaryContainer: TroveColors.primaryContainer,
        onPrimary: TroveColors.onPrimary,
        onPrimaryContainer: TroveColors.onPrimaryContainer,
        secondary: TroveColors.secondary,
        secondaryContainer: TroveColors.secondaryContainer,
        onSecondary: TroveColors.onSecondary,
        onSecondaryContainer: TroveColors.onSecondaryContainer,
        tertiary: TroveColors.tertiary,
        tertiaryContainer: TroveColors.tertiaryContainer,
        onTertiary: TroveColors.onTertiary,
        error: TroveColors.error,
        errorContainer: TroveColors.errorContainer,
        onError: TroveColors.onError,
        onErrorContainer: TroveColors.onErrorContainer,
        inverseSurface: TroveColors.inverseSurface,
        onInverseSurface: TroveColors.inverseOnSurface,
        inversePrimary: TroveColors.inversePrimary,
        outline: TroveColors.outline,
        outlineVariant: TroveColors.outlineVariant,
        surfaceContainerLowest: TroveColors.surfaceContainerLowest,
        surfaceContainerLow: TroveColors.surfaceContainerLow,
        surfaceContainer: TroveColors.surfaceContainer,
        surfaceContainerHigh: TroveColors.surfaceContainerHigh,
        surfaceContainerHighest: TroveColors.surfaceContainerHighest,
      ),
      scaffoldBackgroundColor: TroveColors.surface,
      textTheme: TextTheme(
        headlineLarge: TroveTypography.headlineLg.copyWith(
          color: TroveColors.onSurface,
        ),
        headlineMedium: TroveTypography.headlineMd.copyWith(
          color: TroveColors.onSurface,
        ),
        headlineSmall: TroveTypography.headlineSm.copyWith(
          color: TroveColors.onSurface,
        ),
        bodyLarge: TroveTypography.bodyLg.copyWith(color: TroveColors.onSurface),
        bodyMedium: TroveTypography.bodyMd.copyWith(
          color: TroveColors.onSurface,
        ),
        bodySmall: TroveTypography.bodySm.copyWith(color: TroveColors.onSurface),
        labelLarge: TroveTypography.labelLg.copyWith(
          color: TroveColors.onSurface,
        ),
        labelMedium: TroveTypography.labelMd.copyWith(
          color: TroveColors.onSurface,
        ),
        labelSmall: TroveTypography.labelSm.copyWith(
          color: TroveColors.onSurface,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: TroveColors.surface.withValues(alpha: 0.85),
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TroveTypography.headlineSm.copyWith(
          color: TroveColors.onSurface,
          fontWeight: FontWeight.w600,
        ),
        iconTheme: const IconThemeData(color: TroveColors.onSurface, size: 20),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: TroveColors.surface.withValues(alpha: 0.9),
        elevation: 0,
        indicatorColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        height: 64,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TroveTypography.labelSm.copyWith(
              color: TroveColors.primary,
              fontWeight: FontWeight.w600,
            );
          }
          return TroveTypography.labelSm.copyWith(color: TroveColors.secondary);
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: TroveColors.primary, size: 22);
          }
          return const IconThemeData(color: TroveColors.secondary, size: 22);
        }),
      ),
      cardTheme: CardThemeData(
        color: TroveColors.surfaceContainerLowest,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: TroveRadius.borderLg,
          side: BorderSide(
            color: TroveColors.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: TroveColors.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: TroveRadius.borderMd,
          borderSide: const BorderSide(color: TroveColors.controlBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: TroveRadius.borderMd,
          borderSide: const BorderSide(color: TroveColors.controlBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: TroveRadius.borderMd,
          borderSide: const BorderSide(color: TroveColors.onSurface),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: TroveRadius.borderMd,
          borderSide: const BorderSide(color: TroveColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: TroveRadius.borderMd,
          borderSide: const BorderSide(color: TroveColors.error, width: 2),
        ),
        errorStyle: TroveTypography.bodySm.copyWith(color: TroveColors.error),
        hintStyle: TroveTypography.bodyMd.copyWith(color: TroveColors.secondary),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: TroveColors.brandAccent,
          foregroundColor: TroveColors.onPrimary,
          elevation: 0,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(borderRadius: TroveRadius.borderMd),
          textStyle: TroveTypography.bodyMd.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: TroveColors.primary,
          foregroundColor: TroveColors.onPrimary,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(borderRadius: TroveRadius.borderMd),
          textStyle: TroveTypography.bodyMd.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TroveColors.onSurface,
          side: const BorderSide(color: TroveColors.controlBorder),
          shape: RoundedRectangleBorder(borderRadius: TroveRadius.borderMd),
          minimumSize: const Size(0, 44),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: TroveColors.surfaceContainerHighest,
        thickness: 1,
        space: 0,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: TroveColors.surfaceContainer,
        side: const BorderSide(color: TroveColors.controlBorder),
        shape: RoundedRectangleBorder(borderRadius: TroveRadius.borderSm),
        labelStyle: TroveTypography.labelMd,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: TroveColors.inverseSurface,
        contentTextStyle: TroveTypography.bodyMd.copyWith(
          color: TroveColors.inverseOnSurface,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: TroveRadius.borderLg),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: TroveColors.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: TroveRadius.borderXl),
        titleTextStyle: TroveTypography.headlineSm.copyWith(
          color: TroveColors.onSurface,
        ),
        contentTextStyle: TroveTypography.bodyMd.copyWith(
          color: TroveColors.secondary,
          height: 1.5,
        ),
      ),
    );
  }
}
