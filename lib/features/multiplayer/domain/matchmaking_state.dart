import 'package:hadal/features/ai/ai_tier_profile.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';

enum MatchmakingStatus {
  idle,
  authenticating,
  searching,
  matched,
  cancelled,
}

/// Authoritative match assignment returned by `matchmake-elo` or offline fallback.
class RankedMatchAssignment {
  const RankedMatchAssignment({
    required this.matchId,
    required this.mapSeed,
    required this.rivalCallsign,
    required this.rivalPodHull,
    required this.rivalElo,
    required this.isBotFallback,
    required this.aiTier,
  });

  final String matchId;
  final int mapSeed;
  final String rivalCallsign;
  final PodHullId rivalPodHull;
  final int rivalElo;
  final bool isBotFallback;
  final WardenAiTier aiTier;

  factory RankedMatchAssignment.fromEdgePayload(
    Map<String, dynamic> json, {
    required int playerElo,
  }) {
    final rival = json['rivalProfile'] as Map<String, dynamic>? ?? const {};
    final podStr = rival['selected_pod_id']?.toString() ?? 'pod_aegis_bastion';
    final rivalHull = PodHullId.values.firstWhere(
      (e) => e.id == podStr,
      orElse: () => PodHullId.aegisBastion,
    );
    final rivalElo = (rival['elo_rating'] as num?)?.toInt() ?? playerElo;
    return RankedMatchAssignment(
      matchId: json['matchId']?.toString() ?? 'local-match',
      mapSeed: (json['mapSeed'] as num?)?.toInt() ?? 208901,
      rivalCallsign: rival['callsign']?.toString() ?? 'WARDEN-AI',
      rivalPodHull: rivalHull,
      rivalElo: rivalElo,
      isBotFallback: json['isBotFallback'] as bool? ?? true,
      aiTier: tierForElo(playerElo),
    );
  }

  static WardenAiTier tierForElo(int elo) {
    if (elo < 1050) return WardenAiTier.tier1Scout;
    if (elo < 1250) return WardenAiTier.tier2Enforcer;
    return WardenAiTier.tier3Warden;
  }
}

class MatchmakingState {
  const MatchmakingState({
    this.status = MatchmakingStatus.idle,
    this.elapsedSec = 0,
    this.eloWindow = baseEloWindow,
    this.assignment,
    this.isOfflineMode = true,
  });

  static const int baseEloWindow = 150;
  static const int widenStepElo = 50;
  static const int widenIntervalSec = 5;
  static const int botFallbackTimeoutSec = 15;

  final MatchmakingStatus status;
  final int elapsedSec;
  final int eloWindow;
  final RankedMatchAssignment? assignment;
  final bool isOfflineMode;

  /// Exact ±150 ELO widening by +50 every 5s (`CREATIVE_AND_DATA_SPECS.md`).
  static int computeEloWindow(int waitSeconds) {
    final safeWait = waitSeconds < 0 ? 0 : waitSeconds;
    return baseEloWindow + (safeWait ~/ widenIntervalSec) * widenStepElo;
  }
}
