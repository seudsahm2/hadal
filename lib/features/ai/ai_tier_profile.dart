import 'package:hadal/features/game/domain/pod_hull.dart';

/// 3-Tier Adaptive AI difficulty levels (`CREATIVE_AND_DATA_SPECS.md` §4).
enum WardenAiTier {
  tier1Scout(1),
  tier2Enforcer(2),
  tier3Warden(3);

  const WardenAiTier(this.tierNumber);

  final int tierNumber;

  static WardenAiTier fromNumber(int tier) {
    switch (tier) {
      case 1:
        return WardenAiTier.tier1Scout;
      case 2:
        return WardenAiTier.tier2Enforcer;
      default:
        return WardenAiTier.tier3Warden;
    }
  }
}

/// Immutable tuning profile for each WARDEN-AI tier.
class AiTierProfile {
  const AiTierProfile({
    required this.tier,
    required this.label,
    required this.assignedHull,
    required this.lookaheadPx,
    required this.reactionDelaySec,
    required this.oreGrazeIntent,
    required this.usesDiveBrakeVsEmp,
    required this.tracksHabitualLane,
  });

  final WardenAiTier tier;
  final String label;
  final PodHullId assignedHull;
  final double lookaheadPx;
  final double reactionDelaySec;
  final double oreGrazeIntent;
  final bool usesDiveBrakeVsEmp;
  final bool tracksHabitualLane;

  /// Tier 1 (Scout Drone — Levels 1–10): 180px lookahead, 420ms reaction, 35% graze.
  static const AiTierProfile tier1Scout = AiTierProfile(
    tier: WardenAiTier.tier1Scout,
    label: 'SCOUT DRONE',
    assignedHull: PodHullId.vesperaDart,
    lookaheadPx: 180.0,
    reactionDelaySec: 0.420,
    oreGrazeIntent: 0.35,
    usesDiveBrakeVsEmp: false,
    tracksHabitualLane: false,
  );

  /// Tier 2 (Enforcer Sub — Levels 11–20): 290px lookahead, 210ms reaction, 68% graze.
  static const AiTierProfile tier2Enforcer = AiTierProfile(
    tier: WardenAiTier.tier2Enforcer,
    label: 'ENFORCER SUB',
    assignedHull: PodHullId.aegisBastion,
    lookaheadPx: 290.0,
    reactionDelaySec: 0.210,
    oreGrazeIntent: 0.68,
    usesDiveBrakeVsEmp: true,
    tracksHabitualLane: false,
  );

  /// Tier 3 (WARDEN-AI — Levels 21–30 & Ranked): 410px lookahead, 85ms reaction, 92% graze.
  static const AiTierProfile tier3Warden = AiTierProfile(
    tier: WardenAiTier.tier3Warden,
    label: 'WARDEN-AI',
    assignedHull: PodHullId.specterMk4,
    lookaheadPx: 410.0,
    reactionDelaySec: 0.085,
    oreGrazeIntent: 0.92,
    usesDiveBrakeVsEmp: true,
    tracksHabitualLane: true,
  );

  static AiTierProfile of(WardenAiTier tier) {
    switch (tier) {
      case WardenAiTier.tier1Scout:
        return tier1Scout;
      case WardenAiTier.tier2Enforcer:
        return tier2Enforcer;
      case WardenAiTier.tier3Warden:
        return tier3Warden;
    }
  }
}
