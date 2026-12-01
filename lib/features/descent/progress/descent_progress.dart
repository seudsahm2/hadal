import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/story/descent_story.dart';

class DepthRank {
  const DepthRank(this.name, this.min);
  final String name;
  final int min;

  static const List<DepthRank> all = [
    DepthRank('LICENSED', 0),
    DepthRank('DIVER', 150),
    DepthRank('DEEPWALKER', 400),
    DepthRank('TRENCH ACE', 750),
    DepthRank('LANTERN SEEKER', 1200),
    DepthRank('ABYSSAL', 1800),
  ];

  static DepthRank of(int points) {
    var r = all.first;
    for (final d in all) {
      if (points >= d.min) r = d;
    }
    return r;
  }

  static DepthRank? next(int points) {
    for (final d in all) {
      if (d.min > points) return d;
    }
    return null;
  }
}

/// Arsenal unlock prices for weapons that don't start unlocked.
abstract final class Arsenal {
  static const Set<WeaponType> starters = {
    WeaponType.cavitationTorpedo,
    WeaponType.hydroShockNova,
    WeaponType.trenchBouncerFlak,
    WeaponType.bioluminescentSwarm,
  };

  /// (currency is pearls?, price)
  static (bool, int) price(WeaponType w) => switch (w) {
    WeaponType.depthChargeFusion => (false, 600),
    WeaponType.vortexTowHarpoon => (false, 900),
    WeaponType.cryoWakeCutter => (false, 1400),
    WeaponType.abyssalRailLance => (true, 40),
    _ => (false, 0),
  };
}

class DescentProgress {
  const DescentProgress({
    this.rank = 0,
    this.lumen = 300,
    this.pearls = 10,
    this.races = 0,
    this.wins = 0,
    this.fragments = 0,
    this.pilot = PilotId.nami,
    this.ship = ShipId.kestrel,
    this.chaptersSeen = 0,
    this.dailyKey = 0,
    this.dailyAttempts = 0,
    this.dailyBest,
    this.introSeen = false,
    this.ownedShips = const {ShipId.kestrel, ShipId.bastion},
    this.shipClass = const {},
    this.shipLevels = const {},
    this.ownedPilots = const {PilotId.nami, PilotId.ozias},
    this.weapons = Arsenal.starters,
    this.stars = const {},
    this.stats = const {},
    this.claimed = const {},
    this.giftStreak = 0,
    this.giftKey = 0,
  });

  final int rank;
  final int lumen;
  final int pearls;
  final int races;
  final int wins;
  final int fragments;
  final PilotId pilot;
  final ShipId ship;
  final int chaptersSeen;
  final int dailyKey;
  final int dailyAttempts;
  final double? dailyBest;
  final bool introSeen;
  final Set<ShipId> ownedShips;
  final Map<ShipId, int> shipClass;
  final Map<ShipId, List<int>> shipLevels;
  final Set<PilotId> ownedPilots;
  final Set<WeaponType> weapons;
  final Map<String, int> stars;
  final Map<String, int> stats;
  final Set<String> claimed;
  final int giftStreak;
  final int giftKey;

  static const int freeDailyAttempts = 3;

  int get chaptersUnlocked => DescentStory.chapters.where((c) => rank >= c.unlockRank).length;
  int get totalStars => stars.values.fold(0, (a, b) => a + b);
  bool isPilotUnlocked(PilotSpec p) => ownedPilots.contains(p.id);
  int classOf(ShipId id) => shipClass[id] ?? 0;
  List<int> levelsOf(ShipId id) => shipLevels[id] ?? const [0, 0, 0, 0];
  ShipLoadout loadoutFor(ShipId id) => ShipLoadout.of(ShipSpec.of(id), classIndex: classOf(id), levels: levelsOf(id));
  ShipLoadout get loadout => loadoutFor(ship);
  int stat(String key) => key == 'stars' ? totalStars : key == 'ships' ? ownedShips.length : (stats[key] ?? 0);

  bool seriesUnlocked(CareerSeries s) => totalStars >= s.starsToUnlock;
  bool eventUnlocked(CareerEvent e) => e.index == 0 || (stars[Career.series[e.series - 1].events[e.index - 1].id] ?? 0) > 0;

  int get achievementsDone => Achievement.all.where((a) => stat(a.stat) >= a.target).length;
  bool get hasUnclaimed => Achievement.all.any((a) => stat(a.stat) >= a.target && !claimed.contains(a.id));
  bool giftAvailable(int today) => giftKey != today;

