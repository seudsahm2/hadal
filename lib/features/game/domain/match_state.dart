import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';

/// Active lifecycle phase of a trench descent match.
enum MatchPhase {
  descending,
  suddenDeath,
  hullBreach,
  victory,
}

/// Immutable HUD-facing match snapshot.
///
/// Flame owns the 120 Hz physics loop; `MatchController` only publishes
/// discrete/throttled changes here so Flutter HUD overlays never rebuild at 120 Hz.
class MatchState {
  const MatchState({
    this.mode = MatchMode.skirmish,
    this.phase = MatchPhase.descending,
    this.podHull = PodHullId.vesperaDart,
    this.depthMeters = 1000,
    this.hullPsi = 100,
    this.reactorUnits = 0,
    this.score = 0,
    this.grazeCount = 0,
    this.descentSpeedPxPerSec = GameConstants.baseDescentSpeedPxPerSec,
    this.isBraking = false,
    this.isBoosting = false,
    this.isSlowedByJelly = false,
    this.isOverheated = false,
    this.autoPilotEnabled = false,
    this.sonarCooldownRemaining = 0.0,
    this.isSonarLeakingPosition = false,
    this.rivalHullPsi = 100,
    this.rivalDepthMeters = 1000,
    this.rivalLabel = 'WARDEN-AI',
    this.rivalSonarRevealActive = false,
    this.rivalCapacitorBars = 0,
    this.rivalLaneLabel = 'CENTER',
    this.isSiltActive = false,
    this.isGyroScrambled = false,
    this.isPressureSheared = false,
    this.isPhantomEchoActive = false,
    this.isEmpDisabled = false,
    this.matchTimeRemainingSec = GameConstants.defaultTimedSprintSeconds,
    this.suddenDeathRemainingSec = GameConstants.suddenDeathDurationSeconds,
    this.rivalScore = 0,
    this.matchOutcomeReason = '',
    this.sabotagesFired = 0,
    this.sonarPings = 0,
    this.eloDelta = 0,
    this.aiTier = 3,
    this.isRivalSignalInterference = false,
    this.gravityDirection = 1.0,
  });

  final MatchMode mode;
  final MatchPhase phase;
  final PodHullId podHull;
  final int depthMeters;
  final int hullPsi;
  final double reactorUnits;
  final int score;
  final int grazeCount;
  final double descentSpeedPxPerSec;
  final bool isBraking;
  final bool isBoosting;
  final bool isSlowedByJelly;
  final bool isOverheated;
  final bool autoPilotEnabled;
  final double sonarCooldownRemaining;
  final bool isSonarLeakingPosition;
  final int rivalHullPsi;
  final int rivalDepthMeters;
  final String rivalLabel;
  final bool rivalSonarRevealActive;
  final int rivalCapacitorBars;
  final String rivalLaneLabel;
  final bool isSiltActive;
  final bool isGyroScrambled;
  final bool isPressureSheared;
  final bool isPhantomEchoActive;
  final bool isEmpDisabled;
  final double matchTimeRemainingSec;
  final double suddenDeathRemainingSec;
  final int rivalScore;
  final String matchOutcomeReason;
  final int sabotagesFired;
  final int sonarPings;
  final int eloDelta;
  final int aiTier;
  final bool isRivalSignalInterference;

  /// `+1.0` normal downward descent; `-1.0` reserved for v3.0 Gravity Inversion Zones.
  final double gravityDirection;

  int get capacitorBars {
    if (reactorUnits >= GameConstants.reactorBar3Threshold) return 3;
    if (reactorUnits >= GameConstants.reactorBar2Threshold) return 2;
    if (reactorUnits >= GameConstants.reactorBar1Threshold) return 1;
    return 0;
  }

