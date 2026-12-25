import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/monetization/ads/ad_consent.dart';
import 'package:hadal/features/monetization/ads/ad_service.dart';

class _Google implements ConsentGateway, ConsentQuestion {
  bool online = true, needed = false, allowed = true, choices = false;
  bool startFails = false;
  int updates = 0, loads = 0, shown = 0, starts = 0;
  Completer<ConsentQuestion?>? slowLoad;

  @override
  Future<bool> update() async {
    updates++;
    return online;
  }

  @override
  Future<bool> questionNeeded() async => needed;
  @override
  Future<ConsentQuestion?> loadQuestion() {
    loads++;
    return slowLoad?.future ?? Future.value(this);
  }

  @override
  Future<void> show() async {
    shown++;
    needed = false;
    allowed = true;
    choices = true;
  }

  @override
  Future<bool> canRequestAds() async => allowed;
  @override
  Future<bool> choicesNeeded() async => choices;
  @override
  Future<void> showChoices() async {}
  @override
  Future<void> startAds() async {
    starts++;
    if (startFails) throw StateError('no');
  }
}

class _Ad implements ReadyAd {
  int shown = 0, disposed = 0;

  /// Ends the ad. Closed at once without it.
  Completer<bool>? onScreen;
  @override
  Future<bool> show() async {
    shown++;
    return onScreen?.future ?? true;
  }

  @override
  void dispose() => disposed++;
}

class _Ads implements AdGateway {
  final asked = <AdKind>[];
  final answers = <Completer<ReadyAd?>>[];
  bool slow = false, none = false;
  final given = <_Ad>[];

  @override
  Future<ReadyAd?> load(AdKind kind) {
    asked.add(kind);
    if (slow) return (answers..add(Completer())).last.future;
    if (none) return Future.value();
    given.add(_Ad());
    return Future.value(given.last);
  }
}

bool _yes() => true;

