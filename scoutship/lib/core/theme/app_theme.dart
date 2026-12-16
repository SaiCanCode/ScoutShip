import 'package:flutter/material.dart';

/// Scoutship design tokens.
///
/// Every colour, spacing value and radius used by the app lives here.
/// Screens must consume these tokens instead of hard-coding raw values,
/// so light/dark and future rebrands stay a one-file change.
///
/// The values mirror the design specification: section 2.1 for colour,
/// 2.4 for type, 2.5 for spacing and radii, and 2.2 for the dark palette.
class AppTheme {
  AppTheme._();

  // ---------------------------------------------------------------------
  // Brand
  // ---------------------------------------------------------------------
  static const Color primary = Color(0xFF0F766E);
  static const Color primaryDark = Color(0xFF0B5F58); // pressed / hover
  static const Color primaryLight = Color(0xFFD1FAE5); // selected / tinted
  static const Color primaryOnLight = Color(0xFF0B6B5F); // text on primaryLight

  // ---------------------------------------------------------------------
  // Neutrals (green-tinted, not cool grey)
  // ---------------------------------------------------------------------
  static const Color background = Color(0xFFF5F9F7);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFEDF4F1);
  static const Color border = Color(0xFFE0EAE6);
  static const Color textPrimary = Color(0xFF0F1F1B);
  static const Color textSecondary = Color(0xFF5B6B66);
  static const Color textMuted = Color(0xFF8A9A94);

  // ---------------------------------------------------------------------
  // Semantic
  // ---------------------------------------------------------------------
  static const Color success = Color(0xFF12794B);
  static const Color successSurface = Color(0xFFDDF6E8);
  static const Color error = Color(0xFFC23B2B);
  static const Color errorSurface = Color(0xFFFFE8E4);
  static const Color warning = Color(0xFF946000);
  static const Color warningSurface = Color(0xFFFFF1D6);
  static const Color info = primary;
  static const Color infoSurface = primaryLight;

  // ---------------------------------------------------------------------
  // Toast icon colours
  //
  // A toast sits on the ink surface, where the page-level semantic colours
  // are too dark to read. These are the lighter variants used only for the
  // icon and its 18% chip (specification section 3.5 and 9).
  // ---------------------------------------------------------------------
  static const Color toastSuccess = Color(0xFF18B67F);
  static const Color toastError = Color(0xFFEF4F65);
  static const Color toastInfo = primary;
  static const Color toastWarning = Color(0xFFF5A524);

  /// Opacity of the backdrop behind a dialog or sheet (42% ink).
  static const double scrimOpacity = 0.42;

  // ---------------------------------------------------------------------
  // Avatar palette (specification section 3.4)
  //
  // Five tints with matching dark text, chosen by hashing the email so one
  // person always keeps the same colour. The first four are the opportunity
  // type tints; coral is the fifth. Every pair is contrast-checked.
  // ---------------------------------------------------------------------
  static const List<Color> avatarTints = [
    Color(0xFFD1FAE5), // green
    Color(0xFFEEE8FF), // violet
    Color(0xFFE4EDFF), // teal-blue
    Color(0xFFFFF1D6), // amber
    Color(0xFFFFE8E4), // coral
  ];
  static const List<Color> avatarTintText = [
    Color(0xFF0B6B5F),
    Color(0xFF5B3FD0),
    Color(0xFF2A5BDB),
    Color(0xFF946000),
    Color(0xFFC23B2B),
  ];

  // ---------------------------------------------------------------------
  // Dark palette (specification section 2.2)
  //
  // The dark theme is optional for the first release, but the tokens exist
  // so it can be switched on without touching a single screen.
  // ---------------------------------------------------------------------
  static const Color darkBackground = Color(0xFF08110F);
  static const Color darkSurface = Color(0xFF0F1C19);
  static const Color darkSurfaceMuted = Color(0xFF162622);
  static const Color darkBorder = Color(0xFF223630);
  static const Color darkTextPrimary = Color(0xFFE8F5F1);
  static const Color darkTextSecondary = Color(0xFF93AEA6);
  static const Color darkPrimary = Color(0xFF0F8A7B);
  static const Color darkPrimaryDark = Color(0xFF1FB09C);
  static const Color darkPrimaryLight = Color(0xFF103B33);
  static const Color darkPrimaryOnLight = Color(0xFF6EE7C8);
  static const Color darkSuccess = Color(0xFF5FD9A0);
  static const Color darkSuccessSurface = Color(0xFF12352A);
  static const Color darkError = Color(0xFFFF8E80);
  static const Color darkErrorSurface = Color(0xFF3D1E22);
  static const Color darkWarning = Color(0xFFFFC76B);
  static const Color darkWarningSurface = Color(0xFF3A2F14);

  // ---------------------------------------------------------------------
  // Typography
  //
  // Bricolage Grotesque (600, 700) for headings and Figtree (400 to 700)
  // for everything else, both bundled as app assets so the app never
  // downloads fonts at run time and burns mobile data.
  // ---------------------------------------------------------------------
  static const String headingFontFamily = 'BricolageGrotesque';
  static const String bodyFontFamily = 'Figtree';

  /// Caption text (13/500). Not part of Material's TextTheme.
  static const TextStyle caption = TextStyle(
    fontFamily: bodyFontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: textSecondary,
    height: 1.45,
  );

  /// Reference ids and user ids use a monospace face at 0.9 em.
  static const TextStyle referenceId = TextStyle(
    fontFamily: 'monospace',
    fontFamilyFallback: <String>['Courier New', 'monospace'],
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: textSecondary,
    height: 1.3,
  );

  /// Apply to counts and reference ids so digits align.
  static const List<FontFeature> tabularFigures = [FontFeature.tabularFigures()];

  static TextTheme _textTheme(Color primaryText, Color secondaryText) =>
      TextTheme(
        // Display 34 / 700 (26 on phones).
        displayLarge: TextStyle(
          fontFamily: headingFontFamily,
          fontSize: 34,
          fontWeight: FontWeight.w700,
          color: primaryText,
          letterSpacing: -0.85,
          height: 1.15,
        ),
        // Section heading 20 / 700.
        headlineSmall: TextStyle(
          fontFamily: headingFontFamily,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: primaryText,
          letterSpacing: -0.4,
          height: 1.2,
        ),
        // Position title 19 / 700.
        titleLarge: TextStyle(
          fontFamily: headingFontFamily,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: primaryText,
          letterSpacing: -0.38,
          height: 1.25,
        ),
        // Card heading 18 / 700.
        titleMedium: TextStyle(
          fontFamily: headingFontFamily,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: primaryText,
          letterSpacing: -0.3,
          height: 1.3,
        ),
        // Body 15 / 500, line height 1.55.
        bodyLarge: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: primaryText,
          height: 1.55,
        ),
        bodyMedium: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: secondaryText,
          height: 1.55,
        ),
        // Small 13 / 500.
        bodySmall: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: secondaryText,
          height: 1.45,
        ),
        labelLarge: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: primaryText,
          height: 1.2,
        ),
        // Caption and tag 12 / 700.
        labelSmall: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: secondaryText,
          letterSpacing: 0.2,
          height: 1.2,
        ),
      );

  static TextTheme textTheme() => _textTheme(textPrimary, textSecondary);

  /// Display size for the current viewport: 34 px expanded, 26 px compact.
  static double displaySizeForWidth(double width) =>
      width < 600 ? 26 : 34;

  // ---------------------------------------------------------------------
  // ThemeData
  // ---------------------------------------------------------------------

  static ThemeData light() {
    const scheme = ColorScheme.light(
      primary: primary,
      onPrimary: surface,
      primaryContainer: primaryLight,
      onPrimaryContainer: primaryOnLight,
      secondary: primary,
      onSecondary: surface,
      surface: surface,
      onSurface: textPrimary,
      error: error,
      onError: surface,
      outline: border,
    );

    return _build(
      brightness: Brightness.light,
      scheme: scheme,
      textTheme: _textTheme(textPrimary, textSecondary),
      primary: primary,
      primaryDark: primaryDark,
      primaryLight: primaryLight,
      primaryOnLight: primaryOnLight,
      background: background,
      surface: surface,
      surfaceMuted: surfaceMuted,
      border: border,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textMuted: textMuted,
      success: success,
      successSurface: successSurface,
      error: error,
      errorSurface: errorSurface,
      warning: warning,
      warningSurface: warningSurface,
    );
  }

  /// The dark theme from specification section 2.2. Not enabled by default,
  /// but fully wired so switching it on is a one-line change.
  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: darkPrimary,
      onPrimary: darkSurface,
      primaryContainer: darkPrimaryLight,
      onPrimaryContainer: darkPrimaryOnLight,
      secondary: darkPrimary,
      onSecondary: darkSurface,
      surface: darkSurface,
      onSurface: darkTextPrimary,
      error: darkError,
      onError: darkSurface,
      outline: darkBorder,
    );

    return _build(
      brightness: Brightness.dark,
      scheme: scheme,
      textTheme: _textTheme(darkTextPrimary, darkTextSecondary),
      primary: darkPrimary,
      primaryDark: darkPrimaryDark,
      primaryLight: darkPrimaryLight,
      primaryOnLight: darkPrimaryOnLight,
      background: darkBackground,
      surface: darkSurface,
      surfaceMuted: darkSurfaceMuted,
      border: darkBorder,
      textPrimary: darkTextPrimary,
      textSecondary: darkTextSecondary,
      textMuted: darkTextSecondary,
      success: darkSuccess,
      successSurface: darkSuccessSurface,
      error: darkError,
      errorSurface: darkErrorSurface,
      warning: darkWarning,
      warningSurface: darkWarningSurface,
    );
  }

  static ThemeData _build({
    required Brightness brightness,
    required ColorScheme scheme,
    required TextTheme textTheme,
    required Color primary,
    required Color primaryDark,
    required Color primaryLight,
    required Color primaryOnLight,
    required Color background,
    required Color surface,
    required Color surfaceMuted,
    required Color border,
    required Color textPrimary,
    required Color textSecondary,
    required Color textMuted,
    required Color success,
    required Color successSurface,
    required Color error,
    required Color errorSurface,
    required Color warning,
    required Color warningSurface,
  }) {
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      dividerColor: border,
      textTheme: textTheme,
      iconTheme: IconThemeData(size: 20, color: textPrimary),
      splashFactory: InkSparkle.splashFactory,

      // Buttons — specification section 3.1. Primary is 44 px tall with a
      // 12 px radius; the small variant is 36 px.
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? primary.withValues(alpha: 0.45)
                : states.contains(WidgetState.hovered)
                    ? primaryDark
                    : primary,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? surface.withValues(alpha: 0.9)
                : surface,
          ),
          minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpace.s20),
          ),
          elevation: const WidgetStatePropertyAll(0),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: bodyFontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.disabled)
                ? textMuted.withValues(alpha: 0.45)
                : textPrimary,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: border)),
          minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpace.s20),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: bodyFontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(primary),
          minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: AppSpace.s12),
          ),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: bodyFontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
          ),
        ),
      ),
      // Legacy alias so older ElevatedButton call sites keep the brand look.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: surface,
          disabledBackgroundColor: border,
          disabledForegroundColor: textMuted,
          elevation: 0,
          minimumSize: const Size(0, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
          textStyle: const TextStyle(
            fontFamily: bodyFontFamily,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),

      // Inputs — specification section 3.3. 46 px tall, radius 12, and a
      // visible label sits above every field (screens render the label).
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s14,
          vertical: AppSpace.s10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: border),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
          borderSide: BorderSide(color: error, width: 2),
        ),
        hintStyle: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: textMuted,
        ),
        labelStyle: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: textSecondary,
        ),
        errorStyle: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: error,
          height: 1.4,
        ),
      ),

      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.dialog),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        modalBarrierColor: const Color(0xFF0F1F1B).withValues(alpha: 0.42),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceMuted,
        selectedColor: primaryLight,
        side: BorderSide(color: border),
        labelStyle: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: textSecondary,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? primary
              : border,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: WidgetStatePropertyAll(surface),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: textPrimary,
        contentTextStyle: TextStyle(
          fontFamily: bodyFontFamily,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: surface,
        ),
        actionTextColor: primaryLight,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
      ),
    );
  }
}

