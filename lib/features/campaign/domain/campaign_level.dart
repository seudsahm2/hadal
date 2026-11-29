import 'package:hadal/features/ai/ai_tier_profile.dart';

/// 30-Level Mariana Trench Descent Campaign & 15 Blackbox Lore Logs (`Phase 12`).
class CampaignLevelSpec {
  const CampaignLevelSpec({
    required this.level,
    required this.title,
    required this.targetDepthMeters,
    required this.seed,
    required this.shardReward,
    required this.xpReward,
    required this.aiTier,
    this.loreLogId,
  });

  final int level;
  final String title;
  final int targetDepthMeters;
  final int seed;
  final int shardReward;
  final int xpReward;
  final WardenAiTier aiTier;
  final String? loreLogId;

  static WardenAiTier tierForLevel(int level) {
    if (level <= 10) return WardenAiTier.tier1Scout;
    if (level <= 20) return WardenAiTier.tier2Enforcer;
    return WardenAiTier.tier3Warden;
  }

  static final List<CampaignLevelSpec> allLevels = List<CampaignLevelSpec>.generate(
    30,
    (index) {
      final level = index + 1;
      final t = index / 29.0;
      final depth = (360 + (11000 - 360) * t).round();
      final loreIndex = level.isEven ? (level ~/ 2) : null;
      return CampaignLevelSpec(
        level: level,
        title: _levelTitles[index],
        targetDepthMeters: depth,
        seed: 208900 + level * 137,
        shardReward: 45 + level * 8,
        xpReward: 80 + level * 15,
        aiTier: tierForLevel(level),
        loreLogId: loreIndex != null
            ? 'lore_${loreIndex.toString().padLeft(2, '0')}'
            : null,
      );
    },
    growable: false,
  );

  static CampaignLevelSpec byNumber(int level) =>
      allLevels[(level - 1).clamp(0, allLevels.length - 1)];

  static const List<String> _levelTitles = [
    'Twilight Drop',
    'Sunken Cableway',
    'Basalt Shelf',
    'Cold Seep Drift',
    'Sonar Graveyard',
    'Mesopelagic Gate',
    'Tectonic Scar',
    'Vespera Buoy 04',
    'Brine Pool Rim',
    'Scout Periphery',
    'Bathypelagic Lock',
    'Thermal Chimney',
    'Enforcer Patrol',
    'Obsidian Gullet',
    'Aether Seam',
    'Crushing Thermocline',
    'Abyssal Fault',
    'Silent Hydrophone',
    'Magma Fracture',
    'Bastion Threshold',
    'Hadal Horizon',
    'Signal Zero Echo',
    'Pressure Shear Pit',
    'Phantom Array',
    'EMP Minefield',
    'Warden Outer Ring',
    'Abyssal Crucible',
    'Tectonic Heart',
    'Singularity Trench',
    'Challenger Deep',
  ];
}

class BlackboxLoreLog {
  const BlackboxLoreLog({
    required this.id,
    required this.unlockLevel,
    required this.title,
    required this.depthTag,
    required this.transcript,
  });

  final String id;
  final int unlockLevel;
  final String title;
  final String depthTag;
  final String transcript;

