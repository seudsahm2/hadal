import 'package:flame/components.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 11 — HadalAudioEngine & Synchronized Haptics', () {
    test('preloadAll, BGM loop, mute toggle, and AppLifecycleState pause/resume', () async {
      final backend = NoopHadalAudioBackend();
      final engine = HadalAudioEngine(backend: backend, enableHaptics: false);

      await engine.ensureBgmLooping();
      expect(backend.preloaded, isTrue);
      expect(backend.bgmPlaying, isTrue);
      expect(backend.bgmPaused, isFalse);

      // Mute suppresses SFX and pauses BGM
      await engine.toggleMute();
      expect(engine.isMuted, isTrue);
      expect(backend.bgmPaused, isTrue);
      engine.playSfx(HadalSfx.sonarPing);
      expect(backend.playedSfx, isEmpty);

      // Unmute resumes BGM and allows SFX
      await engine.toggleMute();
      expect(engine.isMuted, isFalse);
      expect(backend.bgmPaused, isFalse);
      engine.playSfx(HadalSfx.sonarPing);
      expect(backend.playedSfx, [HadalSfx.sonarPing]);

      // Lifecycle pause -> resume
      await engine.handleLifecycleState(AppLifecycleState.paused);
      expect(backend.bgmPaused, isTrue);
      await engine.handleLifecycleState(AppLifecycleState.resumed);
      expect(backend.bgmPaused, isFalse);
    });

    test('HadalGame triggers exact SFX for all gameplay events', () async {
      final backend = NoopHadalAudioBackend();
      final engine = HadalAudioEngine(backend: backend, enableHaptics: false);

      final game = HadalGame(
        splitScreenEnabled: true,
        audioEngine: engine,
      );
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();

      expect(backend.preloaded, isTrue);
      expect(backend.bgmPlaying, isTrue);

      game.triggerSonarPing();
      game.playerWorld.onOreCollected?.call(isGraze: true);
      game.playerWorld.onOreCollected?.call(isGraze: false);
      game.playerPod.onBasaltImpact?.call(
        isHeadOn: false,
        impactX: 100,
        impactY: 100,
      );
      game.playerPod.onBasaltImpact?.call(
        isHeadOn: true,
        impactX: 100,
        impactY: 100,
      );
      game.debugFillCapacitor();
      game.setDiveBoost(true);
      game.firePlayerSabotage(0);
      game.playerWorld.onJellyHit?.call();
      game.playerWorld.onEmpImpact?.call(22.0);
      game.debugSetHullPsi(0.0);

      expect(
        backend.playedSfx,
        containsAllInOrder([
          HadalSfx.sonarPing,
          HadalSfx.oreGraze,
          HadalSfx.oreCollect,
          HadalSfx.hullScrape,
          HadalSfx.hullImpact,
          HadalSfx.thrusterBoost,
          HadalSfx.sabotageLaunch,
          HadalSfx.jellyShock,
          HadalSfx.empDetonate,
          HadalSfx.hullBreach,
        ]),
      );
    });
  });
}
