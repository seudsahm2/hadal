import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/flame/components/aether_ore_node.dart';
import 'package:hadal/features/game/flame/components/bathysphere_pod.dart';
import 'package:hadal/features/game/flame/components/jelly_swarm.dart';
import 'package:hadal/features/game/flame/components/thermal_vent.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('Phase 4 — Hull PSI, Aether-Ore Graze, Thermal Vents & Jelly-Swarms', () {
    test('AetherOreNode awards Graze Bonus (2x) when skimming outer ring without core hit', () {
      final ore = AetherOreNode()
        ..configure(x: 100.0, y: 200.0, grazeRadiusMultiplier: 1.0);

      // Approach outer graze ring (~30px away from center)
      expect(ore.evaluatePodProximity(130.0, 200.0, 13.0), 0);
      expect(ore.enteredGrazeRing, isTrue);

      // Exit outer graze ring without touching core -> triggers Graze Bonus (2)
      expect(ore.evaluatePodProximity(160.0, 240.0, 13.0), 2);
      expect(ore.grazed, isTrue);
      expect(ore.collected, isFalse);
    });

    test('AetherOreNode awards Direct Collect (1) on core hit', () {
      final ore = AetherOreNode()
        ..configure(x: 100.0, y: 200.0, grazeRadiusMultiplier: 1.0);

      expect(ore.evaluatePodProximity(102.0, 202.0, 13.0), 1);
      expect(ore.collected, isTrue);
    });

    test('ThermalVent cycles dormant -> telegraph -> active and detects plume overlap', () {
      final vent = ThermalVent()
        ..configure(
          x: 24.0,
          y: 300.0,
          isLeftWall: true,
          initialPhaseOffset: 0.0,
        );

      expect(vent.phase, ThermalVentPhase.dormant);
      expect(vent.overlapsActivePlume(80.0, 314.0, 13.0, 28.0), isFalse);

      // Advance past 1.6s dormant + 1.2s telegraph into active
      vent.update(0.05);
      for (var i = 0; i < 60; i++) {
        vent.update(0.05);
      }
      expect(vent.phase, ThermalVentPhase.active);
      expect(vent.overlapsActivePlume(80.0, 314.0, 13.0, 28.0), isTrue);
    });

    test('JellySwarm applies 45% slow for 2.5s on pod contact', () async {
      final jelly = JellySwarm()
        ..configure(x: 195.0, y: 200.0, phaseOffset: 0.0);
      final pod = BathyspherePod(
        hullStats: PodHullStats.vesperaDart,
        leftWallX: 24.0,
        rightWallX: 366.0,
      );
      await pod.onLoad();

      expect(jelly.checkPodContact(195.0, 200.0, 13.0), isTrue);
      pod.applyJellySlow();
      expect(pod.isSlowedByJelly, isTrue);
      expect(
        pod.jellySlowTimer,
        closeTo(GameConstants.jellySwarmSlowDurationSec, 0.01),
      );
    });

    test('0% PSI Hull Breach halts descent and emits MatchPhase.hullBreach',
        () async {
      MatchPhase? latestPhase;
      int? latestHull;
      final game = HadalGame(
        splitScreenEnabled: false,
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
          latestPhase = phase;
          latestHull = hullPsi;
        },
      );
      await game.onLoad();

      // Deal lethal thermal drain to reach 0% PSI
      game.trenchWorld.onThermalDrain?.call(120.0);

      expect(game.isBreached, isTrue);
      expect(game.currentHullPsi, 0.0);
      expect(game.playerPod.isHalted, isTrue);
      expect(game.playerPod.vy, 0.0);
      expect(latestPhase, MatchPhase.hullBreach);
      expect(latestHull, 0);

      // Subsequent updates must keep pod halted
      final haltedY = game.playerPod.position.y;
      game.playerPod.update(0.016);
      expect(game.playerPod.position.y, haltedY);
    });
  });
}
