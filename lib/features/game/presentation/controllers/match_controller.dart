import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';

/// Throttled Riverpod state bridge between Flame's 120 Hz loop and Flutter HUD.
class MatchController extends Notifier<MatchState> {
  @override
  MatchState build() => const MatchState();

  void resetForRun({
    MatchMode mode = MatchMode.skirmish,
    PodHullId podHull = PodHullId.vesperaDart,
  }) {
    state = MatchState(mode: mode, podHull: podHull);
  }

  /// Called from Flame when discrete HUD telemetry changes.
  void syncTelemetry({
    required MatchPhase phase,
    required int depthMeters,
    required int hullPsi,
    required double reactorUnits,
    required int score,
    required int grazeCount,
    required double descentSpeedPxPerSec,
    required bool isBraking,
    required bool isBoosting,
    required bool isSlowedByJelly,
    required bool isOverheated,
    bool autoPilotEnabled = false,
    double sonarCooldownRemaining = 0.0,
    bool isSonarLeakingPosition = false,
    int rivalHullPsi = 100,
    int rivalDepthMeters = 1000,
    bool rivalSonarRevealActive = false,
    int rivalCapacitorBars = 0,
    String rivalLaneLabel = 'CENTER',
    bool isSiltActive = false,
    bool isGyroScrambled = false,
    bool isPressureSheared = false,
    bool isPhantomEchoActive = false,
    bool isEmpDisabled = false,
    double matchTimeRemainingSec = GameConstants.defaultTimedSprintSeconds,
    double suddenDeathRemainingSec = GameConstants.suddenDeathDurationSeconds,
    int rivalScore = 0,
    String matchOutcomeReason = '',
    String rivalLabel = 'WARDEN-AI',
    int sabotagesFired = 0,
    int sonarPings = 0,
    int eloDelta = 0,
    int aiTier = 3,
    bool isRivalSignalInterference = false,
  }) {
    final roundedSpeed = descentSpeedPxPerSec.roundToDouble();
    final roundedReactor = reactorUnits.floorToDouble();
    final roundedCooldown = (sonarCooldownRemaining * 10).ceil() / 10.0;
    final roundedMatchTime = matchTimeRemainingSec.ceilToDouble();
    final roundedSdTime = (suddenDeathRemainingSec * 10).ceil() / 10.0;

    if (state.phase == phase &&
        state.depthMeters == depthMeters &&
        state.hullPsi == hullPsi &&
        state.reactorUnits == roundedReactor &&
        state.score == score &&
        state.grazeCount == grazeCount &&
        state.descentSpeedPxPerSec == roundedSpeed &&
        state.isBraking == isBraking &&
        state.isBoosting == isBoosting &&
        state.isSlowedByJelly == isSlowedByJelly &&
        state.isOverheated == isOverheated &&
        state.autoPilotEnabled == autoPilotEnabled &&
        state.sonarCooldownRemaining == roundedCooldown &&
        state.isSonarLeakingPosition == isSonarLeakingPosition &&
        state.rivalHullPsi == rivalHullPsi &&
        state.rivalDepthMeters == rivalDepthMeters &&
        state.rivalSonarRevealActive == rivalSonarRevealActive &&
        state.rivalCapacitorBars == rivalCapacitorBars &&
        state.rivalLaneLabel == rivalLaneLabel &&
        state.isSiltActive == isSiltActive &&
        state.isGyroScrambled == isGyroScrambled &&
        state.isPressureSheared == isPressureSheared &&
        state.isPhantomEchoActive == isPhantomEchoActive &&
        state.isEmpDisabled == isEmpDisabled &&
        state.matchTimeRemainingSec == roundedMatchTime &&
        state.suddenDeathRemainingSec == roundedSdTime &&
        state.rivalScore == rivalScore &&
        state.matchOutcomeReason == matchOutcomeReason &&
        state.rivalLabel == rivalLabel &&
        state.sabotagesFired == sabotagesFired &&
        state.sonarPings == sonarPings &&
        state.eloDelta == eloDelta &&
        state.aiTier == aiTier &&
        state.isRivalSignalInterference == isRivalSignalInterference) {
      return;
    }

    state = state.copyWith(
      phase: phase,
      depthMeters: depthMeters,
      hullPsi: hullPsi,
      reactorUnits: roundedReactor,
      score: score,
      grazeCount: grazeCount,
      descentSpeedPxPerSec: roundedSpeed,
      isBraking: isBraking,
      isBoosting: isBoosting,
      isSlowedByJelly: isSlowedByJelly,
      isOverheated: isOverheated,
      autoPilotEnabled: autoPilotEnabled,
      sonarCooldownRemaining: roundedCooldown,
      isSonarLeakingPosition: isSonarLeakingPosition,
      rivalHullPsi: rivalHullPsi,
      rivalDepthMeters: rivalDepthMeters,
      rivalSonarRevealActive: rivalSonarRevealActive,
      rivalCapacitorBars: rivalCapacitorBars,
      rivalLaneLabel: rivalLaneLabel,
      isSiltActive: isSiltActive,
      isGyroScrambled: isGyroScrambled,
      isPressureSheared: isPressureSheared,
      isPhantomEchoActive: isPhantomEchoActive,
      isEmpDisabled: isEmpDisabled,
      matchTimeRemainingSec: roundedMatchTime,
      suddenDeathRemainingSec: roundedSdTime,
      rivalScore: rivalScore,
      matchOutcomeReason: matchOutcomeReason,
      rivalLabel: rivalLabel,
      sabotagesFired: sabotagesFired,
      sonarPings: sonarPings,
      eloDelta: eloDelta,
      aiTier: aiTier,
      isRivalSignalInterference: isRivalSignalInterference,
    );
  }
}

final matchControllerProvider =
    NotifierProvider<MatchController, MatchState>(MatchController.new);
