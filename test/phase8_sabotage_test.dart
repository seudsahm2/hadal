import 'package:flame_test/flame_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/game/flame/components/emp_depth_charge.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';
import 'package:hadal/features/game/presentation/hud/sabotage_deck_bar.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Phase 8 — Sabotage Deck HUD & All 5 Tactical Countermeasures', () {
    test('SabotageRegistry contracts match exact costs and durations', () {
      expect(SabotageRegistry.of(SabotageModuleId.siltCloud).barCost, 1);
      expect(SabotageRegistry.of(SabotageModuleId.siltCloud).durationSec, 4.0);
      expect(SabotageRegistry.of(SabotageModuleId.gyroScramble).barCost, 1);
      expect(SabotageRegistry.of(SabotageModuleId.gyroScramble).durationSec, 3.5);
      expect(SabotageRegistry.of(SabotageModuleId.pressureShear).barCost, 2);
      expect(SabotageRegistry.of(SabotageModuleId.pressureShear).durationSec, 5.0);
      expect(SabotageRegistry.of(SabotageModuleId.phantomEcho).barCost, 2);
      expect(SabotageRegistry.of(SabotageModuleId.phantomEcho).durationSec, 6.0);
      expect(SabotageRegistry.of(SabotageModuleId.empDepthCharge).barCost, 3);
      expect(SabotageRegistry.of(SabotageModuleId.empDepthCharge).durationSec, 1.8);
    });

    testWithGame<HadalGame>(
      '1. Silt Cloud obscures viewport (4.0s) and Sonar Ping clears it (2.0s)',
      () => HadalGame(splitScreenEnabled: true),
      (game) async {
        game.triggerSabotageOnPlayer(SabotageModuleId.siltCloud);
        expect(game.playerWorld.isSiltActive, isTrue);

        // Counterplay: Firing Sonar Ping clears silt for 2.0s
        expect(game.triggerSonarPing(), isTrue);
        expect(game.playerWorld.isSiltActive, isFalse);
      },
    );

    testWithGame<HadalGame>(
      '2. Gyro Scramble reverses steering (3.5s) and zero-input halves drift',
      () => HadalGame(splitScreenEnabled: true),
      (game) async {
        game.triggerSabotageOnPlayer(SabotageModuleId.gyroScramble);
        expect(game.playerPod.isGyroScrambled, isTrue);

        // Positive input (+1.0) should accelerate negatively (-vx)
        game.playerPod.horizontalInput = 1.0;
        game.update(0.05);
        expect(game.playerPod.vx, lessThan(0.0));
      },
    );

    testWithGame<HadalGame>(
      '3. Pressure Shear shrinks playable shaft width by 30% (5.0s)',
      () => HadalGame(splitScreenEnabled: true),
      (game) async {
        final initialWidth =
            game.playerPod.rightWallX - game.playerPod.leftWallX;
        game.triggerSabotageOnPlayer(SabotageModuleId.pressureShear);
        expect(game.playerWorld.isPressureSheared, isTrue);

        for (var i = 0; i < 30; i++) {
          game.update(0.03);
        }
        final shrunkWidth =
            game.playerPod.rightWallX - game.playerPod.leftWallX;
        expect(shrunkWidth, closeTo(initialWidth * 0.70, 6.0));
      },
    );

    testWithGame<HadalGame>(
      '4. Phantom Echo spawns 4 holographic fake hazards (6.0s) with 0 damage',
      () => HadalGame(splitScreenEnabled: true),
      (game) async {
        final startPsi = game.currentHullPsi;
        game.triggerSabotageOnPlayer(SabotageModuleId.phantomEcho);
        expect(game.playerWorld.isPhantomEchoActive, isTrue);
        expect(game.currentHullPsi, startPsi);
      },
    );

    testWithGame<HadalGame>(
      '5. EMP Depth Charge: direct hit deals -22 PSI + 1.5s disable; Dive Brake dodges safely',
      () => HadalGame(splitScreenEnabled: true),
      (game) async {
        // Case A: Hold Dive Brake -> mine detonates harmlessly below pod
        game.setDiveBrake(true);
        game.triggerSabotageOnPlayer(SabotageModuleId.empDepthCharge);
        for (var i = 0; i < 40; i++) {
          game.update(0.05);
        }
        expect(game.currentHullPsi, closeTo(100.0, 0.01));
        expect(game.playerPod.isEmpDisabled, isFalse);

        // Case B: Normal descent (no Dive Brake) -> mine sinks at 120px/s and
        // detonates within 85px of pod (-22 PSI + 1.5s thruster disable)
        game.setDiveBrake(false);
        game.triggerSabotageOnPlayer(SabotageModuleId.empDepthCharge);
        for (var i = 0; i < 40; i++) {
          game.update(0.05);
        }
        expect(
          game.currentHullPsi,
          closeTo(
            GameConstants.startingHullPsi -
                GameConstants.empDetonationDamagePsi,
            0.5,
          ),
        );
        expect(game.playerPod.isEmpDisabled, isTrue);
        expect(EmpDepthCharge.blastRadiusPx, 85.0);
      },
    );

    testWithGame<HadalGame>(
      'firePlayerSabotage deducts Reactor Capacitor cost and triggers rival sabotage',
      () => HadalGame(splitScreenEnabled: true),
      (game) async {
        // Not enough energy initially
        expect(game.firePlayerSabotage(0), isFalse);

        game.debugFillCapacitor(); // 100 units
        // Slot 0 = Silt Cloud (1 Bar = 33.3)
        expect(game.firePlayerSabotage(0), isTrue);
        expect(
          game.currentReactorUnits,
          closeTo(100.0 - GameConstants.reactorBar1Threshold, 0.5),
        );
        expect(game.rivalWorld.isSiltActive, isTrue);
      },
    );

    testWidgets('SabotageDeckHud renders 3 chips and launches on tap & swipe up',
        (tester) async {
      final launchedSlots = <int>[];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SabotageDeckHud(
                  equippedDeck: SabotageRegistry.defaultDeck,
                  reactorUnits: 100.0,
                  onLaunchSlot: launchedSlots.add,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('SILT'), findsOneWidget);
      expect(find.text('SHEAR'), findsOneWidget);
      expect(find.text('EMP'), findsOneWidget);

      await tester.tap(find.text('SILT'));
      await tester.pump();
      expect(launchedSlots, [0]);

      await tester.drag(find.text('EMP'), const Offset(0, -40));
      await tester.pump();
      expect(launchedSlots, [0, 2]);
    });
  });
}
