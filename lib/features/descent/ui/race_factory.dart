import 'package:hadal/core/dev/dev_mode.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/story/descent_story.dart';

abstract final class RaceFactory {
  /// Echo skill scales with Depth Rank so early quick races are winnable.
  static List<int> tiersFor(int rank) {
    if (rank < 150) return const [1, 1, 1];
    if (rank < 400) return const [1, 1, 2];
    if (rank < 750) return const [1, 2, 2];
    if (rank < 1200) return const [2, 2, 2];
    if (rank < 1800) return const [2, 2, 3];
    return const [2, 3, 3];
  }

  /// Rival hulls by bot tier: easy Echoes fly starter hulls, only the
  /// hardest get the fast late-game ships.
  static List<ShipId> _rivalShips(int tier) => switch (tier) {
    1 => const [ShipId.rov7, ShipId.barracuda, ShipId.shadowRay],
    2 => const [ShipId.rov7, ShipId.shadowRay, ShipId.barracuda, ShipId.viper],
    _ => const [ShipId.shadowRay, ShipId.viper, ShipId.barracuda, ShipId.mako, ShipId.dart],
  };

  static RacerSetup _human(DescentProgress p) => RacerSetup(
    pilot: PilotSpec.of(p.pilot),
    callsign: 'YOU',
    isHuman: true,
    loadout: p.loadout,
  );

  static List<RacerSetup> _rivals(
    DescentRng rng,
    DescentProgress p,
    int count,
    int classIndex,
    List<int> tiers,
  ) {
    final pilots = PilotSpec.all.where((x) => x.id != p.pilot).toList();
    final names = List<String>.of(DescentStory.echoNames);
    return [
      for (var i = 0; i < count; i++)
        RacerSetup(
          pilot: pilots[(i + rng.nextInt(3)) % pilots.length],
          callsign: 'ECHO·${names.removeAt(rng.nextInt(names.length))}',
          botTier: tiers[i % tiers.length],
          loadout: () {
            final pool = _rivalShips(tiers[i % tiers.length]);
            return ShipLoadout.bot(ShipSpec.of(pool[rng.nextInt(pool.length)]), classIndex, tiers[i % tiers.length]);
          }(),
        ),
    ];
  }

  static List<RacerSetup> _shuffleIn(
    DescentRng rng,
    RacerSetup me,
    List<RacerSetup> rivals,
  ) {
    final list = [...rivals];
    list.insert(rng.nextInt(list.length + 1), me);
    return list;
  }

  /// Oceans open up with Depth Rank (a new one every ~250 rank).
  static List<OceanId> oceansFor(int rank) => [
    for (var i = 0; i < OceanId.values.length; i++)
      if (i == 0 || rank >= 120 + i * 230 || DevMode.instance.unlockAll) OceanId.values[i],
  ];

  static RaceConfig descent(DescentProgress p, {int? seed}) {
    final s = seed ?? (DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF);
    final rng = DescentRng(s ^ 0x51);
    final cls = p.classOf(p.ship);
    final open = oceansFor(p.rank);
    final dev = DevMode.instance.ocean;
    return RaceConfig(
      ocean: dev >= 0 && dev < OceanId.values.length
          ? OceanId.values[dev]
          : open[DescentRng(s ^ 0x0CEA).nextInt(open.length)],
      seed: s,
      setups: _shuffleIn(
        rng,
        _human(p),
        _rivals(rng, p, 3, cls, tiersFor(p.rank)),
      ),
      label: 'QUICK RACE',
    );
  }

  /// What an online race is like, against AI: the same course type, one lap,
  /// and ships that all start equal. Upgrades would teach the wrong timing.
  static RaceConfig practice(DescentProgress p) {
    final s = DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF;
    final rng = DescentRng(s ^ 0x51);
    final ships = List.of(ShipSpec.all);
    return RaceConfig(
      seed: s,
      laps: 1,
      setups: _shuffleIn(
        rng,
        RacerSetup(
          pilot: PilotSpec.nami,
          callsign: 'YOU',
          isHuman: true,
          loadout: ShipLoadout.fair(ShipSpec.of(p.ship)),
        ),
        [
          for (final rival in _rivals(rng, p, 3, 0, tiersFor(p.rank)))
            RacerSetup(
              pilot: rival.pilot,
              callsign: rival.callsign,
              botTier: rival.botTier,
              loadout: ShipLoadout.fair(
                ships.removeAt(rng.nextInt(ships.length)),
              ),
            ),
        ],
      ),
      label: 'PRACTICE',
    );
  }

  static RaceConfig daily(DescentProgress p) {
    final s = dailySeed(todayKey());
    final rng = DescentRng(s ^ 0x51);
    return RaceConfig(
      seed: s,
      setups: _shuffleIn(
        rng,
        _human(p),
        _rivals(rng, p, 3, p.classOf(p.ship), const [2, 2, 3]),
      ),
      label: 'DAILY SHIFT',
      isDaily: true,
      // Everyone races the same ocean on a given day.
      ocean: OceanId.values[DescentRng(s ^ 0x0CEA).nextInt(OceanId.values.length)],
    );
  }

  static RaceConfig career(CareerEvent e, DescentProgress p) {
    final rng = DescentRng(e.seed ^ 0x77);
    final me = _human(p);
    List<RacerSetup> setups;
    switch (e.mode) {
      case RaceMode.race:
      case RaceMode.elimination:
        setups = _shuffleIn(rng, me, _rivals(rng, p, 3, e.classIndex, e.tiers));
      case RaceMode.duel:
        final boss = RacerSetup(
          pilot: PilotSpec.all[(e.series + 1) % PilotSpec.all.length],
          callsign: e.bossName ?? 'BOSS',
          // Bosses grow with the career. The first two are beatable early.
          botTier: e.series <= 2 ? 2 : 3,
          loadout: ShipLoadout.of(
            ShipSpec.of(e.bossShip ?? ShipId.mako),
            classIndex: e.classIndex,
            levels: List.filled(4, (e.series + 2).clamp(2, 5)),
          ),
        );
        setups = [me, boss];
      case RaceMode.echoTrail:
        final leader = RacerSetup(
          pilot: PilotSpec.all[(e.series + 2) % PilotSpec.all.length],
          callsign: 'THE ECHO',
          botTier: 2,
          loadout: ShipLoadout.bot(ShipSpec.dart, e.classIndex, 2),
        );
        setups = [me, leader];
      case RaceMode.timeTrial:
      case RaceMode.targetRange:
        setups = [me];
    }
    return RaceConfig(
      seed: e.seed,
      setups: setups,
      label: e.title.toUpperCase(),
      mode: e.mode,
      timeLimit: e.timeLimit,
      eventId: e.id,
      ocean: e.ocean,
    );
  }

  static RaceConfig attract(int seed) {
    final rng = DescentRng(seed);
    final names = List<String>.of(DescentStory.echoNames);
    return RaceConfig(
      seed: seed,
      setups: [
        for (var i = 0; i < 4; i++)
          RacerSetup(
            pilot: PilotSpec.all[i],
            callsign: names.removeAt(rng.nextInt(names.length)),
            botTier: 2 + (i % 2),
            loadout: ShipLoadout.bot(ShipSpec.all[i], 1, 2),
          ),
      ],
    );
  }
}
