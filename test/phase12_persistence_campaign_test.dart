import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/ai/ai_tier_profile.dart';
import 'package:hadal/features/campaign/domain/campaign_level.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/hangar/domain/hull_cosmetic.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 12 — Hive Persistence, Hangar Loadout & 30-Level Campaign', () {
    setUp(() async {
      await HadalStorageService.instance.init();
      await HadalStorageService.instance.clearForTest();
    });

    test('Campaign has 30 levels (-360m to -11,000m), 15 even-level lore logs, and 3 AI tiers', () {
      expect(CampaignLevelSpec.allLevels.length, 30);
      expect(CampaignLevelSpec.byNumber(1).targetDepthMeters, 360);
      expect(CampaignLevelSpec.byNumber(30).targetDepthMeters, 11000);
      expect(CampaignLevelSpec.byNumber(1).aiTier, WardenAiTier.tier1Scout);
      expect(CampaignLevelSpec.byNumber(15).aiTier, WardenAiTier.tier2Enforcer);
      expect(CampaignLevelSpec.byNumber(25).aiTier, WardenAiTier.tier3Warden);
      expect(BlackboxLoreLog.allLogs.length, 15);
      expect(CampaignLevelSpec.byNumber(2).loreLogId, 'lore_01');
      expect(CampaignLevelSpec.byNumber(30).loreLogId, 'lore_15');
    });

    test('PlayerProfileController persists shards, pods, cosmetics, unique 3-card deck & lore', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final ctrl = container.read(playerProfileProvider.notifier);
      var profile = container.read(playerProfileProvider);
      expect(profile.eloRating, 1000);
      expect(profile.highestCampaignLevel, 1);
      expect(profile.equippedDeck.length, 3);

      // Cannot unlock Aegis Bastion with 0 shards at level 1
      expect(await ctrl.selectOrUnlockPod(PodHullId.aegisBastion), isFalse);

      // Grant +5000 shards & unlock all via DEV helper
      await ctrl.debugUnlockAllAndGrantShards();
      profile = container.read(playerProfileProvider);
      expect(profile.aetherShards, 5000);
      expect(profile.highestCampaignLevel, 30);
      expect(profile.unlockedLoreLogIds.length, 15);
      expect(await ctrl.selectOrUnlockPod(PodHullId.specterMk4), isTrue);
      expect(
        await ctrl.selectOrUnlockCosmetic(HullCosmeticId.trenchVeteran),
        isTrue,
      );

      // Setting a duplicate module into another slot swaps rather than duplicating
      await ctrl.setDeckSlot(0, SabotageModuleId.empDepthCharge);
      profile = container.read(playerProfileProvider);
      expect(profile.equippedDeck.toSet().length, 3);
      expect(profile.equippedDeck[0], SabotageModuleId.empDepthCharge);

      // Verify persisted to Hive storage
      final reloaded = HadalStorageService.instance.loadProfile();
      expect(reloaded.selectedPodHull, PodHullId.specterMk4);
      expect(reloaded.selectedCosmetic, HullCosmeticId.trenchVeteran);
      expect(reloaded.equippedDeck[0], SabotageModuleId.empDepthCharge);
    });

    test('recordMatchOutcome awards shards, XP, ELO, campaign unlock & even-level lore log', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final ctrl = container.read(playerProfileProvider.notifier);
      await ctrl.recordMatchOutcome(
        isVictory: true,
        score: 200,
        eloDelta: 18,
        campaignLevel: 2,
      );

      final profile = container.read(playerProfileProvider);
      expect(profile.eloRating, 1018);
      expect(profile.highestCampaignLevel, 3);
      expect(profile.unlockedLoreLogIds, contains('lore_01'));
      expect(profile.aetherShards, greaterThan(0));
      expect(profile.xp, greaterThan(0));
    });
  });
}
