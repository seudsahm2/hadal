import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:material_ui/material_ui.dart';

/// Diegetic cockpit typography (`VISUAL_DESIGN_BIBLE.md` §5).
///
/// Uses **Rajdhani** for condensed technical headers/gauges and
/// **JetBrains Mono** with tabular figures for depth, PSI, and telemetry.
abstract final class HadalTypography {
  static final TextStyle titleDisplay = GoogleFonts.rajdhani(
    fontSize: 34,
    fontWeight: FontWeight.w800,
    letterSpacing: 6.0,
    color: HadalColors.textPrimary,
    height: 1.05,
  );

  static final TextStyle subtitleProtocol = GoogleFonts.rajdhani(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 3.2,
    color: HadalColors.sonarGold,
  );

  static final TextStyle sectionHeader = GoogleFonts.rajdhani(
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

  static final TextStyle bodyLore = GoogleFonts.rajdhani(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.45,
    color: HadalColors.textSecondary,
  );
}
