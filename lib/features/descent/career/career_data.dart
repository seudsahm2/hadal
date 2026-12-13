import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Career: 5 series × 8 events, 3 stars each (HADAL v2 §10).
class CareerEvent {
  const CareerEvent({
    required this.id,
    required this.series,
    required this.index,
    required this.mode,
    required this.title,
    required this.seed,
    required this.classIndex,
    required this.tiers,
    required this.goals,
    this.bossName,
    this.bossShip,
    this.timeLimit = 0,
  });

  final String id;
  final int series;
  final int index;
  final RaceMode mode;
  final String title;
  final int seed;
  final int classIndex;
  final List<int> tiers;

  /// Thresholds for ★, ★★, ★★★ (meaning depends on [mode]).
  final List<double> goals;
  final String? bossName;
  final ShipId? bossShip;
  final double timeLimit;

  /// Ocean world of this event: each series alternates between two oceans,
  /// bright shallows first, the deep last; all 8 appear over the career.
  OceanId get ocean {
    const pairs = [
      [OceanId.sunlitShelf, OceanId.spireColonnade],
      [OceanId.frostShelf, OceanId.toxicTanglewood],
      [OceanId.leviathanGraveyard, OceanId.volcanicHelix],
      [OceanId.midnightVoid, OceanId.toxicTanglewood],
      [OceanId.magmaRift, OceanId.midnightVoid],
    ];
    return pairs[(series - 1).clamp(0, pairs.length - 1)][index % 2];
  }

  bool get isBoss => mode == RaceMode.duel;

  /// Human-readable goals for the briefing card.
  List<String> goalLabels() => switch (mode) {
    RaceMode.race => const ['Finish 3rd', 'Finish 2nd', 'Win the race'],
    RaceMode.duel => const ['—', '—', 'Beat the boss'],
    RaceMode.elimination => const [
      'Survive to the final 3',
      'Survive to the final 2',
      'Be the last pod left',
    ],
    RaceMode.echoTrail => [for (final g in goals) 'Collect ${g.round()} orbs'],
    RaceMode.targetRange => [for (final g in goals) 'Score ${g.round()}'],
    RaceMode.timeTrial => [
      for (final g in goals) 'Finish under ${g.toStringAsFixed(1)} s',
    ],
  };

  int starsFor({
    required int place,
    required int racers,
    required int orbs,
    required int score,
    required double time,
    required bool eliminated,
  }) {
    switch (mode) {
      case RaceMode.race:
        return place == 1
            ? 3
            : place == 2
            ? 2
            : place == 3
            ? 1
            : 0;
      case RaceMode.duel:
        return place == 1 ? 3 : 0;
      case RaceMode.elimination:
        if (eliminated) return place <= 3 ? (4 - place).clamp(0, 2) : 0;
        return place == 1
            ? 3
            : place == 2
            ? 2
            : 1;
      case RaceMode.echoTrail:
        return goals.where((g) => orbs >= g).length;
      case RaceMode.targetRange:
        return goals.where((g) => score >= g).length;
      case RaceMode.timeTrial:
        return goals.where((g) => time <= g).length;
    }
  }

  int get lumenPerStar => 40 + 20 * series;
}

class CareerSeries {
  const CareerSeries({
    required this.number,
    required this.name,
    required this.tagline,
    required this.classIndex,
    required this.starsToUnlock,
    required this.cover,
    required this.events,
    required this.bossReward,
  });

  final int number;
  final String name;
  final String tagline;
  final int classIndex;
  final int starsToUnlock;
  final String cover;
  final List<CareerEvent> events;
  final String bossReward;

  int get maxStars => events.length * 3;
}

abstract final class Career {
  static const _layout = [
    RaceMode.race,
    RaceMode.echoTrail,
    RaceMode.race,
    RaceMode.targetRange,
    RaceMode.elimination,
    RaceMode.race,
    RaceMode.timeTrial,
    RaceMode.duel,
  ];

