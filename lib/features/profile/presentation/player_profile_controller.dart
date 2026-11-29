import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/campaign/domain/campaign_level.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/hangar/domain/hull_cosmetic.dart';
import 'package:hadal/features/profile/domain/player_profile.dart';

/// Pod unlock requirements (`Phase 12`).
abstract final class PodUnlockRules {
  static int shardCost(PodHullId id) {
    switch (id) {
      case PodHullId.vesperaDart:
        return 0;
      case PodHullId.aegisBastion:
        return 1200;
      case PodHullId.specterMk4:
        return 2500;
    }
  }

  static int requiredCampaignLevel(PodHullId id) {
    switch (id) {
      case PodHullId.vesperaDart:
        return 1;
      case PodHullId.aegisBastion:
        return 10;
      case PodHullId.specterMk4:
        return 20;
    }
  }
}

class PlayerProfileController extends Notifier<PlayerProfile> {
  @override
  PlayerProfile build() {
    final loaded = HadalStorageService.instance.loadProfile();
    HadalAudioEngine.instance.isMutedNotifier.value = loaded.audioMuted;
    return loaded;
  }

  void reloadFromStorage() {
    final loaded = HadalStorageService.instance.loadProfile();
    HadalAudioEngine.instance.isMutedNotifier.value = loaded.audioMuted;
    state = loaded;
  }

  Future<void> _commit(PlayerProfile next) async {
    state = next;
    await HadalStorageService.instance.saveProfile(next);
  }

  Future<void> setAudioMuted(bool muted) async {
    await _commit(state.copyWith(audioMuted: muted));
  }

  /// Selects an unlocked pod, or unlocks it using Shards or Campaign Level.
  Future<bool> selectOrUnlockPod(PodHullId hullId) async {
    if (state.unlockedPodIds.contains(hullId.id)) {
      await _commit(state.copyWith(selectedPodId: hullId.id));
      return true;
    }
    final reqLevel = PodUnlockRules.requiredCampaignLevel(hullId);
    final cost = PodUnlockRules.shardCost(hullId);
    final meetsLevel = state.highestCampaignLevel >= reqLevel;
    final canAfford = state.aetherShards >= cost;

    if (!meetsLevel && !canAfford) return false;

    final nextShards = meetsLevel ? state.aetherShards : state.aetherShards - cost;
    final nextUnlocked = [...state.unlockedPodIds, hullId.id];
    await _commit(
      state.copyWith(
        aetherShards: nextShards,
        unlockedPodIds: nextUnlocked,
        selectedPodId: hullId.id,
      ),
    );
    return true;
  }

  /// Selects an unlocked cosmetic, or unlocks it using Shards / Level 30 reward.
  Future<bool> selectOrUnlockCosmetic(HullCosmeticId cosmeticId) async {
    if (state.unlockedCosmeticIds.contains(cosmeticId.id)) {
      await _commit(state.copyWith(selectedCosmeticId: cosmeticId.id));
      return true;
    }
    final spec = HullCosmeticSpec.of(cosmeticId);
    if (cosmeticId == HullCosmeticId.trenchVeteran) {
      if (state.highestCampaignLevel < spec.requiredCampaignLevel) {
        return false;
      }
    } else if (state.aetherShards < spec.shardCost) {
      return false;
    }

    final nextShards = state.aetherShards - spec.shardCost;
    final nextUnlocked = [...state.unlockedCosmeticIds, cosmeticId.id];
    await _commit(
      state.copyWith(
        aetherShards: nextShards,
        unlockedCosmeticIds: nextUnlocked,
        selectedCosmeticId: cosmeticId.id,
      ),
    );
    return true;
  }

  /// Assigns [moduleId] to [slotIndex] (`0..2`), enforcing 3 unique modules.
  Future<bool> setDeckSlot(int slotIndex, SabotageModuleId moduleId) async {
    if (slotIndex < 0 || slotIndex > 2) return false;
    final current = List<String>.from(
      state.equippedDeck.map((e) => e.wireId),
    );
    final existingIdx = current.indexOf(moduleId.wireId);
    if (existingIdx == slotIndex) return true;
    if (existingIdx != -1) {
      // Swap slots so all 3 modules remain strictly unique
      current[existingIdx] = current[slotIndex];
    }
    current[slotIndex] = moduleId.wireId;
    await _commit(state.copyWith(equippedDeckModuleIds: current));
    return true;
  }

