import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/dev/dev_mode.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/progress/save_link.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_payout.dart';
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

/// v3 power-ups are pickup-only (Balance doc §3), so the v2 Arsenal shop is
/// gone. Weapons players bought there are refunded once, at the price paid.
abstract final class LegacyArsenal {
  /// Saved v2 weapon name → (paid in pearls?, price).
  static const Map<String, (bool, int)> prices = {
    'depthChargeFusion': (false, 600),
    'vortexTowHarpoon': (false, 900),
    'cryoWakeCutter': (false, 1400),
    'abyssalRailLance': (true, 40),
  };

  /// (lumen, pearls) owed for a saved v2 `weapons` list.
  static (int, int) refund(Object? saved) {
    var lumen = 0, pearls = 0;
    if (saved is List) {
      for (final n in saved) {
        final p = prices[n];
        if (p == null) continue;
        if (p.$1) {
          pearls += p.$2;
        } else {
          lumen += p.$2;
        }
      }
    }
    return (lumen, pearls);
  }
}

class DescentProgress {
  const DescentProgress({
    this.rank = 0,
    this.offlineLumen = 300,
    this.onlineLumen = 0,
    this.developer = false,
    this.pearls = 10,
    this.races = 0,
    this.wins = 0,
    this.fragments = 0,
    this.pilot = PilotId.nami,
    this.ship = ShipId.rov7,
    this.chaptersSeen = 0,
    this.dailyKey = 0,
    this.dailyAttempts = 0,
    this.dailyBest,
    this.introSeen = false,
    Set<ShipId> ownedShips = const {ShipId.rov7, ShipId.barracuda},
    this.shipClass = const {},
    this.shipLevels = const {},
    Set<PilotId> ownedPilots = const {PilotId.nami, PilotId.ozias},
    this.stars = const {},
    this.stats = const {},
    this.claimed = const {},
    this.giftStreak = 0,
    this.giftKey = 0,
    this.gifts = const {},
  })  : _ownedShips = ownedShips,
        _ownedPilots = ownedPilots;

  final int rank;

  /// Earned offline minus everything spent, so it can fall below zero while
  /// online winnings pay for a purchase. Only [lumen] is ever shown.
  final int offlineLumen;

  /// Every Lumen the race host has saved for this account. Never edited here.
  final int onlineLumen;
  int get lumen => offlineLumen + onlineLumen;

  /// Touched by developer tools. Never leaves this phone.
  final bool developer;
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
  // Saved ownership; the getters add everything while DEV unlock-all is on
  // (never written back, so switching it off restores the real garage).
  final Set<ShipId> _ownedShips;
  Set<ShipId> get savedShips => _ownedShips;
  Set<ShipId> get ownedShips =>
      DevMode.instance.unlockAll ? {for (final s in ShipSpec.all) s.id} : _ownedShips;
  final Map<ShipId, int> shipClass;
  final Map<ShipId, List<int>> shipLevels;
  final Set<PilotId> _ownedPilots;
  Set<PilotId> get savedPilots => _ownedPilots;
  Set<PilotId> get ownedPilots =>
      DevMode.instance.unlockAll ? {for (final p in PilotSpec.all) p.id} : _ownedPilots;
  final Map<String, int> stars;
  final Map<String, int> stats;
  final Set<String> claimed;
  final int giftStreak;
  final int giftKey;

  /// Days whose gift was claimed, with the place in the week that was paid.
  /// Two phones compare them so one day never pays twice.
  final Map<int, int> gifts;

  static const int freeDailyAttempts = 3;

  int get chaptersUnlocked =>
      DescentStory.chapters.where((c) => rank >= c.unlockRank).length;
  int get totalStars => stars.values.fold(0, (a, b) => a + b);
  bool isPilotUnlocked(PilotSpec p) => ownedPilots.contains(p.id);
  int classOf(ShipId id) => shipClass[id] ?? 0;
  List<int> levelsOf(ShipId id) => shipLevels[id] ?? const [0, 0, 0, 0];
  ShipLoadout loadoutFor(ShipId id) => ShipLoadout.of(
    ShipSpec.of(id),
    classIndex: classOf(id),
    levels: levelsOf(id),
  );
  ShipLoadout get loadout => loadoutFor(ship);
  int stat(String key) => key == 'stars'
      ? totalStars
      : key == 'ships'
      ? ownedShips.length
      : (stats[key] ?? 0);

