import 'dart:ui';

import 'package:hadal/features/descent/sim/ocean_course.dart';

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
    this.seabed = const Color(0xFFF2EAD6),
    this.bank = const Color(0xFFCFE2E4),
  });

  /// Open-water road floor (multiplies the sand texture) and reef banks.
  final Color seabed;
  final Color bank;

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

  // Ocean-circuit biomes (matched to the designer's reference photos).
  static const sunlit = ZonePalette(
    waterTop: Color(0xFF7FE6F2),
    waterBottom: Color(0xFF1F97AE),
    wallFill: Color(0xFF3E7F8A),
    wallDeep: Color(0xFF0E3940),
    rim: Color(0xFFC8FFF6),
    lichen: Color(0xFF7DFFE0),
    fog: Color(0xFF2E9FB6),
  );
  static const chasm = ZonePalette(
    waterTop: Color(0xFF63C9E2),
    waterBottom: Color(0xFF186A86),
    wallFill: Color(0xFF6B7F86),
    wallDeep: Color(0xFF1A2E36),
    rim: Color(0xFFF0E2C0),
    lichen: Color(0xFFA8F4FF),
    fog: Color(0xFF237996),
  );
  static const kelp = ZonePalette(
    waterTop: Color(0xFF4FBCA6),
    waterBottom: Color(0xFF115A4E),
    wallFill: Color(0xFF2E5E44),
    wallDeep: Color(0xFF0B2A20),
    rim: Color(0xFFC2FFA8),
    lichen: Color(0xFF9CFF84),
    fog: Color(0xFF1E7062),
  );
  static const mining = ZonePalette(
    waterTop: Color(0xFF2E66A6),
    waterBottom: Color(0xFF082246),
    wallFill: Color(0xFF24344A),
    wallDeep: Color(0xFF070F1C),
    rim: Color(0xFF9CCBFF),
    lichen: Color(0xFFFFB84D),
    fog: Color(0xFF113662),
  );
  static const ruins = ZonePalette(
    waterTop: Color(0xFF3B7AC8),
    waterBottom: Color(0xFF0B285A),
    wallFill: Color(0xFF2A3C5A),
    wallDeep: Color(0xFF08142A),
    rim: Color(0xFFA6CCFF),
    lichen: Color(0xFF6FE3FF),
    fog: Color(0xFF174684),
  );

  // v3 ocean worlds (matched to the ocean-water pack's Beer-Lambert tints).
  // Basalt and ember light: warm smoky water, dark warm fog (the molten
  // seams of the structures stay orange).
  static const volcanic = ZonePalette(
    waterTop: Color(0xFF5A4038),
    waterBottom: Color(0xFF1A100D),
    wallFill: Color(0xFF3A2A26),
    wallDeep: Color(0xFF120A08),
    rim: Color(0xFFFFB27A),
    lichen: Color(0xFFFF7A2F),
    fog: Color(0xFF2E1F1A),
    // Ash flats and basalt banks.
    seabed: Color(0xFF6E5A50),
    bank: Color(0xFF6A5650),
  );
  static const spires = ZonePalette(
    waterTop: Color(0xFF5BC4E2),
    waterBottom: Color(0xFF155E7E),
    wallFill: Color(0xFF3A5A6A),
    wallDeep: Color(0xFF0E2A36),
    rim: Color(0xFFBFEFFF),
    lichen: Color(0xFF7DF9FF),
    fog: Color(0xFF2382A6),
  );
  static const frost = ZonePalette(
    waterTop: Color(0xFF8FD8F8),
    waterBottom: Color(0xFF2A6E9E),
    wallFill: Color(0xFF8AB6CC),
    wallDeep: Color(0xFF2E5470),
    rim: Color(0xFFEFFBFF),
    lichen: Color(0xFFB8F2FF),
    fog: Color(0xFF4D9CC8),
  );
  static const graveyard = ZonePalette(
    waterTop: Color(0xFF3F96AA),
    waterBottom: Color(0xFF0F3C4A),
    wallFill: Color(0xFF7C7666),
    wallDeep: Color(0xFF242018),
    rim: Color(0xFFF2E6C8),
    lichen: Color(0xFF8CF0E0),
    fog: Color(0xFF1E5E70),
  );
  static const midnight2 = ZonePalette(
    waterTop: Color(0xFF123A66),
    waterBottom: Color(0xFF040C1A),
    wallFill: Color(0xFF141C2C),
    wallDeep: Color(0xFF03060C),
    rim: Color(0xFF6FA8FF),
    lichen: Color(0xFF6FE3FF),
    fog: Color(0xFF0A2140),
  );
  static const tanglewood = ZonePalette(
    waterTop: Color(0xFF2E8C74),
    waterBottom: Color(0xFF0A3028),
    wallFill: Color(0xFF34442A),
    wallDeep: Color(0xFF0C140A),
    rim: Color(0xFFD4FF8A),
    lichen: Color(0xFFB6FF4A),
    fog: Color(0xFF155A4A),
  );
  static const magma = ZonePalette(
    waterTop: Color(0xFF2E4660),
    waterBottom: Color(0xFF0C0E16),
    wallFill: Color(0xFF2C1E1A),
    wallDeep: Color(0xFF0C0605),
    rim: Color(0xFFFF9A5A),
    lichen: Color(0xFFFF5A1F),
    fog: Color(0xFF1C2A3C),
  );

  static ZonePalette of(Biome b) => switch (b) {
    Biome.sunlit => sunlit,
    Biome.chasm => chasm,
    Biome.kelp => kelp,
    Biome.mining => mining,
    Biome.ruins => ruins,
    Biome.volcanic => volcanic,
    Biome.spires => spires,
    Biome.frost => frost,
    Biome.graveyard => graveyard,
    Biome.midnight => midnight2,
    Biome.tanglewood => tanglewood,
    Biome.magma => magma,
  };

  /// Palette at course distance [s], blending into the next biome.
  static ZonePalette course(OceanCourse c, double s) {
    final (a, b, t) = c.biomeAt(s);
    if (t <= 0 || a == b) return of(a);
    return lerp(of(a), of(b), t);
  }

  static ZonePalette lerp(ZonePalette a, ZonePalette b, double t) =>
      ZonePalette(
        waterTop: Color.lerp(a.waterTop, b.waterTop, t)!,
        waterBottom: Color.lerp(a.waterBottom, b.waterBottom, t)!,
        wallFill: Color.lerp(a.wallFill, b.wallFill, t)!,
        wallDeep: Color.lerp(a.wallDeep, b.wallDeep, t)!,
        rim: Color.lerp(a.rim, b.rim, t)!,
        lichen: Color.lerp(a.lichen, b.lichen, t)!,
        fog: Color.lerp(a.fog, b.fog, t)!,
        seabed: Color.lerp(a.seabed, b.seabed, t)!,
        bank: Color.lerp(a.bank, b.bank, t)!,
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
