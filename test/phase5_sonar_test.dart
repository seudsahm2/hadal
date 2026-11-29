import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('Phase 5 — Sonar Ping Mechanic & Risk-Reward Reveal Loop', () {
    testWithGame<HadalGame>(
      'Sonar Ping expands to 320px, sets 5.5s cooldown, 2.5s leak, and reveals hazards for 3.0s',
      () => HadalGame(podHull: PodHullId.vesperaDart),
      (game) async {
        // Descend into the first seeded chunk (~195px) so spires are within 320px
        for (var i = 0; i < 15; i++) {
          game.update(0.05);
        }

        expect(game.triggerSonarPing(), isTrue);
        expect(
          game.sonarCooldownRemaining,
          closeTo(GameConstants.sonarCooldownSeconds, 0.01),
        );
        expect(game.isSonarLeakingPosition, isTrue);
        expect(game.trenchWorld.sonarPingWave.isActive, isTrue);

        // Cannot re-trigger while on cooldown
        expect(game.triggerSonarPing(), isFalse);

        // Expand wave over 0.8s (16 x 0.05s)
        for (var i = 0; i < 16; i++) {
          game.update(0.05);
        }
        expect(
          game.trenchWorld.sonarPingWave.currentRadius,
          closeTo(GameConstants.sonarMaxRadiusPx, 1.0),
        );
        expect(game.trenchWorld.sonarPingWave.isActive, isFalse);

        // Revealed spires within 320px have > 0 reveal timer
        final revealedSpires = game.trenchWorld.spirePool.activeSpires
            .where((s) => s.sonarRevealTimer > 0.0)
            .toList();
        expect(revealedSpires, isNotEmpty);
      },
    );

    testWithGame<HadalGame>(
      'Specter Mk-IV reduces Sonar Ping cooldown by 1.0s (4.5s) and clears Jelly-Swarm slow',
      () => HadalGame(podHull: PodHullId.specterMk4),
      (game) async {
        game.playerPod.applyJellySlow();
        expect(game.playerPod.isSlowedByJelly, isTrue);

        game.trenchWorld.spawnDebugHazardCluster();
        expect(game.triggerSonarPing(), isTrue);

        expect(game.sonarCooldownRemaining, closeTo(4.5, 0.01));
        expect(game.playerPod.isSlowedByJelly, isFalse);

        // Nearby Jelly-Swarm should be dispersed by Sonar Ping
        final activeJellies = game.trenchWorld.spirePool.activeJellies
            .where((j) => !j.dispersed)
            .toList();
        expect(activeJellies, isEmpty);
      },
    );
  });
}
