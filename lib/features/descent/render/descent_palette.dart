import 'dart:ui';

/// Depth-zone color grading (HADAL v2 §6): Twilight → Midnight → Abyss.
class ZonePalette {
  const ZonePalette({
    required this.waterTop,
    required this.waterBottom,
    required this.wallFill,
    required this.wallDeep,
    required this.rim,
    required this.lichen,
    required this.fog,
  });

  final Color waterTop;
  final Color waterBottom;
  final Color wallFill;
  final Color wallDeep;
  final Color rim;
  final Color lichen;
  final Color fog;

  static const twilight = ZonePalette(
    waterTop: Color(0xFF0F5566),
    waterBottom: Color(0xFF07313E),
    wallFill: Color(0xFF113843),
    wallDeep: Color(0xFF041419),
    rim: Color(0xFF6FF0E0),
    lichen: Color(0xFF4FFFD8),
    fog: Color(0xFF1B6F7E),
  );

  static const midnight = ZonePalette(
    waterTop: Color(0xFF10275A),
    waterBottom: Color(0xFF06112E),
    wallFill: Color(0xFF15214A),
    wallDeep: Color(0xFF050918),
    rim: Color(0xFF7FA2FF),
    lichen: Color(0xFF6FC3FF),
    fog: Color(0xFF203C7A),
  );

  static const abyss = ZonePalette(
    waterTop: Color(0xFF1E1040),
    waterBottom: Color(0xFF07040F),
    wallFill: Color(0xFF211336),
    wallDeep: Color(0xFF07040C),
    rim: Color(0xFFD08CFF),
    lichen: Color(0xFFFF8BE0),
    fog: Color(0xFF3A1F66),
  );

  static ZonePalette lerp(ZonePalette a, ZonePalette b, double t) => ZonePalette(
    waterTop: Color.lerp(a.waterTop, b.waterTop, t)!,
    waterBottom: Color.lerp(a.waterBottom, b.waterBottom, t)!,
    wallFill: Color.lerp(a.wallFill, b.wallFill, t)!,
    wallDeep: Color.lerp(a.wallDeep, b.wallDeep, t)!,
    rim: Color.lerp(a.rim, b.rim, t)!,
    lichen: Color.lerp(a.lichen, b.lichen, t)!,
    fog: Color.lerp(a.fog, b.fog, t)!,
  );

  /// `progress` 0 → 1 along the race.
  static ZonePalette at(double progress) {
    final p = progress.clamp(0.0, 1.0);
    if (p < 0.33) return twilight;
    if (p < 0.45) return lerp(twilight, midnight, (p - 0.33) / 0.12);
    if (p < 0.66) return midnight;
    if (p < 0.78) return lerp(midnight, abyss, (p - 0.66) / 0.12);
    return abyss;
  }

  static String zoneName(double progress) {
    if (progress < 0.40) return 'TWILIGHT';
    if (progress < 0.72) return 'MIDNIGHT';
    return 'THE ABYSS';
  }
}

abstract final class DescentColors {
  static const gold = Color(0xFFFFD166);
  static const goldDeep = Color(0xFFF5A623);
  static const lumen = Color(0xFF34F5B0);
  static const lumenDeep = Color(0xFF0E9F74);
  static const danger = Color(0xFFFF4D5E);
  static const ink = Color(0xFF241248);
  static const jellyCore = Color(0xFFFF7AD9);
  static const jellyRim = Color(0xFF7DF9FF);
  static const vent = Color(0xFFFF7A2F);
  static const text = Color(0xFFEAF6FF);
  static const textDim = Color(0xFF8FA9BF);
}