  static const _names = <List<String>>[
    [
      'First Light',
      'Follow the Echo',
      'Shelf Sprint',
      'Buoy Shoot',
      'The Squeeze',
      'Kelp Run',
      'Clock Dive',
      'BOSS: Commander Hale',
    ],
    [
      'Midnight Drop',
      'Ghost Trail',
      'Whale Road',
      'Drone Swarm',
      'Collapse',
      'Ink & Iron',
      'Against Time',
      'BOSS: The Pale Echo',
    ],
    [
      'Abyss Gate',
      'Lantern Bait',
      'Squid Alley',
      'Mine Field',
      'Crushing Deep',
      'Rib Cage',
      'Dead Reckoning',
      'BOSS: Esme Row',
    ],
    [
      'Hadal Line',
      'Signal Chase',
      'Black Water',
      'Sentinel Range',
      'Last Breath',
      'Pressure Front',
      'Zero Hour',
      'BOSS: Tidewarden Prime',
    ],
    [
      'Cup Qualifier',
      'The Lure',
      'Meridian Run',
      'Final Range',
      'Implosion',
      'Heart of Dark',
      'The Long Fall',
      'BOSS: Commodore Soll',
    ],
  ];

  static const _bossShips = [
    ShipId.mako,
    ShipId.dart,
    ShipId.manta,
    ShipId.viper,
    ShipId.leviathan,
  ];
  static const _bossNames = [
    'COMMANDER HALE',
    'THE PALE ECHO',
    'ESME ROW',
    'TIDEWARDEN PRIME',
    'COMMODORE SOLL',
  ];

  static List<int> _tiers(int s, int i) {
    const ramps = [
      [
        [1, 1, 1],
        [1, 1, 2],
        [1, 2, 2],
      ],
      [
        [1, 1, 2],
        [1, 2, 2],
        [2, 2, 3],
      ],
      [
        [2, 2, 2],
        [2, 2, 3],
        [2, 3, 3],
      ],
      [
        [2, 2, 3],
        [2, 3, 3],
        [3, 3, 3],
      ],
      [
        [2, 3, 3],
        [3, 3, 3],
        [3, 3, 3],
      ],
    ];
    return ramps[s][i < 3 ? 0 : (i < 6 ? 1 : 2)];
  }

  static final List<CareerSeries> series = List.generate(5, (s) {
    const classes = [0, 1, 2, 3, 3];
    final cls = classes[s];
    final events = List.generate(8, (i) {
      final mode = _layout[i];
      final goals = switch (mode) {
        RaceMode.echoTrail => [8.0 + s, 13.0 + s, 18.0 + s],
        RaceMode.targetRange => [
          150.0 + s * 30,
          400.0 + s * 30,
          650.0 + s * 30,
        ],
        RaceMode.timeTrial => () {
          final base = 39.0 - cls * 0.6 - (s == 4 ? 0.4 : 0);
          return [base + 6, base + 3, base];
        }(),
        _ => [1.0, 2.0, 3.0],
      };
      return CareerEvent(
        id: 's${s + 1}e${i + 1}',
        series: s + 1,
        index: i,
        mode: mode,
        title: _names[s][i],
        seed: 7001 + s * 1009 + i * 97,
        classIndex: cls,
        tiers: mode == RaceMode.duel
            ? const [3]
            : mode == RaceMode.elimination
            ? [for (final t in _tiers(s, i)) (t - 1).clamp(1, 3)]
            : _tiers(s, i),
        goals: goals,
        bossName: mode == RaceMode.duel ? _bossNames[s] : null,
        bossShip: mode == RaceMode.duel ? _bossShips[s] : null,
        timeLimit: mode == RaceMode.targetRange ? 45 : 0,
      );
    });
    return CareerSeries(
      number: s + 1,
      name: const [
        'TWILIGHT RUN',
        'MIDNIGHT GAUNTLET',
        'ABYSS CIRCUIT',
        'HADAL TRIALS',
        'THE LANTERN CUP',
      ][s],
      tagline: const [
        'Learn the trench. Earn your first hull.',
        'The Echoes get faster. So do you.',
        'Where the light gives up.',
        'Only Hadal-class hulls survive here.',
        'Soll is waiting at the bottom.',
      ][s],
      classIndex: cls,
      starsToUnlock: const [0, 14, 32, 52, 75][s],
      cover: const [
        'assets/images/bg_hammerhead_shark.png',
        'assets/images/bg_sperm_whale.png',
        'assets/images/bg_colossal_squid.png',
        'assets/images/bg_abyssal_anglerfish.png',
        'assets/images/bg_giant_oarfish.png',
      ][s],
      events: events,
      bossReward: const [
        'CRIMSON MAKO hull',
        'CAVITATION DART hull',
        'MANTA SOVEREIGN hull',
        'ABYSSAL VIPER hull',
        'TRENCH LEVIATHAN hull',
      ][s],
    );
  });