void main() {
  late _Google google;
  late AdConsent consent;
  setUp(() {
    google = _Google();
    consent = AdConsent(gateway: google);
  });

  group('Permission', () {
    test('Nothing starts before Google allows it', () async {
      expect(consent.adsAllowed, isFalse);
      google.allowed = false;
      await consent.ask(calm: _yes);
      expect(google.starts, 0);
      expect(consent.adsAllowed, isFalse);
    });

    test('Ads start once, however often the home screen asks', () async {
      await consent.ask(calm: _yes);
      await consent.ask(calm: _yes);
      expect(consent.adsAllowed, isTrue);
      expect((google.starts, google.updates), (1, 1));
    });

    test(
      'Without internet the earlier answer counts and it asks again',
      () async {
        google
          ..online = false
          ..allowed = false;
        await consent.ask(calm: _yes);
        expect((google.starts, consent.adsAllowed), (0, false));
        google
          ..online = true
          ..allowed = true;
        await consent.ask(calm: _yes);
        expect((google.updates, consent.adsAllowed), (2, true));
      },
    );

    test('A question never comes over something else', () async {
      google
        ..needed = true
        ..allowed = false;
      await consent.ask(calm: () => false);
      expect((google.shown, google.starts), (0, 0));

      // A race starts while the question loads.
      var calm = true;
      google.slowLoad = Completer();
      final asking = consent.ask(calm: () => calm);
      await pumpEventQueue();
      calm = false;
      google.slowLoad!.complete(google);
      await asking;
      expect((google.shown, google.loads), (0, 1));

      // Back home: the one that is loaded comes.
      await consent.ask(calm: _yes);
      expect((google.shown, google.loads), (1, 1));
      expect(consent.adsAllowed, isTrue);
      expect(consent.hasChoices, isTrue);
    });

    test('A second request joins the first', () async {
      google.needed = true;
      await Future.wait([consent.ask(calm: _yes), consent.ask(calm: _yes)]);
      expect((google.updates, google.shown), (1, 1));
    });

    test('An ad system that fails to start is tried again', () async {
      google.startFails = true;
      await consent.ask(calm: _yes);
      expect(consent.adsAllowed, isFalse);
      google.startFails = false;
      await consent.ask(calm: _yes);
      expect((google.starts, consent.adsAllowed), (2, true));
    });

    test('A changed answer can stop the ads', () async {
      await consent.ask(calm: _yes);
      google.allowed = false;
      await consent.change();
      expect(consent.adsAllowed, isFalse);
    });
  });

  group('Ads', () {
    late _Ads ads;
    late DateTime now;
    late HadalAdService service;
    setUp(() {
      ads = _Ads();
      now = DateTime(2026);
      service = HadalAdService(gateway: ads, consent: consent, now: () => now);
    });
    Future<bool> reward() =>
        service.showRewardedAd(RewardedPlacement.doubleLumen);

    test('None is asked for without permission', () async {
      await service.prepare(AdKind.interstitial);
      expect(await reward(), isFalse);
      expect(await service.showInterstitialAd(), isFalse);
      expect(ads.asked, isEmpty);
      expect(service.available, isFalse);
    });

    test('A reward is loaded when the player asks for it', () async {
      await consent.ask(calm: _yes);
      expect(await reward(), isTrue);
      expect(ads.asked, [AdKind.rewarded]);
      ads.none = true;
      expect(await reward(), isFalse);
    });

    test('Nobody waits for an ad between races', () async {
      await consent.ask(calm: _yes);
      expect(await service.showInterstitialAd(), isFalse);
      expect(ads.asked, isEmpty);
      ads.slow = true;
      unawaited(service.prepare(AdKind.interstitial));
      expect(await service.showInterstitialAd(), isFalse);
      final late = _Ad();
      ads.answers.single.complete(late);
      await pumpEventQueue();
      expect(await service.showInterstitialAd(), isTrue);
      expect(await service.showInterstitialAd(), isFalse);
      expect((late.shown, ads.asked.length), (1, 1));
    });

    testWidgets('A slow reward lets go of the player and is kept for later', (
      tester,
    ) async {
      await consent.ask(calm: _yes);
      ads.slow = true;
      bool? got;
      unawaited(reward().then((v) => got = v));
      await tester.pump(HadalAdService.patience - const Duration(seconds: 1));
      expect(got, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(got, isFalse);
      ads.answers.single.complete(_Ad());
      await tester.pump();
      expect(await reward(), isTrue);
      expect(ads.asked.length, 1);
    });

    test('Two taps show one ad', () async {
      await consent.ask(calm: _yes);
      expect(await Future.wait([reward(), reward()]), [true, false]);
      expect(ads.given.length, 1);

      // Also while the first is on the screen.
      await service.prepare(AdKind.rewarded);
      final first = ads.given.last..onScreen = Completer();
      final watching = reward();
      await pumpEventQueue();
      expect(first.shown, 1);
      expect(await reward(), isFalse);
      expect(ads.given.length, 2);
      first.onScreen!.complete(true);
      expect(await watching, isTrue);
      expect(await reward(), isTrue);
    });

    test('An old ad is thrown away', () async {
      await consent.ask(calm: _yes);
      await service.prepare(AdKind.interstitial);
      now = now.add(const Duration(minutes: 54));
      await service.prepare(AdKind.interstitial);
      expect(ads.asked.length, 1);
      now = now.add(const Duration(minutes: 2));
      expect(await service.showInterstitialAd(), isFalse);
      expect((ads.given.first.shown, ads.given.first.disposed), (0, 1));
    });

    test('A new answer throws away ads from the old one', () async {
      await consent.ask(calm: _yes);
      await service.prepare(AdKind.interstitial);
      ads.slow = true;
      unawaited(service.prepare(AdKind.rewarded));
      await consent.change();
      final late = _Ad();
      ads.answers.single.complete(late);
      await pumpEventQueue();
      expect(await service.showInterstitialAd(), isFalse);
      expect(ads.given.single.disposed, 1);
      expect(late.disposed, 1);
    });

    test('Coming home again keeps an ad that waits', () async {
      await consent.ask(calm: _yes);
      await service.prepare(AdKind.interstitial);
      await consent.ask(calm: _yes);
      expect(await service.showInterstitialAd(), isTrue);
    });
  });
}
