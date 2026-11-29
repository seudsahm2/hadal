import 'package:material_ui/material_ui.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';

/// Global Material 3 dark theme calibrated to `VISUAL_DESIGN_BIBLE.md`.
abstract final class HadalTheme {
  static ThemeData get darkTheme {
    const colorScheme = ColorScheme.dark(
      surface: HadalColors.abyssalVoidTop,
      surfaceContainerHighest: HadalColors.foregroundBasalt,
      primary: HadalColors.sonarGold,
      onPrimary: HadalColors.abyssalVoidBottom,
      secondary: HadalColors.aetherOreCore,
      onSecondary: HadalColors.abyssalVoidBottom,
      error: HadalColors.thermalBreachCore,
      onError: HadalColors.textPrimary,
      onSurface: HadalColors.textPrimary,
      outline: HadalColors.cockpitBezel,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: HadalColors.abyssalVoidTop,
      appBarTheme: const AppBarTheme(
        backgroundColor: HadalColors.abyssalVoidTop,
        foregroundColor: HadalColors.textPrimary,
        elevation: 0,
        centerTitle: true,
      ),
      textTheme: TextTheme(
        displaySmall: HadalTypography.titleDisplay,
        titleMedium: HadalTypography.sectionHeader,
        bodyMedium: HadalTypography.bodyLore,
        labelSmall: HadalTypography.telemetryLabel,
      ),
    );
  }
}