/// Spacing scale. Use these instead of magic numbers.
class AppSpace {
  AppSpace._();
  static const double s2 = 2;
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s9 = 9;
  static const double s10 = 10;
  static const double s12 = 12;
  static const double s13 = 13;
  static const double s14 = 14;
  static const double s16 = 16;
  static const double s18 = 18;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s28 = 28;
  static const double s32 = 32;
  static const double s36 = 36;
  static const double s40 = 40;
  static const double s48 = 48;
  static const double s56 = 56;
}

/// Corner radii. Controls, cards, dialogs, sheets and pills each have one
/// value (specification section 2.5).
class AppRadius {
  AppRadius._();
  static const double control = 12;
  static const double card = 18;
  static const double dialog = 20;
  static const double sheet = 22;
  static const double monogram = 12;
  static const double pill = 999;
  static const double chip = 8;
  static const double toast = 16;
}

/// Control sizes (specification section 2.5).
class AppSize {
  AppSize._();

  /// Minimum tap target for every interactive control.
  static const double tapTarget = 44;

  /// Standard button height.
  static const double button = 44;

  /// Small button height (Save on a user row, Refresh).
  static const double buttonSmall = 36;

  /// Standard input height.
  static const double input = 46;

  /// Search field height.
  static const double search = 48;

  /// Icon button visual size; the hit area is [tapTarget].
  static const double iconButton = 40;

  /// Switch dimensions.
  static const double switchWidth = 42;
  static const double switchHeight = 24;

  /// Filter chip height.
  static const double filterChip = 34;
}
