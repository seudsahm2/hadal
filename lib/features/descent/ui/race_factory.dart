import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/descent_rng.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/story/descent_story.dart';

abstract final class RaceFactory {
  /// Echo skill scales with Depth Rank so early quick races are winnable.
  static List<int> tiersFor(int rank) {
    if (rank < 60) return const [1, 1, 2];
    if (rank < 150) return const [1, 2, 2];
    if (rank < 400) return const [2, 2, 2];
    if (rank < 750) return const [2, 2, 3];
    if (rank < 1200) return const [2, 3, 3];
    return const [3, 3, 3];
  }

  static const _rivalShips = [ShipId.kestrel, ShipId.bastion, ShipId.specter, ShipId.mako, ShipId.wraith];

  static RacerSetup _human(DescentProgress p) =>
      RacerSetup(pilot: PilotSpec.of(p.pilot), callsign: 'YOU', isHuman: true, loadout: p.loadout);

  static List<RacerSetup> _rivals(DescentRng rng, DescentProgress p, int count, int classIndex, List<int> tiers) {
    final pilots = PilotSpec.all.where((x) => x.id != p.pilot).toList();
    final names = List<String>.of(DescentStory.echoNames);
    return [
      for (var i = 0; i < count; i++)
        RacerSetup(
          pilot: pilots[(i + rng.nextInt(3)) % pilots.length],
          callsign: 'ECHO·${names.removeAt(rng.nextInt(names.length))}',
          botTier: tiers[i % tiers.length],
          loadout: ShipLoadout.bot(ShipSpec.of(_rivalShips[rng.nextInt(_rivalShips.length)]), classIndex, tiers[i % tiers.length]),
        ),
    ];
  }

  static List<RacerSetup> _shuffleIn(DescentRng rng, RacerSetup me, List<RacerSetup> rivals) {
    final list = [...rivals];
    list.insert(rng.nextInt(list.length + 1), me);
    return list;
  }

  static RaceConfig descent(DescentProgress p, {int? seed}) {
    final s = seed ?? (DateTime.now().microsecondsSinceEpoch & 0x7FFFFFFF);
    final rng = DescentRng(s ^ 0x51);
    final cls = p.classOf(p.ship);
    return RaceConfig(
      seed: s,
      setups: _shuffleIn(rng, _human(p), _rivals(rng, p, 3, cls, tiersFor(p.rank))),
      label: 'QUICK RACE',
      allowedWeapons: p.weapons,
    );
  }

  static RaceConfig daily(DescentProgress p) {
    final s = dailySeed(todayKey());
    final rng = DescentRng(s ^ 0x51);
    return RaceConfig(
      seed: s,
      setups: _shuffleIn(rng, _human(p), _rivals(rng, p, 3, p.classOf(p.ship), const [2, 2, 3])),
      label: 'DAILY SHIFT',
      isDaily: true,
      allowedWeapons: p.weapons,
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
          botTier: 3,
          loadout: ShipLoadout.of(ShipSpec.of(e.bossShip ?? ShipId.mako), classIndex: e.classIndex, levels: const [5, 5, 5, 5]),
        );
        setups = [me, boss];
      case RaceMode.echoTrail:
        final leader = RacerSetup(
          pilot: PilotSpec.all[(e.series + 2) % PilotSpec.all.length],
          callsign: 'THE ECHO',
          botTier: 2,
          loadout: ShipLoadout.bot(ShipSpec.wraith, e.classIndex, 2),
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
      allowedWeapons: p.weapons,
      eventId: e.id,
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
