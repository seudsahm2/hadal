import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:hadal/features/monetization/ads/ad_consent.dart';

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

/// After a reward did not come: no ad was there, or it was closed early.
const noAdText = 'No reward this time. Ads are not always there.';

enum AdKind { rewarded, interstitial }

/// One advertisement that is ready to be shown, once.
abstract class ReadyAd {
  /// Ends when it is closed. True when a rewarded one was watched to its
  /// reward, or an interstitial was shown.
  Future<bool> show();
  void dispose();
}

abstract class AdGateway {
  /// Null when there is none.
  Future<ReadyAd?> load(AdKind kind);
}

/// Shows advertisements, and only while [AdConsent] allows them. Nothing in
/// the game depends on one: without an ad the player simply plays on.
class HadalAdService {
  HadalAdService({
    AdGateway? gateway,
    AdConsent? consent,
    DateTime Function()? now,
  }) : _gateway = gateway ?? GoogleAdGateway(),
       _consent = consent ?? AdConsent.instance,
       _now = now ?? DateTime.now {
    _consent.addListener(_forget);
  }

  static final HadalAdService instance = HadalAdService();

  /// Google counts an ad for one hour after it was loaded.
  static const keptFor = Duration(minutes: 55);

  /// A player who asked for a reward looks at a locked screen meanwhile. An ad
  /// that comes later is kept for the next time.
  static const patience = Duration(seconds: 10);

  final AdGateway _gateway;
  final AdConsent _consent;
  final DateTime Function() _now;
  final _ready = <AdKind, ({ReadyAd ad, DateTime at})>{};
  final _loading = <AdKind, Future<void>>{};
  int _onlineDuelsSinceInterstitial = 0, _answer = 0;

  /// False while ads are not allowed. Nothing should offer one then.
  bool get available => _consent.adsAllowed;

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

  /// Ads that were asked for under an earlier privacy answer are not shown.
  void _forget() {
    _answer++;
    for (final kept in _ready.values) {
      kept.ad.dispose();
    }
    _ready.clear();
    _loading.clear();
  }

  /// Loads an ad ahead, so that showing it needs no internet and no waiting.
  Future<void> prepare(AdKind kind) {
    final kept = _ready[kind];
    if (kept != null) {
      if (_now().difference(kept.at) < keptFor) return Future.value();
      _ready.remove(kind)!.ad.dispose();
    }
    if (!available) return Future.value();
    final running = _loading[kind];
    if (running != null) return running;
    late final Future<void> load;
    load = _load(kind).whenComplete(() {
      if (identical(_loading[kind], load)) _loading.remove(kind);
    });
    return _loading[kind] = load;
  }

  Future<void> _load(AdKind kind) async {
    final answer = _answer;
    try {
      final ad = await _gateway.load(kind);
      if (ad == null) return;
      if (answer == _answer) {
        _ready[kind] = (ad: ad, at: _now());
      } else {
        ad.dispose();
      }
    } catch (error) {
      debugPrint('No ad: $error');
    }
  }

  /// Only one full-screen ad may be in flight at a time.
  bool _showing = false;

  Future<bool> _show(AdKind kind, {required Duration wait}) async {
    if (_showing) return false;
    _showing = true;
    try {
      final loading = prepare(kind);
      if (wait > Duration.zero) {
        await loading.timeout(wait, onTimeout: () {});
      }
      final ad = _ready.remove(kind)?.ad;
      return ad != null && await ad.show();
    } catch (error) {
      debugPrint('Ad not shown: $error');
      return false;
    } finally {
      _showing = false;
    }
  }

  /// True when the player earned the reward.
  Future<bool> showRewardedAd(RewardedPlacement placement) =>
      _show(AdKind.rewarded, wait: patience);

  /// Shows one that [prepare] has ready. Without one the player goes on at
  /// once, because nobody waits for an ad they did not ask for.
  Future<bool> showInterstitialAd() async {
    if (!_ready.containsKey(AdKind.interstitial)) return false;
    return _show(AdKind.interstitial, wait: Duration.zero);
  }
}

/// Google AdMob with its official test ads.
class GoogleAdGateway implements AdGateway {
  static String get rewardedAdUnitId => !kIsWeb && Platform.isIOS
      ? 'ca-app-pub-3940256099942544/1712485313'
      : 'ca-app-pub-3940256099942544/5224354917';

  static String get interstitialAdUnitId => !kIsWeb && Platform.isIOS
      ? 'ca-app-pub-3940256099942544/4411468910'
      : 'ca-app-pub-3940256099942544/1033173712';

  @override
  Future<ReadyAd?> load(AdKind kind) {
    final done = Completer<ReadyAd?>();
    switch (kind) {
      case AdKind.rewarded:
        RewardedAd.load(
          adUnitId: rewardedAdUnitId,
          request: const AdRequest(),
          rewardedAdLoadCallback: RewardedAdLoadCallback(
            onAdLoaded: (ad) => done.complete(_Rewarded(ad)),
            onAdFailedToLoad: (_) => done.complete(null),
          ),
        );
      case AdKind.interstitial:
        InterstitialAd.load(
          adUnitId: interstitialAdUnitId,
          request: const AdRequest(),
          adLoadCallback: InterstitialAdLoadCallback(
            onAdLoaded: (ad) => done.complete(_Interstitial(ad)),
            onAdFailedToLoad: (_) => done.complete(null),
          ),
        );
    }
    return done.future;
  }
}

class _Rewarded implements ReadyAd {
  _Rewarded(this._ad);
  final RewardedAd _ad;

  @override
  Future<bool> show() {
    final done = Completer<bool>();
    var earned = false;
    _ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        done.complete(earned);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        done.complete(false);
      },
    );
    _ad.show(onUserEarnedReward: (_, _) => earned = true);
    return done.future;
  }

  @override
  void dispose() => _ad.dispose();
}

class _Interstitial implements ReadyAd {
  _Interstitial(this._ad);
  final InterstitialAd _ad;

  @override
  Future<bool> show() {
    final done = Completer<bool>();
    _ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        done.complete(true);
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        done.complete(false);
      },
    );
    _ad.show();
    return done.future;
  }

  @override
  void dispose() => _ad.dispose();
}