  /// Overall completion % (stars 60%, achievements 25%, fleet 15%).
  double get completion =>
      (totalStars / Career.maxStars * 0.60 +
          achievementsDone / Achievement.all.length * 0.25 +
          ownedShips.length / ShipSpec.all.length * 0.15) *
      100;

  DescentProgress copyWith({
    int? rank,
    int? lumen,
    int? pearls,
    int? races,
    int? wins,
    int? fragments,
    PilotId? pilot,
    ShipId? ship,
    int? chaptersSeen,
    int? dailyKey,
    int? dailyAttempts,
    double? dailyBest,
    bool clearDailyBest = false,
    bool? introSeen,
    Set<ShipId>? ownedShips,
    Map<ShipId, int>? shipClass,
    Map<ShipId, List<int>>? shipLevels,
    Set<PilotId>? ownedPilots,
    Set<WeaponType>? weapons,
    Map<String, int>? stars,
    Map<String, int>? stats,
    Set<String>? claimed,
    int? giftStreak,
    int? giftKey,
  }) => DescentProgress(
    rank: rank ?? this.rank,
    lumen: lumen ?? this.lumen,
    pearls: pearls ?? this.pearls,
    races: races ?? this.races,
    wins: wins ?? this.wins,
    fragments: fragments ?? this.fragments,
    pilot: pilot ?? this.pilot,
    ship: ship ?? this.ship,
    chaptersSeen: chaptersSeen ?? this.chaptersSeen,
    dailyKey: dailyKey ?? this.dailyKey,
    dailyAttempts: dailyAttempts ?? this.dailyAttempts,
    dailyBest: clearDailyBest ? null : (dailyBest ?? this.dailyBest),
    introSeen: introSeen ?? this.introSeen,
    ownedShips: ownedShips ?? this.ownedShips,
    shipClass: shipClass ?? this.shipClass,
    shipLevels: shipLevels ?? this.shipLevels,
    ownedPilots: ownedPilots ?? this.ownedPilots,
    weapons: weapons ?? this.weapons,
    stars: stars ?? this.stars,
    stats: stats ?? this.stats,
    claimed: claimed ?? this.claimed,
    giftStreak: giftStreak ?? this.giftStreak,
    giftKey: giftKey ?? this.giftKey,
  );

  Map<String, dynamic> toMap() => {
    'rank': rank,
    'lumen': lumen,
    'pearls': pearls,
    'races': races,
    'wins': wins,
    'fragments': fragments,
    'pilot': pilot.name,
    'ship': ship.name,
    'chaptersSeen': chaptersSeen,
    'dailyKey': dailyKey,
    'dailyAttempts': dailyAttempts,
    'dailyBest': dailyBest,
    'introSeen': introSeen,
    'ownedShips': [for (final s in ownedShips) s.name],
    'shipClass': {for (final e in shipClass.entries) e.key.name: e.value},
    'shipLevels': {for (final e in shipLevels.entries) e.key.name: e.value},
    'ownedPilots': [for (final p in ownedPilots) p.name],
    'weapons': [for (final w in weapons) w.name],
    'stars': stars,
    'stats': stats,
    'claimed': claimed.toList(),
    'giftStreak': giftStreak,
    'giftKey': giftKey,
    'v': 3,
  };

