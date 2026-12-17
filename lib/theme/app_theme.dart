import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Lazily-built but cached ThemeData. Building Material3 ThemeData isn't
/// cheap (it composes ColorScheme + all the sub-themes + text themes), so
/// computing it on every MaterialApp rebuild is wasted work and a noticeable
/// hitch when the user toggles theme mode.
class AppTheme {
  static DialogThemeData _dialogs(ColorScheme cs) => DialogThemeData(
    elevation: 0,
    backgroundColor: cs.surface,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    titleTextStyle: TextStyle(
      fontSize: 20,
      fontWeight: FontWeight.w700,
      color: cs.onSurface,
    ),
    contentTextStyle: TextStyle(
      fontSize: 14,
      height: 1.55,
      color: cs.onSurfaceVariant,
    ),
  );

  static final ThemeData lightTheme = _buildLightTheme();
  static final ThemeData darkTheme = _buildDarkTheme();

  // ── Light ─────────────────────────────────────────────────────────
  static ThemeData _buildLightTheme() {
    const cs = ColorScheme.light(
      primary: AppColors.primary,
      onPrimary: Colors.white,
      primaryContainer: AppColors.primaryLight,
      onPrimaryContainer: AppColors.primary,

      secondary: AppColors.accent,
      onSecondary: Colors.white,
      secondaryContainer: AppColors.accentLight,
      onSecondaryContainer: AppColors.accent,

      surface: AppColors.surface,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textSecondary,
      surfaceContainerHighest: Color(0xFFF0F2F7),
      surfaceContainer: Color(0xFFF3F5FA),
      surfaceContainerLow: Color(0xFFF7F8FC),
      surfaceContainerLowest: AppColors.surface,

      outline: AppColors.border,
      outlineVariant: AppColors.divider,
      shadow: Colors.black,

      error: AppColors.error,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: cs,
      dialogTheme: _dialogs(cs),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      cardTheme: const CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        shadowColor: Color(0x0D000000),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        margin: EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      ),

      appBarTheme: const AppBarTheme(
        scrolledUnderElevation: 0,
        backgroundColor: AppColors.background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: IconThemeData(color: AppColors.textPrimary),
      ),

      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.surface,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textSecondary,
        showSelectedLabels: true,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surfaceContainerHighest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 16,
        ),
        hintStyle: const TextStyle(color: AppColors.textSecondary),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),

      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
      ),
    );
  }

  // ── Dark ──────────────────────────────────────────────────────────
  static ThemeData _buildDarkTheme() {
    const darkBg = Color(0xFF0F1119); // scaffold
    const darkSurface = Color(0xFF171A24); // cards
    const darkSurfaceHigh = Color(0xFF252938); // chips, info panels
    const darkSurfaceMid = Color(0xFF1F2330);
    const darkSurfaceLow = Color(0xFF141720);

    const onSurface = Color(0xFFEFF1FA); // primary text
    const onSurfaceVariant = Color(
      0xFFB4BBCE,
    ); // secondary text — visible on dark
    const outline = Color(0xFF51596C);
    const outlineVariant = Color(0xFF292E3C);

    const cs = ColorScheme.dark(
      primary: AppColors.primaryDark,
      onPrimary: Colors.black,
      primaryContainer: Color(0xFF22356B),
      onPrimaryContainer: AppColors.primaryDark,

      secondary: Color(0xFFB8ABFF),
      onSecondary: Colors.black,
      secondaryContainer: Color(0xFF302C54),
      onSecondaryContainer: Color(0xFFB8ABFF),

      surface: darkSurface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      surfaceContainerHighest: darkSurfaceHigh,
      surfaceContainer: darkSurfaceMid,
      surfaceContainerLow: darkSurfaceLow,
      surfaceContainerLowest: darkBg,

      outline: outline,
      outlineVariant: outlineVariant,
      shadow: Colors.black,

      error: AppColors.error,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      primaryColor: AppColors.primaryDark,
      scaffoldBackgroundColor: darkBg,
      colorScheme: cs,
      dialogTheme: _dialogs(cs),

      // Make all default text colors honor onSurface/onSurfaceVariant so
      // widgets that don't explicitly read colorScheme still pick up the
      // right color when the user is in dark mode.
      textTheme: const TextTheme().apply(
        bodyColor: onSurface,
        displayColor: onSurface,
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      cardTheme: const CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: outlineVariant),
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),

      appBarTheme: const AppBarTheme(
        scrolledUnderElevation: 0,
        backgroundColor: darkBg,
        elevation: 0,
        titleTextStyle: TextStyle(
          color: onSurface,
          fontSize: 24,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: IconThemeData(color: onSurface),
      ),

      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: darkSurface,
        selectedItemColor: AppColors.primaryDark,
        unselectedItemColor: onSurfaceVariant,
        showSelectedLabels: true,
        showUnselectedLabels: true,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurfaceHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: AppColors.primaryDark,
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 16,
        ),
        hintStyle: const TextStyle(color: onSurfaceVariant),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryDark,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),

      dividerTheme: const DividerThemeData(color: outlineVariant, thickness: 1),
    );
  }
}