  /// Awards post-match Shards, XP, ELO, Campaign progression & Lore Logs.
  Future<void> recordMatchOutcome({
    required bool isVictory,
    required int score,
    required int eloDelta,
    int? campaignLevel,
  }) async {
    final levelSpec = campaignLevel != null
        ? CampaignLevelSpec.byNumber(campaignLevel)
        : null;
    final earnedShards = isVictory
        ? (levelSpec?.shardReward ?? (35 + (score ~/ 15)))
        : (12 + (score ~/ 30));
    final earnedXp = isVictory
        ? (levelSpec?.xpReward ?? (60 + (score ~/ 10)))
        : (25 + (score ~/ 25));

    final nextXp = state.xp + earnedXp;
    final nextPlayerLevel = PlayerProfile.levelForXp(nextXp);
    final nextElo = (state.eloRating + eloDelta).clamp(100, 9999);

    var nextHighest = state.highestCampaignLevel;
    final nextLore = List<String>.from(state.unlockedLoreLogIds);
    final nextPods = List<String>.from(state.unlockedPodIds);
    final nextCosmetics = List<String>.from(state.unlockedCosmeticIds);

    if (isVictory && campaignLevel != null) {
      if (campaignLevel >= nextHighest && campaignLevel < 30) {
        nextHighest = campaignLevel + 1;
      } else if (campaignLevel == 30) {
        nextHighest = 30;
      }
      final loreId = levelSpec?.loreLogId;
      if (loreId != null && !nextLore.contains(loreId)) {
        nextLore.add(loreId);
      }
      // Auto-unlock level milestone pods & Level 30 Trench Veteran cosmetic
      for (final pod in PodHullId.values) {
        if (nextHighest >= PodUnlockRules.requiredCampaignLevel(pod) &&
            !nextPods.contains(pod.id)) {
          nextPods.add(pod.id);
        }
      }
      if (campaignLevel >= 30 &&
          !nextCosmetics.contains(HullCosmeticId.trenchVeteran.id)) {
        nextCosmetics.add(HullCosmeticId.trenchVeteran.id);
      }
    }

    await _commit(
      state.copyWith(
        aetherShards: state.aetherShards + earnedShards,
        xp: nextXp,
        playerLevel: nextPlayerLevel,
        eloRating: nextElo,
        highestCampaignLevel: nextHighest,
        unlockedLoreLogIds: nextLore,
        unlockedPodIds: nextPods,
        unlockedCosmeticIds: nextCosmetics,
      ),
    );
  }

  /// DEV Tactical Inspector helper: unlocks all pods/cosmetics/levels & grants +5000 Shards.
  Future<void> debugUnlockAllAndGrantShards() async {
    await _commit(
      state.copyWith(
        aetherShards: state.aetherShards + 5000,
        highestCampaignLevel: 30,
        unlockedPodIds: PodHullId.values.map((e) => e.id).toList(),
        unlockedCosmeticIds: HullCosmeticId.values.map((e) => e.id).toList(),
        unlockedLoreLogIds: BlackboxLoreLog.allLogs.map((e) => e.id).toList(),
      ),
    );
  }

  /// Grants Aether-Shards from Rewarded Ads (2x Salvage / Fast Decrypt).
  Future<void> grantBonusShards(int shards) async {
    await _commit(state.copyWith(aetherShards: state.aetherShards + shards));
  }

  /// Applies a verified RevenueCat product entitlement (`Phase 15`).
  Future<void> applyPurchasedProduct(String productId) async {
    var nextShards = state.aetherShards;
    var noAds = state.hasNoAdsLicense;
    var tactical = state.hasTacticalPack;
    var season = state.hasSeasonPass;
    final cosmetics = List<String>.from(state.unlockedCosmeticIds);

    switch (productId) {
      case GameConstants.iapNoAdsLicense:
        noAds = true;
        if (!cosmetics.contains(HullCosmeticId.abyssalGold.id)) {
          cosmetics.add(HullCosmeticId.abyssalGold.id);
        }
      case GameConstants.iapTacticalPack:
        tactical = true;
        nextShards += 500;
      case GameConstants.iapSeasonPass:
        season = true;
        nextShards += 1200;
      case GameConstants.iapShardsSmall:
        nextShards += 600;
      case GameConstants.iapShardsLarge:
        nextShards += 2500;
    }

    await _commit(
      state.copyWith(
        aetherShards: nextShards,
        hasNoAdsLicense: noAds,
        hasTacticalPack: tactical,
        hasSeasonPass: season,
        unlockedCosmeticIds: cosmetics,
      ),
    );
  }
}

final playerProfileProvider =
    NotifierProvider<PlayerProfileController, PlayerProfile>(
      PlayerProfileController.new,
    );
