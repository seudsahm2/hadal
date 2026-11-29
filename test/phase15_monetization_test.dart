import 'package:flame/components.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';
import 'package:hadal/features/hangar/domain/hull_cosmetic.dart';
import 'package:hadal/features/monetization/ads/ad_service.dart';
import 'package:hadal/features/monetization/ads/consent_manager.dart';
import 'package:hadal/features/monetization/iap/revenuecat_service.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 15 — Google AdMob (UMP, Rewarded/Interstitial) & RevenueCat IAP', () {
    setUp(() async {
      await HadalStorageService.instance.init();
      await HadalStorageService.instance.clearForTest();
    });

    test('ConsentManager initializes safely in headless test mode', () async {
      await ConsentManager.instance.gatherConsentAndInitAds();
      expect(ConsentManager.instance.isConsentReady, isTrue);
    });

    test('Interstitial cadence triggers every 3rd Online Duel and bypasses when No-Ads owned', () {
      final ads = HadalAdService();
      ads.resetCadenceForTest();

      expect(
        ads.shouldTriggerInterstitial(
          hasNoAdsLicense: false,
          isCampaignStage: false,
        ),
        isFalse,
      );
      expect(
        ads.shouldTriggerInterstitial(
          hasNoAdsLicense: false,
          isCampaignStage: false,
        ),
        isFalse,
      );
      expect(
        ads.shouldTriggerInterstitial(
          hasNoAdsLicense: false,
          isCampaignStage: false,
        ),
        isTrue,
      );

      // With No-Ads License owned, interstitials never appear
      expect(
        ads.shouldTriggerInterstitial(
          hasNoAdsLicense: true,
          isCampaignStage: true,
        ),
        isFalse,
      );
    });

    test('MockAdGateway records all 3 rewarded placements & HadalGame revives at 40% PSI', () async {
      final mockGw = MockAdGateway();
      final ads = HadalAdService(gateway: mockGw);

      expect(
        await ads.showRewardedAd(RewardedPlacement.emergencyHullPatch),
        isTrue,
      );
      expect(
        await ads.showRewardedAd(RewardedPlacement.decryptBlackboxFast),
        isTrue,
      );
      expect(
        await ads.showRewardedAd(RewardedPlacement.doubleSalvageExtraction),
        isTrue,
      );
      expect(mockGw.rewardedShown.length, 3);

      final game = HadalGame(splitScreenEnabled: false);
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();
      game.debugSetHullPsi(0.0);
      expect(game.phase, MatchPhase.hullBreach);

      game.reviveWithEmergencyPatch(psi: 40.0);
      expect(game.phase, MatchPhase.descending);
      expect(game.currentHullPsi, 40.0);
      expect(game.playerPod.isHalted, isFalse);
    });

    test('RevenueCat purchase of hadal_no_ads_license unlocks Abyssal Gold & disables ads', () async {
      final mockRc = MockRevenueCatGateway();
      final rc = RevenueCatService(gateway: mockRc);
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(await rc.purchase(GameConstants.iapNoAdsLicense), isTrue);
      await container
          .read(playerProfileProvider.notifier)
          .applyPurchasedProduct(GameConstants.iapNoAdsLicense);

      final profile = container.read(playerProfileProvider);
      expect(profile.hasNoAdsLicense, isTrue);
      expect(
        profile.unlockedCosmeticIds,
        contains(HullCosmeticId.abyssalGold.id),
      );
    });
  });
}
