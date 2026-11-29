import 'package:flame/game.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/router.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/features/ai/ai_tier_profile.dart';
import 'package:hadal/features/campaign/domain/campaign_level.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';
import 'package:hadal/features/game/presentation/controllers/match_controller.dart';
import 'package:hadal/features/game/presentation/hud/opponent_hud_overlay.dart';
import 'package:hadal/features/game/presentation/hud/player_hud_overlay.dart';
import 'package:hadal/features/monetization/ads/ad_service.dart';
import 'package:hadal/features/monetization/presentation/transmission_relay_modal.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/realtime_duel_channel.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Active Trench Deployment viewport host.
///
/// Mounts `HadalGame` with horizontal drag-to-steer and `PlayerHudOverlay`
/// diegetic cockpit controls.
class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key, this.deploymentArgs});

  final TrenchDeploymentArgs? deploymentArgs;

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  late final HadalGame _game;
  RealtimeDuelSession? _realtimeSession;
  bool _recordedOutcome = false;
  bool _usedEmergencyPatch = false;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(playerProfileProvider);
    final ranked = widget.deploymentArgs?.rankedAssignment;
    final levelNum = widget.deploymentArgs?.campaignLevel;
    final campaignSpec = levelNum != null
        ? CampaignLevelSpec.byNumber(levelNum)
        : null;

    if (ranked != null && !ranked.isBotFallback) {
      final uid =
          HadalSupabaseClient.instance.clientOrNull?.auth.currentUser?.id ??
          'local-pilot';
      _realtimeSession = RealtimeDuelSession(
        matchId: ranked.matchId,
        localUserId: uid,
      )..start();
    }

    Future.microtask(() {
      if (mounted) {
        ref.read(matchControllerProvider.notifier).resetForRun(
              podHull: profile.selectedPodHull,
            );
      }
    });
    _game = HadalGame(
      seed: ranked?.mapSeed ?? campaignSpec?.seed ?? 208901,
      podHull: profile.selectedPodHull,
      rivalHull: ranked?.rivalPodHull,
      aiTier: ranked?.aiTier ?? campaignSpec?.aiTier ?? WardenAiTier.tier3Warden,
      equippedDeck: profile.equippedDeck,
      realtimeSession: _realtimeSession,
      onTelemetrySync: ({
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
        double matchTimeRemainingSec = 90.0,
        double suddenDeathRemainingSec = 0.0,
        int rivalScore = 0,
        String matchOutcomeReason = '',
        String rivalLabel = 'WARDEN-AI',
        int sabotagesFired = 0,
        int sonarPings = 0,
        int eloDelta = 0,
        int aiTier = 3,
        bool isRivalSignalInterference = false,
      }) {
        if (!mounted) return;
        if (!_recordedOutcome &&
            (phase == MatchPhase.victory || phase == MatchPhase.hullBreach)) {
          _recordedOutcome = true;
          Future.microtask(() {
            if (!mounted) return;
            ref.read(playerProfileProvider.notifier).recordMatchOutcome(
                  isVictory: phase == MatchPhase.victory,
                  score: score,
                  eloDelta: eloDelta,
                  campaignLevel: widget.deploymentArgs?.campaignLevel,
                );
          });
        }
        ref.read(matchControllerProvider.notifier).syncTelemetry(
              phase: phase,
              depthMeters: depthMeters,
              hullPsi: hullPsi,
              reactorUnits: reactorUnits,
              score: score,
              grazeCount: grazeCount,
              descentSpeedPxPerSec: descentSpeedPxPerSec,
              isBraking: isBraking,
              isBoosting: isBoosting,
              isSlowedByJelly: isSlowedByJelly,
              isOverheated: isOverheated,
              autoPilotEnabled: autoPilotEnabled,
              sonarCooldownRemaining: sonarCooldownRemaining,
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
              matchTimeRemainingSec: matchTimeRemainingSec,
              suddenDeathRemainingSec: suddenDeathRemainingSec,
              rivalScore: rivalScore,
              matchOutcomeReason: matchOutcomeReason,
              rivalLabel: rivalLabel,
              sabotagesFired: sabotagesFired,
              sonarPings: sonarPings,
              eloDelta: eloDelta,
              aiTier: aiTier,
              isRivalSignalInterference: isRivalSignalInterference,
            );
      },
    );
  }

  @override
  void dispose() {
    _realtimeSession?.dispose();
    super.dispose();
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    // Map delta X (~16px swipe sensitivity) to normalized [-1.0, 1.0] thrust.
    final axis = (details.delta.dx / 10.0).clamp(-1.0, 1.0);
    _game.setHorizontalInput(axis);
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    _game.setHorizontalInput(0.0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HadalColors.abyssalVoidTop,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: _handleHorizontalDragUpdate,
            onHorizontalDragEnd: _handleHorizontalDragEnd,
            onHorizontalDragCancel: () => _game.setHorizontalInput(0.0),
            child: GameWidget(game: _game),
          ),
          const OpponentHudOverlay(),
          PlayerHudOverlay(
            onAbort: () {
              final nav = Navigator.of(context);
              final hasNoAds = ref.read(playerProfileProvider).hasNoAdsLicense;
              if (_game.isMatchOver) {
                TransmissionRelayModal.showIfEligible(
                  context,
                  hasNoAdsLicense: hasNoAds,
                  isCampaignStage: widget.deploymentArgs?.campaignLevel != null,
                  onComplete: () => nav.pop(),
                );
              } else {
                nav.pop();
              }
            },
            onRedeploy: () {
              final nav = Navigator.of(context);
              final hasNoAds = ref.read(playerProfileProvider).hasNoAdsLicense;
              TransmissionRelayModal.showIfEligible(
                context,
                hasNoAdsLicense: hasNoAds,
                isCampaignStage: widget.deploymentArgs?.campaignLevel != null,
                onComplete: () => nav.pushReplacementNamed(
                  AppRoutes.trenchDeployment,
                  arguments: widget.deploymentArgs,
                ),
              );
            },
            onEmergencyHullPatch:
                (!_usedEmergencyPatch &&
                    widget.deploymentArgs?.rankedAssignment == null)
                ? () async {
                    final ok = await HadalAdService.instance.showRewardedAd(
                      RewardedPlacement.emergencyHullPatch,
                    );
                    if (!mounted || !ok) return;
                    setState(() => _usedEmergencyPatch = true);
                    _game.reviveWithEmergencyPatch(psi: 40.0);
                  }
                : null,
            onDoubleSalvage: () async {
              final ok = await HadalAdService.instance.showRewardedAd(
                RewardedPlacement.doubleSalvageExtraction,
              );
              if (!mounted || !ok) return;
              await ref
                  .read(playerProfileProvider.notifier)
                  .grantBonusShards(65);
            },
            onThrustAxisChanged: _game.setHorizontalInput,
            onBrakeChanged: _game.setDiveBrake,
            onBoostChanged: _game.setDiveBoost,
            onSonarPing: _game.triggerSonarPing,
            onLaunchSabotageSlot: _game.firePlayerSabotage,
            onDebugFillCapacitor: _game.debugFillCapacitor,
            onDebugSetHull10: () => _game.debugSetHullPsi(10.0),
            onDebugSpawnAllHazards: _game.debugSpawnAllHazards,
            onDebugToggleAutoPilot: _game.debugToggleAutoPilot,
            onDebugJumpDepth: () => _game.debugJumpDepth(2000.0),
            onDebugTriggerSabotageOnPlayer: (id) =>
                _game.triggerSabotageOnPlayer(id),
            onDebugForceSimultaneousBreach: _game.debugForceSimultaneousBreach,
            onDebugFastForwardExtraction: _game.debugFastForwardExtraction,
            onDebugSelectAiTier: (tier) =>
                _game.setAiTier(WardenAiTier.fromNumber(tier)),
          ),
        ],
      ),
    );
  }
}