  factory DescentProgress.fromMap(Map<dynamic, dynamic> m) {
    T byName<T extends Enum>(List<T> values, Object? n, T fallback) =>
        values.firstWhere((v) => v.name == n, orElse: () => fallback);
    Set<T> setOf<T extends Enum>(List<T> values, Object? raw, Set<T> fallback) {
      if (raw is! List) return fallback;
      final out = <T>{};
      for (final n in raw) {
        for (final v in values) {
          if (v.name == n) out.add(v);
        }
      }
      return out.isEmpty ? fallback : out;
    }

    const d = DescentProgress();
    final legacyPilot = byName(PilotId.values, m['pilot'], PilotId.nami);
    final pilots = setOf(PilotId.values, m['ownedPilots'], d.ownedPilots);
    return DescentProgress(
      rank: (m['rank'] as int?) ?? 0,
      lumen: (m['lumen'] as int?) ?? d.lumen,
      pearls: (m['pearls'] as int?) ?? d.pearls,
      races: (m['races'] as int?) ?? 0,
      wins: (m['wins'] as int?) ?? 0,
      fragments: (m['fragments'] as int?) ?? 0,
      pilot: pilots.contains(legacyPilot) ? legacyPilot : PilotId.nami,
      ship: byName(ShipId.values, m['ship'], ShipId.kestrel),
      chaptersSeen: (m['chaptersSeen'] as int?) ?? 0,
      dailyKey: (m['dailyKey'] as int?) ?? 0,
      dailyAttempts: (m['dailyAttempts'] as int?) ?? 0,
      dailyBest: (m['dailyBest'] as num?)?.toDouble(),
      introSeen: (m['introSeen'] as bool?) ?? false,
      ownedShips: setOf(ShipId.values, m['ownedShips'], d.ownedShips),
      shipClass: {
        if (m['shipClass'] is Map)
          for (final e in (m['shipClass'] as Map).entries)
            byName(ShipId.values, e.key, ShipId.kestrel): (e.value as int?) ?? 0,
      },
      shipLevels: {
        if (m['shipLevels'] is Map)
          for (final e in (m['shipLevels'] as Map).entries)
            byName(ShipId.values, e.key, ShipId.kestrel): [for (final v in (e.value as List)) (v as int?) ?? 0],
      },
      ownedPilots: pilots,
      weapons: setOf(WeaponType.values, m['weapons'], Arsenal.starters),
      stars: {
        if (m['stars'] is Map)
          for (final e in (m['stars'] as Map).entries) '${e.key}': (e.value as int?) ?? 0,
      },
      stats: {
        if (m['stats'] is Map)
          for (final e in (m['stats'] as Map).entries) '${e.key}': (e.value as int?) ?? 0,
      },
      claimed: {if (m['claimed'] is List) for (final c in m['claimed'] as List) '$c'},
      giftStreak: (m['giftStreak'] as int?) ?? 0,
      giftKey: (m['giftKey'] as int?) ?? 0,
    );
  }
}

class RaceReward {
  const RaceReward({
    required this.rankDelta,
    required this.lumenGain,
    required this.newRank,
    this.newFragment,
    this.newChapter,
    this.dailyImproved = false,
    this.stars = 0,
    this.newStars = 0,
    this.pearlsGain = 0,
    this.unlockedShip,
    this.unlockedPilot,
    this.unlockedSeries,
  });
  final int rankDelta;
  final int lumenGain;
  final int newRank;
  final int? newFragment;
  final StoryChapter? newChapter;
  final bool dailyImproved;
  final int stars;
  final int newStars;
  final int pearlsGain;
  final ShipSpec? unlockedShip;
  final PilotSpec? unlockedPilot;
  final CareerSeries? unlockedSeries;
}

class GiftReward {
  const GiftReward(this.day, this.lumen, this.pearls);
  final int day;
  final int lumen;
  final int pearls;
}

/// Today's Daily Shift (same trench for every player, HADAL v2 §3).
int todayKey([DateTime? now]) {
  final d = (now ?? DateTime.now()).toUtc();
  return d.year * 10000 + d.month * 100 + d.day;
}

int dailySeed(int key) => (key * 2654435761) & 0x7FFFFFFF;

class DescentProgressController extends Notifier<DescentProgress> {
  static const String _key = 'descent_v2';

  /// 7-day dive gift: (lumen, pearls) per streak day.
  static const List<(int, int)> giftTable = [
    (100, 0),
    (150, 0),
    (0, 10),
    (250, 0),
    (300, 0),
    (0, 20),
    (500, 50),
  ];

  @override
  DescentProgress build() {
    final raw = HadalStorageService.instance.readMap(_key);
    final p = raw == null ? const DescentProgress() : DescentProgress.fromMap(raw);
    return _rollDaily(p);
  }

  DescentProgress _rollDaily(DescentProgress p) {
    final k = todayKey();
    if (p.dailyKey == k) return p;
    return p.copyWith(dailyKey: k, dailyAttempts: 0, clearDailyBest: true);
  }

  void _save() => HadalStorageService.instance.writeMap(_key, state.toMap());

  void _set(DescentProgress p) {
    state = p;
    _save();
  }

  // ---------------------------------------------------------------- basics

  void selectPilot(PilotId id) {
    if (!state.ownedPilots.contains(id)) return;
    _set(state.copyWith(pilot: id));
  }

  void selectShip(ShipId id) {
    if (!state.ownedShips.contains(id)) return;
    _set(state.copyWith(ship: id));
  }

  void markIntroSeen() => _set(state.copyWith(introSeen: true));

  void markChapterSeen(int number) {
    if (number <= state.chaptersSeen) return;
    _set(state.copyWith(chaptersSeen: number));
  }

  void grantDailyAttempt() => _set(state.copyWith(dailyAttempts: (state.dailyAttempts - 1).clamp(0, 99)));

  void grantLumen(int n) => _set(state.copyWith(lumen: state.lumen + n));

