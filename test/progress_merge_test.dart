import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/progress/progress_merge.dart';
import 'package:hadal/features/descent/progress/save_link.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

const _rich = DescentProgress(offlineLumen: 200000, pearls: 5000);
final _lumenShip = ShipSpec.all.firstWhere(
  (s) => s.unlock == ShipUnlockKind.lumen,
);
final _pearlPilot = PilotSpec.all.firstWhere(
  (p) => p.unlock == PilotUnlockKind.pearls,
);

/// Plays on from [start] through the real controller, so the rules here are
/// checked against what the game really pays and charges.
DescentProgress _play(
  DescentProgress start,
  void Function(DescentProgressController c) moves,
) {
  final box = ProviderContainer();
  final c = box.read(descentProgressProvider.notifier);
  c.adopt(start, const SaveLink(account: 'a', phone: 'p'));
  moves(c);
  final end = box.read(descentProgressProvider);
  box.dispose();
  return end;
}

RaceOutcome _win(CareerEvent e) => RaceOutcome(
  mode: e.mode,
  place: 1,
  time: 50,
  standings: const [],
  grazes: 0,
  lumen: 7,
  hitsLanded: 0,
  hitsTaken: 0,
  seed: 1,
);

DescentProgress _merge(
  DescentProgress base,
  DescentProgress a,
  DescentProgress b,
) {
  final one = mergeProgress(base: base, mine: a, theirs: b);
  final two = mergeProgress(base: base, mine: b, theirs: a);
  // Whichever phone does the work, nothing is worth more or less.
  expect((two.offlineLumen, two.pearls), (one.offlineLumen, one.pearls));
  return one;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => HadalStorageService.instance.init());
  setUp(() => HadalStorageService.instance.clearForTest());

  test('a phone that did nothing changes nothing', () {
    final base = _play(_rich, (c) => c.claimGift());
    final a = _play(base, (c) {
      c.buyShip(_lumenShip.id);
      c.upgrade(ShipId.rov7, ShipStat.values.first);
      c.applyCareer(
        Career.series.first.events.first,
        _win(Career.series.first.events.first),
        3,
      );
    });
    expect(_merge(base, a, base).toCloud(), a.toCloud());
    expect(_merge(base, base, a).toCloud(), a.toCloud());
    expect(_merge(a, a, a).toCloud(), a.toCloud());
  });

  test('earnings and spending on both phones add up', () {
    final a = _play(_rich, (c) => c.grantLumen(500));
    final b = _play(_rich, (c) {
      c.grantLumen(40);
      c.grantPearls(3);
      c.buyShip(_lumenShip.id);
    });
    final m = _merge(_rich, a, b);
    expect(m.lumen, _rich.lumen + 540 - _lumenShip.price);
    expect(m.pearls, _rich.pearls + 3);
    expect(m.ownedShips, contains(_lumenShip.id));
  });

  test('a ship or pilot bought on both phones is paid once', () {
    void buy(DescentProgressController c) {
      expect(c.buyShip(_lumenShip.id), isTrue);
      expect(c.buyPilot(_pearlPilot.id), isTrue);
    }

    final m = _merge(_rich, _play(_rich, buy), _play(_rich, buy));
    expect(m.lumen, _rich.lumen - _lumenShip.price);
    expect(m.pearls, _rich.pearls - _pearlPilot.unlockValue);
  });

  test('today\'s gift pays once, a gift from another day still counts', () {
    final base = _rich.copyWith(giftKey: 20260101, giftStreak: 1);
    final a = _play(base, (c) => c.claimGift());
    expect(a.lumen, greaterThan(base.lumen));
    expect(_merge(base, a, a).lumen, a.lumen);
    // Claimed on Monday, missed Tuesday, claimed on Wednesday: the streak
    // alone would have forgotten Monday.
    final b = base.copyWith(
      lumen: base.lumen + 100 + 100,
      giftKey: 20260112,
      giftStreak: 1,
      gifts: {20260110: 1, 20260112: 1},
    );
    final c = base.copyWith(
      lumen: base.lumen + 100,
      giftKey: 20260110,
      giftStreak: 1,
      gifts: {20260110: 1},
    );
    expect(_merge(base, b, c).lumen, base.lumen + 200);
  });

  test('an older save remembers its last gift', () {
    final old = _rich.copyWith(giftKey: 20260110, giftStreak: 3).toMap()
      ..remove('gifts');
    expect(DescentProgress.fromMap(old).gifts, {20260110: 3});
    expect(DescentProgress.fromMap(_rich.toMap()).gifts, isEmpty);
  });

  test('an achievement claimed on both phones pays once', () {
    final a = Achievement.all.first;
    final base = _rich.copyWith(stats: {a.stat: a.target});
    final done = _play(base, (c) => expect(c.claimAchievement(a.id), a.pearls));
    expect(_merge(base, done, done).pearls, base.pearls + a.pearls);
  });

  test('stars pay for the best result only', () {
    final e = Career.series.first.events.first;
    final one = _play(_rich, (c) => c.applyCareer(e, _win(e), 1));
    final three = _play(_rich, (c) => c.applyCareer(e, _win(e), 3));
    final m = _merge(_rich, one, three);
    expect(m.stars[e.id], 3);
    // Three stars once, and what each of the two races paid by itself.
    expect(m.lumen, _rich.lumen + 3 * e.lumenPerStar + 2 * (20 + 7));
    expect(m.races, 2);
    expect(m.wins, 2);
  });

  test('a series finished across two phones pays its bonus once', () {
    final events = Career.series.first.events;
    DescentProgress run(DescentProgress from, Iterable<CareerEvent> list) =>
        _play(from, (c) {
          for (final e in list) {
            c.applyCareer(e, _win(e), 3);
          }
        });
    final all = run(_rich, events);
    final half = events.length ~/ 2;
    final split = _merge(
      _rich,
      run(_rich, events.take(half)),
      run(_rich, events.skip(half)),
    );
    expect(split.pearls, all.pearls);
    expect(split.lumen, all.lumen);
    expect(split.ownedPilots, all.ownedPilots);
    expect(_merge(_rich, all, all).pearls, all.pearls);

    // The boss pays Pearls when its ship is owned already.
    final boss = events.firstWhere((e) => e.isBoss);
    final owner = _rich.copyWith(
      ownedShips: ShipSpec.all.map((s) => s.id).toSet(),
    );
    final beat = run(owner, [boss]);
    expect(beat.pearls, owner.pearls + 100);
    expect(_merge(owner, beat, beat).pearls, beat.pearls);
  });

  test('random upgrades cost the same as doing them on one phone', () {
    final random = Random(7);
    for (var round = 0; round < 60; round++) {
      DescentProgress shop(DescentProgress from, int moves) =>
          _play(from, (c) {
            for (var i = 0; i < moves; i++) {
              if (!c.reforge(ShipId.rov7)) {
                c.upgrade(ShipId.rov7, ShipStat.values[random.nextInt(4)]);
              }
            }
          });
      final base = shop(_rich, random.nextInt(40));
      final m = _merge(
        base,
        shop(base, random.nextInt(50)),
        shop(base, random.nextInt(50)),
      );
      final alone = _play(base, (c) {
        for (var k = base.classOf(ShipId.rov7); k < m.classOf(ShipId.rov7); k++) {
          for (final s in ShipStat.values) {
            while (c.upgrade(ShipId.rov7, s)) {}
          }
          expect(c.reforge(ShipId.rov7), isTrue);
        }
        final from = m.classOf(ShipId.rov7) == base.classOf(ShipId.rov7)
            ? base.levelsOf(ShipId.rov7)
            : const [0, 0, 0, 0];
        for (final s in ShipStat.values) {
          for (var l = from[s.index]; l < m.levelsOf(ShipId.rov7)[s.index]; l++) {
            c.upgrade(ShipId.rov7, s);
          }
        }
      });
      expect(alone.classOf(ShipId.rov7), m.classOf(ShipId.rov7));
      expect(alone.levelsOf(ShipId.rov7), m.levelsOf(ShipId.rov7));
      expect(m.lumen, alone.lumen, reason: 'round $round');
    }
  });

  test('both phones spending the same Lumens never leaves a debt', () {
    const base = DescentProgress(offlineLumen: 1000, onlineLumen: 600);
    final a = _play(base.copyWith(onlineLumen: 0, lumen: 1600), (c) {
      c.buyShip(_lumenShip.id);
    });
    expect(a.lumen, 100);
    final mine = DescentProgress(
      offlineLumen: base.offlineLumen - 1500,
      onlineLumen: 600,
      ownedShips: a.savedShips,
    );
    final theirs = DescentProgress(
      offlineLumen: base.offlineLumen - 1400,
      onlineLumen: 600,
    );
    final m = mergeProgress(base: base, mine: mine, theirs: theirs);
    expect(m.lumen, 0);
    expect(m.ownedShips, contains(_lumenShip.id));
  });

  test('daily shift attempts add up on the same day only', () {
    final a = _rich.copyWith(dailyKey: 20260110, dailyAttempts: 1, dailyBest: 50);
    final b = _rich.copyWith(dailyKey: 20260110, dailyAttempts: 2, dailyBest: 48);
    final m = _merge(_rich, a, b);
    expect((m.dailyAttempts, m.dailyBest), (3, 48));
    final c = _rich.copyWith(dailyKey: 20260111, dailyAttempts: 1);
    final n = _merge(_rich, a, c);
    expect((n.dailyKey, n.dailyAttempts, n.dailyBest), (20260111, 1, null));
  });
}
