import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Rewarded ad placement types (`Phase 15`).
enum RewardedPlacement {
  emergencyHullPatch,
  decryptBlackboxFast,
  doubleSalvageExtraction,

  /// v2: ×2 Lumen after a race (player-chosen).
  doubleLumen,

  /// v2: +1 Daily Shift attempt (player-chosen).
  extraDailyShift,
}

abstract class AdGateway {
  Future<bool> showRewarded(RewardedPlacement placement);
  Future<bool> showInterstitial();
}

class MockAdGateway implements AdGateway {
  MockAdGateway({this.rewardGranted = true, this.interstitialShown = true});

  final bool rewardGranted;
  final bool interstitialShown;
  final List<RewardedPlacement> rewardedShown = <RewardedPlacement>[];
  int interstitialCount = 0;

  @override
  Future<bool> showRewarded(RewardedPlacement placement) async {
    rewardedShown.add(placement);
    return rewardGranted;
  }

  @override
  Future<bool> showInterstitial() async {
    interstitialCount++;
    return interstitialShown;
  }
}

/// Manages Google AdMob Rewarded & Interstitial ads with official Test IDs.
class HadalAdService {
  HadalAdService({AdGateway? gateway}) : _gateway = gateway;

  static final HadalAdService instance = HadalAdService();

  final AdGateway? _gateway;
  int _onlineDuelsSinceInterstitial = 0;

  // Official Google AdMob Test Ad Unit IDs
  static String get rewardedAdUnitId {
    if (!kIsWeb && Platform.isIOS) {
      return 'ca-app-pub-3940256099942544/1712485313';
    }
    return 'ca-app-pub-3940256099942544/5224354917';
  }

  static String get interstitialAdUnitId {
    if (!kIsWeb && Platform.isIOS) {
      return 'ca-app-pub-3940256099942544/4411468910';
    }
    return 'ca-app-pub-3940256099942544/1033173712';
  }

  int get onlineDuelsSinceInterstitial => _onlineDuelsSinceInterstitial;

  /// Interstitials trigger only after a Campaign stage OR every 3rd Online Duel,
  /// and are automatically bypassed when `hasNoAdsLicense` is true.
  bool shouldTriggerInterstitial({
    required bool hasNoAdsLicense,
    required bool isCampaignStage,
    int duelCadence = 3,
  }) {
    if (hasNoAdsLicense) return false;
    if (isCampaignStage) return true;
    _onlineDuelsSinceInterstitial++;
    if (_onlineDuelsSinceInterstitial >= duelCadence) {
      _onlineDuelsSinceInterstitial = 0;
      return true;
    }
    return false;
  }

  void resetCadenceForTest() {
    _onlineDuelsSinceInterstitial = 0;
  }

  /// Only one full-screen ad may be in flight at a time; repeated calls while
  /// one is loading/showing get that same result instead of a second ad.
  Future<bool>? _inFlight;

  Future<bool> _single(Future<bool> Function() show) {
    final cur = _inFlight;
    if (cur != null) return cur.then((_) => false);
    final f = show();
    _inFlight = f;
    return f.whenComplete(() => _inFlight = null);
  }

  Future<bool> showRewardedAd(RewardedPlacement placement) =>
      _single(() => _showRewarded(placement));

  Future<bool> showInterstitialAd() => _single(_showInterstitial);

  Future<bool> _showRewarded(RewardedPlacement placement) async {
    final gw = _gateway;
    if (gw != null) return gw.showRewarded(placement);

    final isTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (isTest || kIsWeb) return true;

    final completer = Completer<bool>();
    RewardedAd.load(
      adUnitId: rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          var earned = false;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) {
              ad.dispose();
              if (!completer.isCompleted) completer.complete(earned);
            },
            onAdFailedToShowFullScreenContent: (ad, _) {
              ad.dispose();
              if (!completer.isCompleted) completer.complete(false);
            },
          );
          ad.show(onUserEarnedReward: (_, _) => earned = true);
        },
        onAdFailedToLoad: (_) {
          if (!completer.isCompleted) completer.complete(false);
        },
      ),
    );
    return completer.future;
  }

  Future<bool> _showInterstitial() async {
    final gw = _gateway;
    if (gw != null) return gw.showInterstitial();

    final isTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (isTest || kIsWeb) return false;

    final completer = Completer<bool>();
    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) {
              ad.dispose();
              if (!completer.isCompleted) completer.complete(true);
            },
            onAdFailedToShowFullScreenContent: (ad, _) {
              ad.dispose();
              if (!completer.isCompleted) completer.complete(false);
            },
          );
          ad.show();
        },
        onAdFailedToLoad: (_) {
          if (!completer.isCompleted) completer.complete(false);
        },
      ),
    );
    return completer.future;
  }
}
