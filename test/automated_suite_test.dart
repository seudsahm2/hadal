import 'package:flame_test/flame_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/flame/components/aether_ore_node.dart';
import 'package:hadal/features/game/flame/components/basalt_spire.dart';
import 'package:hadal/features/game/flame/components/jelly_swarm.dart';
import 'package:hadal/features/game/flame/components/thermal_vent.dart';
import 'package:hadal/features/game/flame/generators/seeded_trench_generator.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';
import 'package:hadal/features/game/presentation/hud/player_hud_overlay.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Automated Headless Flame & Contract Suite', () {
    test('Seeded trench determinism produces identical coordinates', () {
      final a = SeededTrenchGenerator(
        seed: 208901,
        leftWallX: 24.0,
        rightWallX: 366.0,
      );
      final b = SeededTrenchGenerator(
        seed: 208901,
        leftWallX: 24.0,
        rightWallX: 366.0,
      );

      for (var c = 0; c < 20; c++) {
        final ba = a.generateNextChunkBundle();
        final bb = b.generateNextChunkBundle();
        expect(ba.spires.length, bb.spires.length);
        for (var i = 0; i < ba.spires.length; i++) {
          expect(ba.spires[i].x, bb.spires[i].x);
          expect(ba.spires[i].y, bb.spires[i].y);
          expect(ba.spires[i].width, bb.spires[i].width);
          expect(ba.spires[i].height, bb.spires[i].height);
        }
      }
    });

    test('Sonar Ping & Sabotage Contract constants match balance specs', () {
      expect(GameConstants.sonarRevealDurationSeconds, 3.0);
      expect(GameConstants.sonarCooldownSeconds, 5.5);
      expect(GameConstants.sonarMaxRadiusPx, 320.0);
      expect(GameConstants.reactorBar1Threshold, 33.3);
      expect(GameConstants.reactorBar2Threshold, 66.6);
      expect(GameConstants.reactorBar3Threshold, 100.0);
      expect(GameConstants.basaltScrapeDamagePsi, 12.0);
      expect(GameConstants.basaltHeadOnDamagePsi, 28.0);
      expect(GameConstants.thermalVentDamagePsiPerSec, 18.0);
      expect(GameConstants.jellySwarmDamagePsi, 5.0);
      expect(GameConstants.jellySwarmSlowFactor, 0.45);
      expect(GameConstants.empDetonationDamagePsi, 22.0);
      expect(GameConstants.empThrusterDisableSec, 1.5);
    });

    testWithGame<HadalGame>(
      'Headless HadalGame verifies scrape (-12), head-on (-28), vent (-18/s), jelly (-5 + 45% slow)',
      () => HadalGame(podHull: PodHullId.vesperaDart),
      (game) async {
        // 1. Basalt Scrape (-12 PSI)
        final spire = BasaltSpire()
          ..configure(
            x: 150.0,
            y: game.playerPod.position.y - 10.0,
            width: 50.0,
            height: 80.0,
            tipBias: 0.5,
            isLeftAttached: null,
          );
        game.playerPod.onCollisionStart({}, spire);
        expect(game.currentHullPsi, closeTo(88.0, 0.01));

        // Clear i-frames, test Head-On Impact (-28 PSI)
        game.playerPod.invulnerableTimer = 0.0;
        final headOnSpire = BasaltSpire()
          ..configure(
            x: game.playerPod.position.x - 20.0,
            y: game.playerPod.position.y + 20.0,
            width: 40.0,
            height: 80.0,
            tipBias: 0.5,
            isLeftAttached: null,
          );
        game.playerPod.onCollisionStart({}, headOnSpire);
        expect(game.currentHullPsi, closeTo(60.0, 0.01));

        // 2. Thermal Vent (-18 PSI/s -> -9 PSI in 0.5s)
        game.trenchWorld.onThermalDrain?.call(
          GameConstants.thermalVentDamagePsiPerSec * 0.5,
        );
        expect(game.currentHullPsi, closeTo(51.0, 0.01));

        // 3. Jelly-Swarm (-5 PSI + 45% horizontal slow)
        final jelly = JellySwarm()
          ..configure(
            x: game.playerPod.position.x,
            y: game.playerPod.position.y,
            phaseOffset: 0.0,
          );
        expect(
          jelly.checkPodContact(
            game.playerPod.position.x,
            game.playerPod.position.y,
            13.0,
          ),
          isTrue,
        );
        game.playerPod.applyJellySlow();
        game.trenchWorld.onJellyHit?.call();
        expect(game.currentHullPsi, closeTo(46.0, 0.01));
        expect(game.playerPod.isSlowedByJelly, isTrue);
      },
    );

    testWithGame<HadalGame>(
      'Headless HadalGame verifies Ore Graze (+28 cap, +60 score) vs Direct (+14 cap, +25 score)',
      () => HadalGame(podHull: PodHullId.vesperaDart),
      (game) async {
        // Direct collection
        game.trenchWorld.onOreCollected?.call(isGraze: false);
        expect(game.currentReactorUnits, closeTo(14.0, 0.01));
        expect(game.currentScore, 25);

        // Graze Bonus
        game.trenchWorld.onOreCollected?.call(isGraze: true);
        expect(game.currentReactorUnits, closeTo(42.0, 0.01));
        expect(game.currentScore, 85);

        // Verify AetherOreNode + ThermalVent classes are exercised
        final ore = AetherOreNode()
          ..configure(x: 195.0, y: 500.0, grazeRadiusMultiplier: 1.15);
        expect(ore.evaluatePodProximity(195.0, 500.0, 13.0), 1);

        final vent = ThermalVent()
          ..configure(
            x: 24.0,
            y: 600.0,
            isLeftWall: true,
            initialPhaseOffset: 2.9,
          );
        expect(vent.phase, ThermalVentPhase.active);
      },
    );

    testWithGame<HadalGame>(
      'Headless HadalGame halts immediately into Hull Breach when hullPsi <= 0',
      () => HadalGame(),
      (game) async {
        game.debugSetHullPsi(0.0);
        expect(game.playerPod.isHalted, isTrue);
        expect(game.playerPod.vy, 0.0);
        for (var i = 0; i < 5; i++) {
          game.update(0.05);
        }
        expect(game.isBreached, isTrue);

        final frozenY = game.playerPod.position.y;
        game.update(0.05);
        expect(game.playerPod.position.y, frozenY);
      },
    );

    testWidgets(
      'DEV Tactical Inspector opens in debug mode with all 5 triggers',
      (tester) async {
        var filled = false;
        var set10 = false;
        var spawned = false;
        var toggledAi = false;
        var jumped = false;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: PlayerHudOverlay(
                  onAbort: () {},
                  onRedeploy: () {},
                  onThrustAxisChanged: (_) {},
                  onBrakeChanged: (_) {},
                  onBoostChanged: (_) {},
                  onDebugFillCapacitor: () => filled = true,
                  onDebugSetHull10: () => set10 = true,
                  onDebugSpawnAllHazards: () => spawned = true,
                  onDebugToggleAutoPilot: () => toggledAi = true,
                  onDebugJumpDepth: () => jumped = true,
                ),
              ),
            ),
          ),
        );

        expect(find.text('DEV'), findsOneWidget);
        await tester.tap(find.text('DEV'));
        await tester.pumpAndSettle();

        expect(find.text('FILL CAPACITOR (100%)'), findsOneWidget);
        expect(find.text('SET HULL 10%'), findsOneWidget);
        expect(find.text('SPAWN ALL HAZARDS'), findsOneWidget);
        expect(find.text('TOGGLE AUTO-PILOT'), findsOneWidget);
        expect(find.text('JUMP DEPTH +2000M'), findsOneWidget);

        await tester.tap(find.text('FILL CAPACITOR (100%)'));
        await tester.pumpAndSettle();
        expect(filled, isTrue);

        await tester.tap(find.text('DEV'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('SET HULL 10%'));
        await tester.pumpAndSettle();
        expect(set10, isTrue);

        await tester.tap(find.text('DEV'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('SPAWN ALL HAZARDS'));
        await tester.pumpAndSettle();
        expect(spawned, isTrue);

        await tester.tap(find.text('DEV'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('TOGGLE AUTO-PILOT'));
        await tester.pumpAndSettle();
        expect(toggledAi, isTrue);

        await tester.tap(find.text('DEV'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('JUMP DEPTH +2000M'));
        await tester.pumpAndSettle();
        expect(jumped, isTrue);

        // Confirm MatchPhase enum is reachable (descending, suddenDeath, hullBreach, victory)
        expect(MatchPhase.values.length, 4);
      },
    );
  });
}
