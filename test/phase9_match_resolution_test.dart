import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 9 — Match Resolution Edge Cases & Sudden Death Tie-Breaker', () {
    test('Case A: Standard KO waits 200ms buffer before declaring Hull Breach', () async {
      final game = HadalGame(splitScreenEnabled: true);
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();

      // Player hits 0 PSI alone
      game.debugSetHullPsi(0.0);
      expect(game.currentHullPsi, 0.0);
      expect(game.playerPod.isHalted, isTrue);
      // Still within 200ms buffer -> not yet resolved
      expect(game.isMatchOver, isFalse);
      expect(game.phase, MatchPhase.descending);

      // Advance 100ms (still inside 200ms window)
      game.update(0.05);
      game.update(0.05);
      expect(game.isMatchOver, isFalse);

      // Advance past 200ms -> resolves to MatchPhase.hullBreach
      game.update(0.05);
      game.update(0.05);
      game.update(0.05);
      expect(game.isMatchOver, isTrue);
      expect(game.phase, MatchPhase.hullBreach);
    });

    test('Case B: Simultaneous Breach (<= 200ms) triggers Sudden Death at 1.0 PSI in 180px chasm', () async {
      final game = HadalGame(splitScreenEnabled: true);
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();

      // Player breaches at t=0, Rival breaches 100ms later (within 200ms window)
      game.debugSetHullPsi(0.0);
      game.update(0.10);
      game.debugSetRivalHullPsi(0.0);

      expect(game.phase, MatchPhase.suddenDeath);
      expect(game.isMatchOver, isFalse);
      expect(game.currentHullPsi, GameConstants.suddenDeathReservePsi);
      expect(game.rivalHullPsi, GameConstants.suddenDeathReservePsi);
      expect(game.isSplitViewActive, isFalse);
      expect(game.playerWorld.isSuddenDeathChasm, isTrue);
      expect(game.suddenDeathRemainingSec, GameConstants.suddenDeathDurationSeconds);

      // Both pods share playerWorld in Sudden Death
      expect(game.rivalPod.parent, game.playerWorld);

      // Advance 1.0s so wall inset converges toward 180px chasm
      for (var i = 0; i < 20; i++) {
        game.update(0.05);
      }
      final playableWidth =
          game.playerPod.rightWallX - game.playerPod.leftWallX;
      expect(
        playableWidth,
        closeTo(GameConstants.suddenDeathChasmWidthPx, 2.0),
      );

      // Survive remaining 14+ seconds -> Victory
      for (var i = 0; i < 300; i++) {
        game.update(0.05);
        if (game.isMatchOver) break;
      }
      expect(game.phase, MatchPhase.victory);
      expect(game.isMatchOver, isTrue);
    });

    test('Case C: Extraction Beacon Finish at 0.0s resolves by (PSI + Score)', () async {
      final game = HadalGame(splitScreenEnabled: true);
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();

      game.debugFastForwardExtraction();
      expect(game.matchTimeRemainingSec, 3.0);

      // Advance 3.1s -> Extraction Beacon reached
      for (var i = 0; i < 70; i++) {
        game.update(0.05);
        if (game.isMatchOver) break;
      }
      expect(game.isMatchOver, isTrue);
      expect(game.phase, anyOf(MatchPhase.victory, MatchPhase.hullBreach));
    });
  });
}
