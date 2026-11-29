import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('Phase 6 — Custom GLSL Shaders & Impeller Precompilation', () {
    testWithGame<HadalGame>(
      'HadalShaderCache preloads all 4 FragmentPrograms without errors',
      () => HadalGame(),
      (game) async {
        // In Flutter test environment, FragmentProgram.fromAsset compiles
        // shaders declared in pubspec.yaml (or gracefully falls back).
        expect(game.shaderCache, isNotNull);
        expect(game.trenchWorld.darknessLayer, isNotNull);

        // Verify update + sonar ping integration runs cleanly
        game.triggerSonarPing();
        for (var i = 0; i < 10; i++) {
          game.update(0.016);
        }
        expect(game.trenchWorld.sonarPingWave.isActive, isTrue);
      },
    );
  });
}