  MatchState copyWith({
    MatchMode? mode,
    MatchPhase? phase,
    PodHullId? podHull,
    int? depthMeters,
    int? hullPsi,
    double? reactorUnits,
    int? score,
    int? grazeCount,
    double? descentSpeedPxPerSec,
    bool? isBraking,
    bool? isBoosting,
    bool? isSlowedByJelly,
    bool? isOverheated,
    bool? autoPilotEnabled,
    double? sonarCooldownRemaining,
    bool? isSonarLeakingPosition,
    int? rivalHullPsi,
    int? rivalDepthMeters,
    String? rivalLabel,
    bool? rivalSonarRevealActive,
    int? rivalCapacitorBars,
    String? rivalLaneLabel,
    bool? isSiltActive,
    bool? isGyroScrambled,
    bool? isPressureSheared,
    bool? isPhantomEchoActive,
    bool? isEmpDisabled,
    double? matchTimeRemainingSec,
    double? suddenDeathRemainingSec,
    int? rivalScore,
    String? matchOutcomeReason,
    int? sabotagesFired,
    int? sonarPings,
    int? eloDelta,
    int? aiTier,
    bool? isRivalSignalInterference,
    double? gravityDirection,
  }) {
    return MatchState(
      mode: mode ?? this.mode,
      phase: phase ?? this.phase,
      podHull: podHull ?? this.podHull,
      depthMeters: depthMeters ?? this.depthMeters,
      hullPsi: hullPsi ?? this.hullPsi,
      reactorUnits: reactorUnits ?? this.reactorUnits,
      score: score ?? this.score,
      grazeCount: grazeCount ?? this.grazeCount,
      descentSpeedPxPerSec: descentSpeedPxPerSec ?? this.descentSpeedPxPerSec,
      isBraking: isBraking ?? this.isBraking,
      isBoosting: isBoosting ?? this.isBoosting,
      isSlowedByJelly: isSlowedByJelly ?? this.isSlowedByJelly,
      isOverheated: isOverheated ?? this.isOverheated,
      autoPilotEnabled: autoPilotEnabled ?? this.autoPilotEnabled,
      sonarCooldownRemaining:
          sonarCooldownRemaining ?? this.sonarCooldownRemaining,
      isSonarLeakingPosition:
          isSonarLeakingPosition ?? this.isSonarLeakingPosition,
      rivalHullPsi: rivalHullPsi ?? this.rivalHullPsi,
      rivalDepthMeters: rivalDepthMeters ?? this.rivalDepthMeters,
      rivalLabel: rivalLabel ?? this.rivalLabel,
      rivalSonarRevealActive:
          rivalSonarRevealActive ?? this.rivalSonarRevealActive,
      rivalCapacitorBars: rivalCapacitorBars ?? this.rivalCapacitorBars,
      rivalLaneLabel: rivalLaneLabel ?? this.rivalLaneLabel,
      isSiltActive: isSiltActive ?? this.isSiltActive,
      isGyroScrambled: isGyroScrambled ?? this.isGyroScrambled,
      isPressureSheared: isPressureSheared ?? this.isPressureSheared,
      isPhantomEchoActive: isPhantomEchoActive ?? this.isPhantomEchoActive,
      isEmpDisabled: isEmpDisabled ?? this.isEmpDisabled,
      matchTimeRemainingSec:
          matchTimeRemainingSec ?? this.matchTimeRemainingSec,
      suddenDeathRemainingSec:
          suddenDeathRemainingSec ?? this.suddenDeathRemainingSec,
      rivalScore: rivalScore ?? this.rivalScore,
      matchOutcomeReason: matchOutcomeReason ?? this.matchOutcomeReason,
      sabotagesFired: sabotagesFired ?? this.sabotagesFired,
      sonarPings: sonarPings ?? this.sonarPings,
      eloDelta: eloDelta ?? this.eloDelta,
      aiTier: aiTier ?? this.aiTier,
      isRivalSignalInterference:
          isRivalSignalInterference ?? this.isRivalSignalInterference,
      gravityDirection: gravityDirection ?? this.gravityDirection,
    );
  }
}
