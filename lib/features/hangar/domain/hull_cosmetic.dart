import 'package:flutter/painting.dart';

/// Unlockable Hull Cosmetic finishes for Tether-Class Bathyspheres (`Phase 12`).
enum HullCosmeticId {
  obsidianStealth('cosmetic_obsidian', 'Obsidian Stealth'),
  abyssalGold('cosmetic_abyssal_gold', 'Abyssal Gold'),
  bioluminescentCyan('cosmetic_bio_cyan', 'Bioluminescent Cyan'),
  trenchVeteran('cosmetic_trench_vet', 'Trench Veteran');

  const HullCosmeticId(this.id, this.displayName);

  final String id;
  final String displayName;

  static HullCosmeticId fromId(String id) {
    for (final v in values) {
      if (v.id == id) return v;
    }
    return HullCosmeticId.obsidianStealth;
  }
}

class HullCosmeticSpec {
  const HullCosmeticSpec({
    required this.id,
    required this.name,
    required this.shardCost,
    required this.requiredCampaignLevel,
    required this.tintColor,
    required this.rimColor,
  });

  final HullCosmeticId id;
  final String name;
  final int shardCost;
  final int requiredCampaignLevel;
  final Color tintColor;
  final Color rimColor;

  static const List<HullCosmeticSpec> all = [
    HullCosmeticSpec(
      id: HullCosmeticId.obsidianStealth,
      name: 'Obsidian Stealth',
      shardCost: 0,
      requiredCampaignLevel: 1,
      tintColor: Color(0xFF1E2E3E),
      rimColor: Color(0xFF47627D),
    ),
    HullCosmeticSpec(
      id: HullCosmeticId.abyssalGold,
      name: 'Abyssal Gold',
      shardCost: 500,
      requiredCampaignLevel: 1,
      tintColor: Color(0xFFF5B041),
      rimColor: Color(0xFFFFE082),
    ),
    HullCosmeticSpec(
      id: HullCosmeticId.bioluminescentCyan,
      name: 'Bioluminescent Cyan',
      shardCost: 800,
      requiredCampaignLevel: 1,
      tintColor: Color(0xFF10B981),
      rimColor: Color(0xFF5EEAD4),
    ),
    HullCosmeticSpec(
      id: HullCosmeticId.trenchVeteran,
      name: 'Trench Veteran',
      shardCost: 0,
      requiredCampaignLevel: 30,
      tintColor: Color(0xFFEF4444),
      rimColor: Color(0xFFFCA5A5),
    ),
  ];

  static HullCosmeticSpec of(HullCosmeticId id) {
    for (final spec in all) {
      if (spec.id == id) return spec;
    }
    return all.first;
  }
}