  bool seriesUnlocked(CareerSeries s) => DevMode.instance.unlockAll || totalStars >= s.starsToUnlock;
  bool eventUnlocked(CareerEvent e) =>
      DevMode.instance.unlockAll ||
      e.index == 0 ||
      (stars[Career.series[e.series - 1].events[e.index - 1].id] ?? 0) > 0;

  int get achievementsDone =>
      Achievement.all.where((a) => stat(a.stat) >= a.target).length;
  bool get hasUnclaimed => Achievement.all.any(
    (a) => stat(a.stat) >= a.target && !claimed.contains(a.id),
  );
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
    int? onlineLumen,
    bool? developer,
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
    Map<String, int>? stars,
    Map<String, int>? stats,
    Set<String>? claimed,
    int? giftStreak,
    int? giftKey,
    Map<int, int>? gifts,
  }) => DescentProgress(
    rank: rank ?? this.rank,
    offlineLumen: lumen == null
        ? offlineLumen
        : lumen - (onlineLumen ?? this.onlineLumen),
    onlineLumen: onlineLumen ?? this.onlineLumen,
    developer: developer ?? this.developer,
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
    ownedShips: ownedShips ?? _ownedShips,
    shipClass: shipClass ?? this.shipClass,
    shipLevels: shipLevels ?? this.shipLevels,
    ownedPilots: ownedPilots ?? _ownedPilots,
    stars: stars ?? this.stars,
    stats: stats ?? this.stats,
    claimed: claimed ?? this.claimed,
    giftStreak: giftStreak ?? this.giftStreak,
    giftKey: giftKey ?? this.giftKey,
    gifts: gifts ?? this.gifts,
  );

  Map<String, dynamic> toMap() => {
    'rank': rank,
    'lumen': offlineLumen,
    'onlineLumen': onlineLumen,
    'developer': developer,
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
    'ownedShips': [for (final s in _ownedShips) s.name]..sort(),
    'shipClass': {for (final e in shipClass.entries) e.key.name: e.value},
    'shipLevels': {for (final e in shipLevels.entries) e.key.name: e.value},
    'ownedPilots': [for (final p in _ownedPilots) p.name]..sort(),
    'stars': stars,
    'stats': stats,
    'claimed': claimed.toList()..sort(),
    'giftStreak': giftStreak,
    'giftKey': giftKey,
    'gifts': {for (final e in gifts.entries) '${e.key}': e.value},
    'v': version,
  };

  /// What the account keeps. The online balance and the developer mark belong
  /// to the server and to this phone.
  Map<String, dynamic> toCloud() => toMap()
    ..remove('onlineLumen')
    ..remove('developer');

  /// Nothing earned, spent or claimed yet, so a cloud save can replace it.
  bool get untouched {
    const d = DescentProgress();
    return races == 0 &&
        giftKey == 0 &&
        claimed.isEmpty &&
        offlineLumen == d.offlineLumen &&
        pearls == d.pearls &&
        _ownedShips.length == d._ownedShips.length &&
        _ownedPilots.length == d._ownedPilots.length;
  }

  /// Raise this whenever a save gains something an older app would drop, such
  /// as a new ship. Older apps then leave the online save alone.
  static const version = 3;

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

    // v2 saves name the old hulls; map them onto their v3 successors.
    String? ship(Object? n) => n is String ? (ShipSpec.legacyNames[n]?.name ?? n) : null;
    final ownedShipsRaw = m['ownedShips'] is List ? [for (final n in m['ownedShips'] as List) ship(n)] : null;

    // v2 Arsenal purchases come back as currency (the key is dropped on save,
    // and build() saves straight away, so this pays out exactly once).
    final refund = LegacyArsenal.refund(m['weapons']);

    const d = DescentProgress();
    final legacyPilot = byName(PilotId.values, m['pilot'], PilotId.nami);
    final pilots = setOf(PilotId.values, m['ownedPilots'], d.ownedPilots);
    return DescentProgress(
      rank: (m['rank'] as int?) ?? 0,
      offlineLumen: ((m['lumen'] as int?) ?? d.offlineLumen) + refund.$1,
      onlineLumen: (m['onlineLumen'] as int?) ?? 0,
      developer: (m['developer'] as bool?) ?? false,
      pearls: ((m['pearls'] as int?) ?? d.pearls) + refund.$2,
      races: (m['races'] as int?) ?? 0,
      wins: (m['wins'] as int?) ?? 0,
      fragments: (m['fragments'] as int?) ?? 0,
      pilot: pilots.contains(legacyPilot) ? legacyPilot : PilotId.nami,
      ship: byName(ShipId.values, ship(m['ship']), ShipId.rov7),
      chaptersSeen: (m['chaptersSeen'] as int?) ?? 0,
      dailyKey: (m['dailyKey'] as int?) ?? 0,
      dailyAttempts: (m['dailyAttempts'] as int?) ?? 0,
      dailyBest: (m['dailyBest'] as num?)?.toDouble(),
      introSeen: (m['introSeen'] as bool?) ?? false,
      ownedShips: setOf(ShipId.values, ownedShipsRaw, d.ownedShips),
      shipClass: {
        if (m['shipClass'] is Map)
          for (final e in (m['shipClass'] as Map).entries)
            byName(ShipId.values, ship(e.key), ShipId.rov7):
                (e.value as int?) ?? 0,
      },
      shipLevels: {
        if (m['shipLevels'] is Map)
          for (final e in (m['shipLevels'] as Map).entries)
            byName(ShipId.values, ship(e.key), ShipId.rov7): [
              for (final v in (e.value as List)) (v as int?) ?? 0,
            ],
      },
      ownedPilots: pilots,
      stars: {
        if (m['stars'] is Map)
          for (final e in (m['stars'] as Map).entries)
            '${e.key}': (e.value as int?) ?? 0,
      },
      stats: {
        if (m['stats'] is Map)
          for (final e in (m['stats'] as Map).entries)
            '${e.key}': (e.value as int?) ?? 0,
      },
      claimed: {
        if (m['claimed'] is List)
          for (final c in m['claimed'] as List) '$c',
      },
      giftStreak: (m['giftStreak'] as int?) ?? 0,
      giftKey: (m['giftKey'] as int?) ?? 0,
      gifts: switch (m['gifts']) {
        final Map days => {
          for (final e in days.entries) int.parse('${e.key}'): e.value as int,
        },
        // Older saves only know the last one.
        _ => {
          if (m case {'giftKey': final int day, 'giftStreak': final int n}
              when day != 0 && n > 0)
            day: n,
        },
      },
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
  static const String _replacedKey = 'descent_v2_replaced';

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
    _link = SaveLink.fromMap(raw?['cloud']);
    var p = raw == null
        ? const DescentProgress()
        : DescentProgress.fromMap(raw);
    // Older saves do not say whether developer tools were used.
    final unmarked = raw != null && raw['developer'] == null;
    if (unmarked && DevMode.instance.enabled) p = p.copyWith(developer: true);
    if (unmarked || (raw?.containsKey('weapons') ?? false)) {
      // Persist at once: the Arsenal refund must not pay out twice, and the
      // developer mark must outlive switching the tools off.
      _write(p);
    }
    return _rollDaily(p);
  }

  DescentProgress _rollDaily(DescentProgress p) {
    final k = todayKey();
    if (p.dailyKey == k) return p;
    return p.copyWith(dailyKey: k, dailyAttempts: 0, clearDailyBest: true);
  }

  Future<void> _write(DescentProgress p) =>
      HadalStorageService.instance.writeMap(_key, {
        ...p.toMap(),
        'cloud': ?_link?.toMap(),
      });

  Future<void> _save() => _write(state);

  // ------------------------------------------------------------ cloud save

  SaveLink? _link;
  SaveLink? get link => _link;

  Future<void> setLink(SaveLink link) {
    _link = link;
    return _save();
  }

  /// Takes a save from the cloud, alone or already combined with this phone.
  Future<void> adopt(DescentProgress p, SaveLink link) {
    _link = link;
    state = _rollDaily(
      p.copyWith(onlineLumen: state.onlineLumen, developer: false),
    );
    if (state.lumen < 0) state = state.copyWith(lumen: 0);
    return _save();
  }

  /// Puts this phone's progress aside before the cloud save replaces it.
  Future<void> keepReplaced() => HadalStorageService.instance.writeMap(
    _replacedKey,
    {...state.toMap(), 'replacedAt': DateTime.now().toUtc().toIso8601String()},
  );

  void setOnlineLumen(int total) {
    if (total == state.onlineLumen) return;
    // Winnings only grow, so less means another account: what was bought with
    // the old one's stays, without a debt.
    state = state.copyWith(onlineLumen: total);
    if (state.lumen < 0) state = state.copyWith(lumen: 0);
    _save();
  }

  void _set(DescentProgress p) {
    state = DevMode.instance.unlockAll ? p.copyWith(developer: true) : p;
    _save();
  }

  // ------------------------------------------------------- developer tools

  /// DEV: every ship and pilot owned and fully upgraded, a deep Depth Rank
  /// (story chapters, Quick Race oceans) and plenty of currency.
  void devGrantEverything() {
    if (!DevMode.instance.enabled) return;
    _set(state.copyWith(
      developer: true,
      ownedShips: ShipSpec.all.map((s) => s.id).toSet(),
      ownedPilots: PilotSpec.all.map((p) => p.id).toSet(),
      shipClass: {for (final s in ShipSpec.all) s.id: ShipClass.maxClass},
      shipLevels: {for (final s in ShipSpec.all) s.id: List.filled(4, ShipClass.maxLevel)},
      rank: math.max(state.rank, 5000),
      lumen: state.lumen + 99999,
      pearls: state.pearls + 9999,
    ));
  }

  /// DEV: treat this save as real play again, so it may go to the cloud. The
  /// account is compared afresh, never merged with what the tools granted.
  void devMakeReal() {
    if (!DevMode.instance.enabled) return;
    DevMode.instance.unlockAll = false;
    if (_link case final l?) _link = SaveLink(account: l.account, phone: l.phone);
    _set(state.copyWith(developer: false));
  }

  /// DEV: back to a brand-new player (keeps the dev settings).
  void devReset() {
    if (!DevMode.instance.enabled) return;
    _set(
      _rollDaily(DescentProgress(developer: true, onlineLumen: state.onlineLumen)),
    );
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

  void grantDailyAttempt() => _set(
    state.copyWith(dailyAttempts: (state.dailyAttempts - 1).clamp(0, 99)),
  );

  void grantLumen(int n) => _set(state.copyWith(lumen: state.lumen + n));

  void grantPearls(int n) => _set(state.copyWith(pearls: state.pearls + n));

  void doubleLumen(int amount) => grantLumen(amount);

  bool _spend({int lumen = 0, int pearls = 0}) {
    if (state.lumen < lumen || state.pearls < pearls) return false;
    state = state.copyWith(
      lumen: state.lumen - lumen,
      pearls: state.pearls - pearls,
    );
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
    _set(
      state.copyWith(
        shipLevels: {...state.shipLevels, ship: levels},
        stats: _bump(state.stats, {'upgrades': 1}),
      ),
    );
    return true;
  }

  bool canReforge(ShipId ship) =>
      state.classOf(ship) < ShipClass.maxClass &&
      state.levelsOf(ship).every((l) => l >= ShipClass.maxLevel);

  /// Reforges a fully-upgraded hull into the next pressure class.
  bool reforge(ShipId ship) {
    if (!canReforge(ship)) return false;
    final c = state.classOf(ship);
    if (!_spend(lumen: ShipClass.reforgeCost(c))) return false;
    _set(
      state.copyWith(
        shipClass: {...state.shipClass, ship: c + 1},
        shipLevels: {
          ...state.shipLevels,
          ship: [0, 0, 0, 0],
        },
      ),
    );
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
    _set(state.copyWith(ownedShips: {...state._ownedShips, id}));
    return true;
  }

  bool buyPilot(PilotId id) {
    final p = PilotSpec.of(id);
    if (state.ownedPilots.contains(id) || p.unlock != PilotUnlockKind.pearls) {
      return false;
    }
    if (!_spend(pearls: p.unlockValue)) return false;
    _set(state.copyWith(ownedPilots: {...state._ownedPilots, id}));
    return true;
  }

  // ----------------------------------------------------------- achievements

  int claimAchievement(String id) {
    final a = Achievement.all.firstWhere((x) => x.id == id);
    if (state.claimed.contains(id) || state.stat(a.stat) < a.target) return 0;
    _set(
      state.copyWith(
        claimed: {...state.claimed, id},
        pearls: state.pearls + a.pearls,
      ),
    );
    return a.pearls;
  }

  /// Two phones apart for longer than two months is as far as this looks.
  static Map<int, int> _recent(Map<int, int> gifts) {
    final days = gifts.keys.toList()..sort();
    return {for (final d in days.reversed.take(60)) d: gifts[d]!};
  }

  GiftReward? claimGift() {
    final today = todayKey();
    if (!state.giftAvailable(today)) return null;
    final yesterday = todayKey(
      DateTime.now().toUtc().subtract(const Duration(days: 1)),
    );
    final streak = state.giftKey == yesterday
        ? (state.giftStreak % giftTable.length)
        : 0;
    final (l, pr) = giftTable[streak];
    _set(
      state.copyWith(
        giftKey: today,
        giftStreak: streak + 1,
        gifts: _recent({...state.gifts, today: streak + 1}),
        lumen: state.lumen + l,
        pearls: state.pearls + pr,
      ),
    );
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
    final lumen = racePayout(o.place) + o.lumen;

    int? fragment;
    if (o.place == 1 && p.fragments < DescentStory.fragments.length) {
      fragment = p.fragments;
    }
    final before = DescentStory.chapterUnlockedAt(p.rank);
    final after = DescentStory.chapterUnlockedAt(newRank);
    final newChapter = after != null && after.number != (before?.number ?? 0)
        ? after
        : null;

    var dailyImproved = false;
    if (daily) {
      final best = p.dailyBest;
      dailyImproved = best == null || o.time < best;
      p = p.copyWith(
        dailyAttempts: p.dailyAttempts + 1,
        dailyBest: dailyImproved ? o.time : best,
      );
    }

    _set(
      p.copyWith(
        rank: newRank,
        lumen: p.lumen + lumen,
        races: p.races + 1,
        wins: p.wins + (o.place == 1 ? 1 : 0),
        fragments: fragment != null ? fragment + 1 : p.fragments,
        stats: _bump(p.stats, _statsFrom(o)),
      ),
    );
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
    var ownedShips = p._ownedShips;
    var ownedPilots = p._ownedPilots;
    ShipSpec? unlockedShip;
    PilotSpec? unlockedPilot;

    if (e.isBoss && stars >= 3 && prevStars < 3) {
      final bossShip = ShipSpec.all.where(
        (s) => s.unlock == ShipUnlockKind.boss && s.bossSeries == e.series,
      );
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
      if (pilot.unlock == PilotUnlockKind.stars &&
          total >= pilot.unlockValue &&
          !ownedPilots.contains(pilot.id)) {
        unlockedPilot = pilot;
        ownedPilots = {...ownedPilots, pilot.id};
      }
    }
    CareerSeries? unlockedSeries;
    for (final s in Career.series) {
      if (p.totalStars < s.starsToUnlock && total >= s.starsToUnlock) {
        unlockedSeries = s;
      }
    }
    // A fully 3-starred series pays a Pearl bonus.
    final series = Career.series[e.series - 1];
    final wasPerfect = series.events.every((x) => (p.stars[x.id] ?? 0) >= 3);
    final isPerfect = series.events.every((x) => (allStars[x.id] ?? 0) >= 3);
    if (isPerfect && !wasPerfect) pearls += 25;

    _set(
      p.copyWith(
        stars: allStars,
        lumen: p.lumen + lumen,
        pearls: p.pearls + pearls,
        races: p.races + 1,
        wins: p.wins + (o.place == 1 ? 1 : 0),
        ownedShips: ownedShips,
        ownedPilots: ownedPilots,
        stats: _bump(p.stats, _statsFrom(o)),
      ),
    );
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

final descentProgressProvider =
    NotifierProvider<DescentProgressController, DescentProgress>(
      DescentProgressController.new,
    );