  static CareerEvent? byId(String id) {
    for (final s in series) {
      for (final e in s.events) {
        if (e.id == id) return e;
      }
    }
    return null;
  }

  static CareerEvent? next(CareerEvent e) {
    final s = series[e.series - 1];
    if (e.index + 1 < s.events.length) return s.events[e.index + 1];
    if (e.series < series.length) return series[e.series].events.first;
    return null;
  }

  static int get maxStars => series.fold(0, (a, s) => a + s.maxStars);
}

/// Achievement ladder (stat → target → Pearl reward).
class Achievement {
  const Achievement(
    this.id,
    this.title,
    this.text,
    this.stat,
    this.target,
    this.pearls,
  );
  final String id;
  final String title;
  final String text;
  final String stat;
  final int target;
  final int pearls;

  static const List<Achievement> all = [
    Achievement(
      'first_dive',
      'First Dive',
      'Finish your first race',
      'races',
      1,
      5,
    ),
    Achievement('races_25', 'Regular', 'Finish 25 races', 'races', 25, 10),
    Achievement(
      'races_100',
      'Trench Veteran',
      'Finish 100 races',
      'races',
      100,
      25,
    ),
    Achievement('wins_10', 'Lantern Touched', 'Win 10 races', 'wins', 10, 10),
    Achievement('wins_50', 'Return Collector', 'Win 50 races', 'wins', 50, 25),
    Achievement(
      'hits_50',
      'Sharpshooter',
      'Land 50 weapon hits',
      'hits',
      50,
      10,
    ),
    Achievement(
      'hits_250',
      'Menace of the Deep',
      'Land 250 weapon hits',
      'hits',
      250,
      25,
    ),
    Achievement(
      'grazes_200',
      'Crystal Skimmer',
      'Graze 200 Lumen crystals',
      'grazes',
      200,
      10,
    ),
    Achievement(
      'grazes_1000',
      'Lumen Addict',
      'Graze 1,000 Lumen crystals',
      'grazes',
      1000,
      25,
    ),
    Achievement(
      'depth_100',
      'Metric Century',
      'Dive 100 km in total',
      'metres',
      100000,
      10,
    ),
    Achievement(
      'depth_1000',
      'Mariana Million',
      'Dive 1,000 km in total',
      'metres',
      1000000,
      30,
    ),
    Achievement(
      'specials_25',
      'Signature Move',
      'Use your pilot special 25 times',
      'specials',
      25,
      10,
    ),
    Achievement(
      'eels_20',
      'Live Wire',
      'Graze 20 eels or stingrays',
      'creatureGrazes',
      20,
      10,
    ),
    Achievement(
      'stars_30',
      'Rising Star',
      'Earn 30 career stars',
      'stars',
      30,
      15,
    ),
    Achievement(
      'stars_90',
      'Constellation',
      'Earn 90 career stars',
      'stars',
      90,
      40,
    ),
    Achievement(
      'upgrades_20',
      'Shipwright',
      'Buy 20 ship upgrades',
      'upgrades',
      20,
      10,
    ),
    Achievement('ships_4', 'Fleet Admiral', 'Own 4 ships', 'ships', 4, 15),
    Achievement(
      'drones_100',
      'Range Master',
      'Destroy 100 drone-mines',
      'drones',
      100,
      10,
    ),
  ];
}
