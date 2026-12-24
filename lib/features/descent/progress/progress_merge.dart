import 'dart:math' as math;

import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Combines two phones that both played on from [base]. What each earned and
/// spent since then is added together. A one-time reward or purchase made on
/// both counts once, and nothing owned is ever lost.
DescentProgress mergeProgress({
  required DescentProgress base,
  required DescentProgress mine,
  required DescentProgress theirs,
}) {
  int added(int Function(DescentProgress p) of) =>
      of(mine) + of(theirs) - of(base);
  T changed<T>(T Function(DescentProgress p) of) =>
      of(mine) != of(base) ? of(mine) : of(theirs);

  var lumen = added((p) => p.offlineLumen);
  var pearls = added((p) => p.pearls);

  // Daily gifts claimed on both phones for the same day.
  for (final day in mine.gifts.keys) {
    if (base.gifts.containsKey(day) || !theirs.gifts.containsKey(day)) continue;
    // The streaks can differ. The better gift stays.
    final a = DescentProgressController.giftTable[mine.gifts[day]! - 1];
    final b = DescentProgressController.giftTable[theirs.gifts[day]! - 1];
    lumen -= math.min(a.$1, b.$1);
    pearls -= math.min(a.$2, b.$2);
  }

  for (final a in Achievement.all) {
    if (mine.claimed.contains(a.id) &&
        theirs.claimed.contains(a.id) &&
        !base.claimed.contains(a.id)) {
      pearls -= a.pearls;
    }
  }

  // Career stars and the bonuses that come with them.
  final stars = _highest(mine.stars, theirs.stars);
  int starsOf(DescentProgress p, CareerEvent e) => p.stars[e.id] ?? 0;
  for (final series in Career.series) {
    for (final e in series.events) {
      final before = starsOf(base, e);
      final both = math.min(starsOf(mine, e), starsOf(theirs, e));
      if (both > before) lumen -= (both - before) * e.lumenPerStar;
      // A boss pays Pearls only when its ship was already owned.
      if (e.isBoss && both >= 3 && before < 3 && _ownsBossShip(base, e)) {
        pearls -= e.series >= 5 ? 200 : 100;
      }
    }
    bool perfect(Map<String, int> s) =>
        series.events.every((e) => (s[e.id] ?? 0) >= 3);
    if (!perfect(base.stars)) {
      final paid = [mine, theirs].where((p) => perfect(p.stars)).length;
      if (paid == 2) pearls -= 25;
      if (paid == 0 && perfect(stars)) pearls += 25;
    }
  }

  // Bought on both phones, paid for twice.
  for (final s in ShipSpec.all) {
    if (mine.savedShips.contains(s.id) &&
        theirs.savedShips.contains(s.id) &&
        !base.savedShips.contains(s.id)) {
      if (s.unlock == ShipUnlockKind.lumen) lumen += s.price;
      if (s.unlock == ShipUnlockKind.pearls) pearls += s.price;
    }
  }
  for (final p in PilotSpec.all) {
    if (p.unlock == PilotUnlockKind.pearls &&
        mine.savedPilots.contains(p.id) &&
        theirs.savedPilots.contains(p.id) &&
        !base.savedPilots.contains(p.id)) {
      pearls += p.unlockValue;
    }
  }
  final shipClass = <ShipId, int>{}, shipLevels = <ShipId, List<int>>{};
  for (final id in {
    ...mine.shipClass.keys,
    ...theirs.shipClass.keys,
    ...mine.shipLevels.keys,
    ...theirs.shipLevels.keys,
  }) {
    final a = _upgrades(mine, id), b = _upgrades(theirs, id);
    final before = _upgrades(base, id);
    for (final step in a.intersection(b).difference(before)) {
      lumen += step.cost;
    }
    // A class is reached only with every level below it full, so the upgrades
    // of the lower class are already part of the higher one.
    final top = math.max(mine.classOf(id), theirs.classOf(id));
    bool either(bool Function(DescentProgress p) has) => has(mine) || has(theirs);
    if (either((p) => p.shipClass.containsKey(id))) shipClass[id] = top;
    if (either((p) => p.shipLevels.containsKey(id))) {
      shipLevels[id] = [
        for (var i = 0; i < 4; i++)
          math.max(
            mine.classOf(id) == top ? mine.levelsOf(id)[i] : 0,
            theirs.classOf(id) == top ? theirs.levelsOf(id)[i] : 0,
          ),
      ];
    }
  }

  final total = stars.values.fold(0, (a, b) => a + b);
  final sameDay = mine.dailyKey == theirs.dailyKey;
  final today = mine.dailyKey >= theirs.dailyKey ? mine : theirs;
  final bests = [
    for (final p in sameDay ? [mine, theirs] : [today]) ?p.dailyBest,
  ];
  final onBase = base.dailyKey == today.dailyKey ? base.dailyAttempts : 0;
  final gift = mine.giftKey >= theirs.giftKey ? mine : theirs;

  return DescentProgress(
    rank: math.max(0, added((p) => p.rank)),
    // Both phones may have spent the same Lumens. The purchases stay.
    offlineLumen: math.max(lumen, -mine.onlineLumen),
    onlineLumen: mine.onlineLumen,
    pearls: math.max(0, pearls),
    races: added((p) => p.races),
    wins: added((p) => p.wins),
    fragments: math.max(mine.fragments, theirs.fragments),
    pilot: changed((p) => p.pilot),
    ship: changed((p) => p.ship),
    chaptersSeen: math.max(mine.chaptersSeen, theirs.chaptersSeen),
    dailyKey: today.dailyKey,
    dailyAttempts: sameDay
        ? math.max(0, mine.dailyAttempts + theirs.dailyAttempts - onBase)
        : today.dailyAttempts,
    dailyBest: bests.isEmpty ? null : bests.reduce(math.min),
    introSeen: mine.introSeen || theirs.introSeen,
    ownedShips: {...mine.savedShips, ...theirs.savedShips},
    shipClass: shipClass,
    shipLevels: shipLevels,
    ownedPilots: {
      ...mine.savedPilots,
      ...theirs.savedPilots,
      for (final p in PilotSpec.all)
        if (p.unlock == PilotUnlockKind.stars && total >= p.unlockValue) p.id,
    },
    stars: stars,
    stats: {
      for (final k in {...mine.stats.keys, ...theirs.stats.keys})
        k: added((p) => p.stats[k] ?? 0),
    },
    claimed: {...mine.claimed, ...theirs.claimed},
    giftStreak: gift.giftStreak,
    giftKey: gift.giftKey,
    gifts: {...theirs.gifts, ...mine.gifts},
  );
}

Map<String, int> _highest(Map<String, int> a, Map<String, int> b) => {
  for (final k in {...a.keys, ...b.keys}) k: math.max(a[k] ?? 0, b[k] ?? 0),
};

bool _ownsBossShip(DescentProgress p, CareerEvent e) => ShipSpec.all.any(
  (s) =>
      s.unlock == ShipUnlockKind.boss &&
      s.bossSeries == e.series &&
      p.savedShips.contains(s.id),
);

typedef _Upgrade = ({int shipClass, int stat, int level, int cost});

/// Every upgrade and reforge paid for on one ship. A reforge has stat -1.
Set<_Upgrade> _upgrades(DescentProgress p, ShipId id) {
  final top = p.classOf(id), levels = p.levelsOf(id);
  return {
    for (var c = 0; c <= top; c++) ...{
      for (var stat = 0; stat < 4; stat++)
        for (var l = 0; l < (c < top ? ShipClass.maxLevel : levels[stat]); l++)
          (
            shipClass: c,
            stat: stat,
            level: l,
            cost: ShipClass.upgradeCost(c, l),
          ),
      if (c < top)
        (shipClass: c, stat: -1, level: 0, cost: ShipClass.reforgeCost(c)),
    },
  };
}
