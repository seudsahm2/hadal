import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:material_ui/material_ui.dart';

/// Diegetic cockpit typography (`VISUAL_DESIGN_BIBLE.md` §5).
///
/// Uses **Exo 2** for headers/gauges (bundled SemiBold/Bold weights),
/// **Inter** for body copy and
/// **JetBrains Mono** with tabular figures for depth, PSI, and telemetry.
abstract final class HadalTypography {
  static final TextStyle titleDisplay = GoogleFonts.exo2(
    fontSize: 34,
    fontWeight: FontWeight.w700,
    letterSpacing: 6.0,
    color: HadalColors.textPrimary,
    height: 1.05,
  );

  static final TextStyle subtitleProtocol = GoogleFonts.exo2(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 3.2,
    color: HadalColors.sonarGold,
  );

  static final TextStyle sectionHeader = GoogleFonts.exo2(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.2,
    color: HadalColors.textPrimary,
  );

  static final TextStyle telemetryValue = GoogleFonts.jetBrainsMono(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
    color: HadalColors.sonarGold,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static final TextStyle telemetryLabel = GoogleFonts.jetBrainsMono(
    fontSize: 10,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.4,
    color: HadalColors.textSecondary,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static final TextStyle bodyLore = GoogleFonts.inter(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.45,
    color: HadalColors.textSecondary,
  );
}