  void grantPearls(int n) => _set(state.copyWith(pearls: state.pearls + n));

  void doubleLumen(int amount) => grantLumen(amount);

  bool _spend({int lumen = 0, int pearls = 0}) {
    if (state.lumen < lumen || state.pearls < pearls) return false;
    state = state.copyWith(lumen: state.lumen - lumen, pearls: state.pearls - pearls);
    return true;
  }

  Map<String, int> _bump(Map<String, int> stats, Map<String, int> add) {
    final out = Map<String, int>.of(stats);
    add.forEach((k, v) => out[k] = (out[k] ?? 0) + v);
    return out;
  }

  // ---------------------------------------------------------------- garage

  /// Buys one level of [stat] on [ship]. Returns false if maxed/unaffordable.
  bool upgrade(ShipId ship, ShipStat stat) {
    final p = state;
    final levels = List<int>.of(p.levelsOf(ship));
    final lvl = levels[stat.index];
    if (lvl >= ShipClass.maxLevel) return false;
    final cost = ShipClass.upgradeCost(p.classOf(ship), lvl);
    if (!_spend(lumen: cost)) return false;
    levels[stat.index] = lvl + 1;
    _set(state.copyWith(
      shipLevels: {...state.shipLevels, ship: levels},
      stats: _bump(state.stats, {'upgrades': 1}),
    ));
    return true;
  }

  bool canReforge(ShipId ship) =>
      state.classOf(ship) < ShipClass.maxClass && state.levelsOf(ship).every((l) => l >= ShipClass.maxLevel);

  /// Reforges a fully-upgraded hull into the next pressure class.
  bool reforge(ShipId ship) {
    if (!canReforge(ship)) return false;
    final c = state.classOf(ship);
    if (!_spend(lumen: ShipClass.reforgeCost(c))) return false;
    _set(state.copyWith(
      shipClass: {...state.shipClass, ship: c + 1},
      shipLevels: {...state.shipLevels, ship: [0, 0, 0, 0]},
    ));
    return true;
  }

  bool buyShip(ShipId id) {
    final s = ShipSpec.of(id);
    if (state.ownedShips.contains(id)) return false;
    final ok = switch (s.unlock) {
      ShipUnlockKind.lumen => _spend(lumen: s.price),
      ShipUnlockKind.pearls => _spend(pearls: s.price),
      _ => false,
    };
    if (!ok) return false;
    _set(state.copyWith(ownedShips: {...state.ownedShips, id}));
    return true;
  }

  bool buyPilot(PilotId id) {
    final p = PilotSpec.of(id);
    if (state.ownedPilots.contains(id) || p.unlock != PilotUnlockKind.pearls) return false;
    if (!_spend(pearls: p.unlockValue)) return false;
    _set(state.copyWith(ownedPilots: {...state.ownedPilots, id}));
    return true;
  }

  bool buyWeapon(WeaponType w) {
    if (state.weapons.contains(w)) return false;
    final (pearls, price) = Arsenal.price(w);
    if (!(pearls ? _spend(pearls: price) : _spend(lumen: price))) return false;
    _set(state.copyWith(weapons: {...state.weapons, w}));
    return true;
  }

  // ----------------------------------------------------------- achievements

  int claimAchievement(String id) {
    final a = Achievement.all.firstWhere((x) => x.id == id);
    if (state.claimed.contains(id) || state.stat(a.stat) < a.target) return 0;
    _set(state.copyWith(claimed: {...state.claimed, id}, pearls: state.pearls + a.pearls));
    return a.pearls;
  }

  GiftReward? claimGift() {
    final today = todayKey();
    if (!state.giftAvailable(today)) return null;
    final yesterday = todayKey(DateTime.now().toUtc().subtract(const Duration(days: 1)));
    final streak = state.giftKey == yesterday ? (state.giftStreak % giftTable.length) : 0;
    final (l, pr) = giftTable[streak];
    _set(state.copyWith(
      giftKey: today,
      giftStreak: streak + 1,
      lumen: state.lumen + l,
      pearls: state.pearls + pr,
    ));
    return GiftReward(streak + 1, l, pr);
  }

  // ------------------------------------------------------------- outcomes

  Map<String, int> _statsFrom(RaceOutcome o) => {
    'races': 1,
    'wins': o.place == 1 ? 1 : 0,
    'hits': o.hitsLanded,
    'grazes': o.grazes,
    'metres': o.metres,
    'specials': o.specials,
    'creatureGrazes': o.creatureGrazes,
    'orbs': o.orbs,
    'drones': o.mode == RaceMode.targetRange ? o.score ~/ 100 : 0,
  };

