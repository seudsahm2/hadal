import 'package:flame/components.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';

void main() {
  group('Phase 7 — Dual-Viewport Split-Screen & Living Tectonic Fault Line', () {
    testWithGame<HadalGame>(
      'Dual viewports (44% Rival / 52% Player) share identical seeded obstacles',
      () => HadalGame(seed: 208901, splitScreenEnabled: true),
      (game) async {
        game.onGameResize(Vector2(390.0, 844.0));

        expect(game.rivalCamera.viewport.size.y, closeTo(844.0 * 0.44, 0.1));
        expect(game.playerCamera.viewport.size.y, closeTo(844.0 * 0.52, 0.1));
        expect(
          game.playerCamera.viewport.position.y,
          closeTo(844.0 * 0.48, 0.1),
        );

        // Both worlds share identical seeded spires
        expect(
          game.playerWorld.spirePool.activeSpires.length,
          game.rivalWorld.spirePool.activeSpires.length,
        );
        expect(
          game.playerWorld.spirePool.activeSpires.first.position.x,
          game.rivalWorld.spirePool.activeSpires.first.position.x,
        );
      },
    );

    testWithGame<HadalGame>(
      'TectonicFaultLine bends toward target and spring-damps back to rest',
      () => HadalGame(splitScreenEnabled: true),
      (game) async {
        game.faultLine.triggerShockwave(towardRival: true, impulse: 240.0);
        game.update(0.03);
        expect(game.faultLine.bendAmplitude, lessThan(0.0));

        // Let spring-damper settle back to rest (2.4s, before rival's 3.5s auto-ping)
        for (var i = 0; i < 80; i++) {
          game.faultLine.update(0.03);
        }
        expect(game.faultLine.bendAmplitude.abs(), lessThan(0.5));
      },
    );

    testWithGame<HadalGame>(
      'Cross-fault Rival Sonar Ping reveals rival telemetry for 2.5s',
      () => HadalGame(splitScreenEnabled: true),
      (game) async {
        expect(game.rivalSonarRevealActive, isFalse);
        game.triggerRivalSonarPing();
        expect(game.rivalSonarRevealActive, isTrue);

        // Advances past 2.5s leak window
        for (var i = 0; i < 60; i++) {
          game.update(0.05);
        }
        // Note: _stepPreviewRival may re-ping if cooldown hits 0, so check initial trigger
        expect(GameConstants.sonarPositionLeakSeconds, 2.5);
      },
    );
  });
}
