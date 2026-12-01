import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

RaceSim _botRace(int seed) => RaceSim(
  seed: seed,
  setups: const [
    RacerSetup(pilot: PilotSpec.nami, callsign: 'A', botTier: 3),
    RacerSetup(pilot: PilotSpec.ozias, callsign: 'B', botTier: 2),
    RacerSetup(pilot: PilotSpec.varga, callsign: 'C', botTier: 2),
    RacerSetup(pilot: PilotSpec.wick, callsign: 'D', botTier: 1),
  ],
);

Map<RaceEventType, int> _run(RaceSim sim, {int maxTicks = 60 * 120}) {
  final counts = <RaceEventType, int>{};
  for (var i = 0; i < maxTicks; i++) {
    sim.step();
    for (var e = 0; e < sim.events.count; e++) {
      final t = sim.events[e].type;
      counts[t] = (counts[t] ?? 0) + 1;
    }
    if (sim.racers.every((r) => r.finished)) break;
  }
  return counts;
}

void main() {
  test('every generated trench is passable', () {
    for (var seed = 1; seed <= 40; seed++) {
      final t = TrenchTrack.generate(seed * 7919);
      for (var y = 0.0; y < t.finishY; y += 10) {
        final l = t.leftAt(y);
        final r = t.rightAt(y);
        final half = t.islandHalfAt(y);
        if (half > 0.5) {
          final cx = t.islandCxAt(y);
          final widest = [(cx - half) - l, r - (cx + half)].reduce((a, b) => a > b ? a : b);
          expect(widest, greaterThan(70), reason: 'seed $seed y $y island channels');
        } else {
          expect(r - l, greaterThan(180), reason: 'seed $seed y $y width');
        }
      }
      expect(t.caches, isNotEmpty);
      expect(t.crystals.length, greaterThan(25));
    }
  });

  test('bot races finish in the target window with real interaction', () {
    final times = <double>[];
    final totals = <RaceEventType, int>{};
    for (var seed = 1; seed <= 12; seed++) {
      final sim = _botRace(seed * 104729);
      final counts = _run(sim);
      counts.forEach((k, v) => totals[k] = (totals[k] ?? 0) + v);
      expect(sim.racers.every((r) => r.finished), isTrue, reason: 'seed $seed');
      for (final r in sim.racers) {
        times.add(r.finishTime!);
      }
      // Print a short race report for tuning.
      final winner = sim.racers.reduce((a, b) => a.finishTime! < b.finishTime! ? a : b);
      // ignore: avoid_print
      print('seed $seed winner ${winner.callsign} '
          '${winner.finishTime!.toStringAsFixed(1)}s '
          'spread ${(sim.racers.map((r) => r.finishTime!).reduce((a, b) => a > b ? a : b) - winner.finishTime!).toStringAsFixed(1)}s '
          'hits ${counts[RaceEventType.shotHit] ?? 0}');
    }
    final avg = times.reduce((a, b) => a + b) / times.length;
    // Every rulebook system must actually occur across the sample.
    for (final t in [
      RaceEventType.weaponFire,
      RaceEventType.shotHit,
      RaceEventType.novaHit,
      RaceEventType.lanceFire,
      RaceEventType.fusionBlast,
      RaceEventType.flakBounce,
      RaceEventType.towHit,
      RaceEventType.swarmHit,
      RaceEventType.cutterHit,
      RaceEventType.creatureShock,
      RaceEventType.creatureGraze,
      RaceEventType.urchinBurst,
      RaceEventType.kelpEnter,
      RaceEventType.currentEnter,
      RaceEventType.jellyCleared,
    ]) {
      expect(totals[t] ?? 0, greaterThan(0), reason: '$t never happened');
    }
    // ignore: avoid_print
    print('average finish ${avg.toStringAsFixed(1)}s');
    // ignore: avoid_print
    print('totals: ${totals.entries.map((e) => '${e.key.name}=${e.value}').join(' ')}');
    expect(avg, inInclusiveRange(48, 72));
  });

  test('simulation is deterministic', () {
    final a = _botRace(424242);
    final b = _botRace(424242);
    _run(a);
    _run(b);
    for (var i = 0; i < 4; i++) {
      expect(a.racers[i].finishTime, b.racers[i].finishTime);
      expect(a.racers[i].x, b.racers[i].x);
    }
  });

  test('metres mapping hits 11,000 m at the Lantern', () {
    expect(
      DescentTuning.metresStart + DescentTuning.finishY * DescentTuning.metresPerPx,
      closeTo(11000, 1),
    );
  });
}
