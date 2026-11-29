import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/ai/ai_tier_profile.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 10 — 3-Tier Adaptive WARDEN-AI & Extraction Scoring', () {
    test('AI Tier profiles match lookahead, reaction, graze, and hull specs', () {
      expect(AiTierProfile.tier1Scout.lookaheadPx, 180.0);
      expect(AiTierProfile.tier1Scout.reactionDelaySec, 0.420);
      expect(AiTierProfile.tier1Scout.oreGrazeIntent, 0.35);
      expect(AiTierProfile.tier1Scout.assignedHull, PodHullId.vesperaDart);

      expect(AiTierProfile.tier2Enforcer.lookaheadPx, 290.0);
      expect(AiTierProfile.tier2Enforcer.reactionDelaySec, 0.210);
      expect(AiTierProfile.tier2Enforcer.oreGrazeIntent, 0.68);
      expect(AiTierProfile.tier2Enforcer.assignedHull, PodHullId.aegisBastion);

      expect(AiTierProfile.tier3Warden.lookaheadPx, 410.0);
      expect(AiTierProfile.tier3Warden.reactionDelaySec, 0.085);
      expect(AiTierProfile.tier3Warden.oreGrazeIntent, 0.92);
      expect(AiTierProfile.tier3Warden.assignedHull, PodHullId.specterMk4);
    });

    test('Extraction Beacon formula computes (Depth * 1.0) + (AetherOre * 2.5)', () {
      expect(
        HadalGame.computeExtractionScore(depthMeters: 2400.0, aetherOreCount: 10),
        2425.0,
      );
    });

    test('Tier 1 fires 1-Bar sabotage at 3 bars; Tier 2 chains Shear + Silt and brakes vs EMP', () async {
      final game = HadalGame(
        aiTier: WardenAiTier.tier1Scout,
        splitScreenEnabled: true,
      );
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();

      expect(game.rivalPod.hullStats.id, PodHullId.vesperaDart);

      // Tier 1 fires a 1-Bar module when charged to 100
      final firedT1 = <SabotageModuleId>[];
      game.wardenAi.update(
        dt: 0.05,
        rivalPod: game.rivalPod,
        rivalWorld: game.rivalWorld,
        playerPod: game.playerPod,
        rivalReactorUnits: GameConstants.reactorBar3Threshold,
        onFireSabotage: (id, _, {targetXOverride}) => firedT1.add(id),
        onFireSonar: () {},
      );
      expect(firedT1, hasLength(1));
      expect(
        firedT1.first,
        anyOf(SabotageModuleId.siltCloud, SabotageModuleId.gyroScramble),
      );

      // Switch to Tier 2 Enforcer
      game.setAiTier(WardenAiTier.tier2Enforcer);
      final firedT2 = <SabotageModuleId>[];
      game.wardenAi.update(
        dt: 0.05,
        rivalPod: game.rivalPod,
        rivalWorld: game.rivalWorld,
        playerPod: game.playerPod,
        rivalReactorUnits: GameConstants.reactorBar3Threshold,
        onFireSabotage: (id, _, {targetXOverride}) => firedT2.add(id),
        onFireSonar: () {},
      );
      expect(firedT2, [SabotageModuleId.pressureShear]);

      // Advance 0.5s for Silt Cloud follow-up
      game.wardenAi.update(
        dt: 0.50,
        rivalPod: game.rivalPod,
        rivalWorld: game.rivalWorld,
        playerPod: game.playerPod,
        rivalReactorUnits: 33.3,
        onFireSabotage: (id, _, {targetXOverride}) => firedT2.add(id),
        onFireSonar: () {},
      );
      expect(firedT2, [SabotageModuleId.pressureShear, SabotageModuleId.siltCloud]);

      // Tier 2 engages Dive Brake when EMP Depth Charge is ahead
      game.rivalWorld.applySabotage(
        SabotageModuleId.empDepthCharge,
        targetXOverride: game.rivalPod.position.x,
      );
      game.wardenAi.update(
        dt: 0.05,
        rivalPod: game.rivalPod,
        rivalWorld: game.rivalWorld,
        playerPod: game.playerPod,
        rivalReactorUnits: 0.0,
        onFireSabotage: (_, _, {targetXOverride}) {},
        onFireSonar: () {},
      );
      expect(game.rivalPod.isBraking, isTrue);
    });

    test('Tier 3 WARDEN-AI tracks habitual right dodge lane and drops EMP + Phantom Echo', () async {
      final game = HadalGame(
        aiTier: WardenAiTier.tier3Warden,
        splitScreenEnabled: true,
      );
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();

      expect(game.rivalPod.hullStats.id, PodHullId.specterMk4);

      // Player hugs the right lane repeatedly
      game.playerPod.position.x = 300.0;
      for (var i = 0; i < 15; i++) {
        game.wardenAi.update(
          dt: 0.05,
          rivalPod: game.rivalPod,
          rivalWorld: game.rivalWorld,
          playerPod: game.playerPod,
          rivalReactorUnits: 50.0,
          onFireSabotage: (_, _, {targetXOverride}) {},
          onFireSonar: () {},
        );
      }
      expect(game.wardenAi.rightLaneBias, greaterThan(game.wardenAi.leftLaneBias));
      expect(game.wardenAi.habitualDodgeX, greaterThan(GameConstants.logicalViewportWidth * 0.5));

      // At 3 bars, Tier 3 drops EMP into habitualDodgeX + simultaneous Phantom Echo
      final firedT3 = <(SabotageModuleId, double?)>[];
      game.wardenAi.update(
        dt: 0.05,
        rivalPod: game.rivalPod,
        rivalWorld: game.rivalWorld,
        playerPod: game.playerPod,
        rivalReactorUnits: GameConstants.reactorBar3Threshold,
        onFireSabotage: (id, _, {targetXOverride}) =>
            firedT3.add((id, targetXOverride)),
        onFireSonar: () {},
      );
      expect(firedT3.length, 2);
      expect(firedT3[0].$1, SabotageModuleId.empDepthCharge);
      expect(firedT3[0].$2, game.wardenAi.habitualDodgeX);
      expect(firedT3[1].$1, SabotageModuleId.phantomEcho);
    });
  });
}
