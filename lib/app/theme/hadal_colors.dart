import 'package:material_ui/material_ui.dart';

/// Exact color palette for HADAL: The Trench Protocol.
///
/// Sourced directly from `docs/VISUAL_DESIGN_BIBLE.md` ("Abyssal Luxury").
abstract final class HadalColors {
  // Abyssal Void & Parallax Depth Layers
  static const Color abyssalVoidTop = Color(0xFF04070B);
  static const Color abyssalVoidBottom = Color(0xFF010204);
  static const Color foregroundBasalt = Color(0xFF0A1118);
  static const Color basaltRimLight = Color(0xFF1E2E3E);
  static const Color midgroundCanyon = Color(0xFF070D14);
  static const Color distantTrenchRidge = Color(0xFF05090E);

  // Primary Light & Active UI — Sonar Gold
  static const Color sonarGold = Color(0xFFF5B041);
  static const Color sonarSpecular = Color(0xFFFFD166);

  // Rival Telemetry Tint (Top Viewport)
  static const Color rivalTelemetryCyan = Color(0xFF38BDF8);

  // Aether-Ore Energy Nodes
  static const Color aetherOreCore = Color(0xFF10B981);
  static const Color aetherOreHalo = Color(0xFF34D399);

  // Thermal Vents & Hull Breach Warning
  static const Color thermalBreachCore = Color(0xFFEF4444);
  static const Color thermalHeatDistortion = Color(0xFFF97316);

  // Diegetic Cockpit Glass & Bezel
  static const Color cockpitGlass = Color(0xD90B131C); // #0B131C @ 85%
  static const Color cockpitBezel = Color(0xFF263849);

  // Typography Hierarchy
  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);
}