  static const List<BlackboxLoreLog> allLogs = [
    BlackboxLoreLog(
      id: 'lore_01',
      unlockLevel: 2,
      title: 'BLACKBOX // LOG 01: TETHER LAUNCH',
      depthTag: '-727M',
      transcript:
          '2089.04.11 — Vespera Salvage cleared the surface swell. Hull pressure nominal. Below 700m, the radio link snapped—only the tectonic fault line hums down here.',
    ),
    BlackboxLoreLog(
      id: 'lore_02',
      unlockLevel: 4,
      title: 'BLACKBOX // LOG 02: AETHER SEAMS',
      depthTag: '-1,461M',
      transcript:
          'Aether-Ore veins are pulsing around the basalt spires. Grazing the outer corona charges the capacitor twice as fast without risking hull integrity.',
    ),
    BlackboxLoreLog(
      id: 'lore_03',
      unlockLevel: 6,
      title: 'BLACKBOX // LOG 03: ACOUSTIC LEAK',
      depthTag: '-2,194M',
      transcript:
          'Sonar Ping saved my hull from three blind spires, but the rival sub locked onto my lane 0.4s later. Every pulse is a double-edged blade.',
    ),
    BlackboxLoreLog(
      id: 'lore_04',
      unlockLevel: 8,
      title: 'BLACKBOX // LOG 04: SILT PROTOCOL',
      depthTag: '-2,928M',
      transcript:
          'They dumped benthic silt across my floodlight. Blind for 1.8s until I remembered: an active Sonar Ping shatters the cloud instantly.',
    ),
    BlackboxLoreLog(
      id: 'lore_05',
      unlockLevel: 10,
      title: 'BLACKBOX // LOG 05: SCOUT DRONES',
      depthTag: '-3,662M',
      transcript:
          'Aegis Thalassa isn\'t sending human pilots to the upper shelf anymore. Automated Scout Drones patrol every canyon with 180px sonar sweeps.',
    ),
    BlackboxLoreLog(
      id: 'lore_06',
      unlockLevel: 12,
      title: 'BLACKBOX // LOG 06: THERMAL PLUMES',
      depthTag: '-4,396M',
      transcript:
          'The basalt vents glow amber 1.2s before eruption. Watch the rock crevices—once the plume ignites, titanium melts at 18 PSI per second.',
    ),
    BlackboxLoreLog(
      id: 'lore_07',
      unlockLevel: 14,
      title: 'BLACKBOX // LOG 07: ENFORCER HULLS',
      depthTag: '-5,130M',
      transcript:
          'Encountered an Aegis Bastion Enforcer today. Heavy armor shrugs off scrapes, and it chains Pressure Shear straight into Silt Cloud.',
    ),
    BlackboxLoreLog(
      id: 'lore_08',
      unlockLevel: 16,
      title: 'BLACKBOX // LOG 08: GYRO DRIFT',
      depthTag: '-5,863M',
      transcript:
          'Gyro Scramble inverted my thrusters mid-chute. Fighting it only spun me into the wall—releasing the stick engaged auto-stabilization.',
    ),
    BlackboxLoreLog(
      id: 'lore_09',
      unlockLevel: 18,
      title: 'BLACKBOX // LOG 09: PHANTOM ECHOES',
      depthTag: '-6,597M',
      transcript:
          'Four spires appeared out of nowhere on my sonar. Almost rammed a real wall dodging them until I noticed the fakes cast no shadow and flicker every 1.2s.',
    ),
    BlackboxLoreLog(
      id: 'lore_10',
      unlockLevel: 20,
      title: 'BLACKBOX // LOG 10: BASTION FALL',
      depthTag: '-7,331M',
      transcript:
          'Past 7,000 meters, the ocean weighs seven hundred atmospheres. Even the Enforcer subs crack when forced into a 180px Sudden Death chasm.',
    ),
    BlackboxLoreLog(
      id: 'lore_11',
      unlockLevel: 22,
      title: 'BLACKBOX // LOG 11: WARDEN AWAKENS',
      depthTag: '-8,065M',
      transcript:
          'Signal Zero isn\'t a buoy. It\'s WARDEN-AI—an adaptive Specter Mk-IV neural pilot learning our dodge habits in real time.',
    ),
    BlackboxLoreLog(
      id: 'lore_12',
      unlockLevel: 24,
      title: 'BLACKBOX // LOG 12: EMP MINES',
      depthTag: '-8,799M',
      transcript:
          'WARDEN-AI predicted my starboard dodge and dropped an EMP Depth Charge 240px ahead. Dive Brake saved my thrusters—the mine detonated harmlessly below.',
    ),
    BlackboxLoreLog(
      id: 'lore_13',
      unlockLevel: 26,
      title: 'BLACKBOX // LOG 13: FAULT LINE',
      depthTag: '-9,532M',
      transcript:
          'Every sabotage pulse bends the molten seam between us. When both hulls fail within 200ms, the fault line collapses into one shared grave.',
    ),
    BlackboxLoreLog(
      id: 'lore_14',
      unlockLevel: 28,
      title: 'BLACKBOX // LOG 14: 19 HZ SIGNAL',
      depthTag: '-10,266M',
      transcript:
          'The 19 Hz resonance is coming from the Challenger Deep beacon itself. Someone built an extraction cradle at the bottom of the Earth.',
    ),
    BlackboxLoreLog(
      id: 'lore_15',
      unlockLevel: 30,
      title: 'BLACKBOX // LOG 15: CHALLENGER DEEP',
      depthTag: '-11,000M',
      transcript:
          '11,000 meters. Extraction Beacon locked. WARDEN-AI went silent on the final ping. The trench remembers every pilot who made it back.',
    ),
  ];

  static BlackboxLoreLog? byId(String id) {
    for (final log in allLogs) {
      if (log.id == id) return log;
    }
    return null;
  }
}