  /// Quick race / Daily Shift.
  RaceReward applyOutcome(RaceOutcome o, {required bool daily}) {
    var p = _rollDaily(state);
    final idx = (o.place - 1).clamp(0, 3);
    var delta = const [30, 14, -4, -10][idx];
    if (daily) delta = 0;
    if (delta < 0 && p.rank < 300) delta = 0;
    final newRank = (p.rank + delta).clamp(0, 99999);
    final lumen = const [60, 40, 25, 15][idx] + o.lumen;

    int? fragment;
    if (o.place == 1 && p.fragments < DescentStory.fragments.length) fragment = p.fragments;
    final before = DescentStory.chapterUnlockedAt(p.rank);
    final after = DescentStory.chapterUnlockedAt(newRank);
    final newChapter = after != null && after.number != (before?.number ?? 0) ? after : null;

    var dailyImproved = false;
    if (daily) {
      final best = p.dailyBest;
      dailyImproved = best == null || o.time < best;
      p = p.copyWith(dailyAttempts: p.dailyAttempts + 1, dailyBest: dailyImproved ? o.time : best);
    }

    _set(p.copyWith(
      rank: newRank,
      lumen: p.lumen + lumen,
      races: p.races + 1,
      wins: p.wins + (o.place == 1 ? 1 : 0),
      fragments: fragment != null ? fragment + 1 : p.fragments,
      stats: _bump(p.stats, _statsFrom(o)),
    ));
    return RaceReward(
      rankDelta: delta,
      lumenGain: lumen,
      newRank: newRank,
      newFragment: fragment,
      newChapter: newChapter,
      dailyImproved: dailyImproved,
    );
  }

  /// Career event: stars, first-time star rewards, boss unlocks.
  RaceReward applyCareer(CareerEvent e, RaceOutcome o, int stars) {
    final p = state;
    final prevStars = p.stars[e.id] ?? 0;
    final newStars = math.max(0, stars - prevStars);
    final lumen = newStars * e.lumenPerStar + o.lumen + (stars > 0 ? 20 : 5);
    var pearls = 0;
    var ownedShips = p.ownedShips;
    var ownedPilots = p.ownedPilots;
    ShipSpec? unlockedShip;
    PilotSpec? unlockedPilot;

    if (e.isBoss && stars >= 3 && prevStars < 3) {
      final bossShip = ShipSpec.all.where((s) => s.unlock == ShipUnlockKind.boss && s.bossSeries == e.series);
      if (bossShip.isNotEmpty && !ownedShips.contains(bossShip.first.id)) {
        unlockedShip = bossShip.first;
        ownedShips = {...ownedShips, unlockedShip.id};
      } else {
        pearls += e.series >= 5 ? 200 : 100;
      }
    }
    final allStars = {...p.stars, e.id: math.max(prevStars, stars)};
    final total = allStars.values.fold(0, (a, b) => a + b);
    for (final pilot in PilotSpec.all) {
      if (pilot.unlock == PilotUnlockKind.stars && total >= pilot.unlockValue && !ownedPilots.contains(pilot.id)) {
        unlockedPilot = pilot;
        ownedPilots = {...ownedPilots, pilot.id};
      }
    }
    CareerSeries? unlockedSeries;
    for (final s in Career.series) {
      if (p.totalStars < s.starsToUnlock && total >= s.starsToUnlock) unlockedSeries = s;
    }
    // A fully 3-starred series pays a Pearl bonus.
    final series = Career.series[e.series - 1];
    final wasPerfect = series.events.every((x) => (p.stars[x.id] ?? 0) >= 3);
    final isPerfect = series.events.every((x) => (allStars[x.id] ?? 0) >= 3);
    if (isPerfect && !wasPerfect) pearls += 25;

    _set(p.copyWith(
      stars: allStars,
      lumen: p.lumen + lumen,
      pearls: p.pearls + pearls,
      races: p.races + 1,
      wins: p.wins + (o.place == 1 ? 1 : 0),
      ownedShips: ownedShips,
      ownedPilots: ownedPilots,
      stats: _bump(p.stats, _statsFrom(o)),
    ));
    return RaceReward(
      rankDelta: 0,
      lumenGain: lumen,
      newRank: p.rank,
      stars: stars,
      newStars: newStars,
      pearlsGain: pearls,
      unlockedShip: unlockedShip,
      unlockedPilot: unlockedPilot,
      unlockedSeries: unlockedSeries,
    );
  }
}

final descentProgressProvider = NotifierProvider<DescentProgressController, DescentProgress>(
  DescentProgressController.new,
);
