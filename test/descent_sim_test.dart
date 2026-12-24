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
  test('every generated course is passable', () {
    for (var seed = 1; seed <= 20; seed++) {
      final t = TrenchTrack.generate(seed * 7919);
      for (var y = 0.0; y < t.lapLength; y += 10) {
        final w = t.rightAt(y) - t.leftAt(y);
        final piece = t.course.pieceAt(y);
        if (piece == null) {
          expect(w, greaterThan(150), reason: 'seed $seed y $y road width');
        } else {
          // Inside set pieces the racing line must be open water.
          expect(t.solidAt(t.lineXAt(y), y, t.lineHAt(y)), isFalse, reason: '${piece.name} line blocked at $y');
        }
      }
      expect(t.caches, isNotEmpty);
      // Arch slaloms start after the warm-up roads (gentle opening).
      expect(t.rings.length, greaterThanOrEqualTo(6));
      expect(t.gates, isNotEmpty);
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
    // Jelly clears, urchin bursts and creature grazes are rare (~1 race in 6) and bot paths are chaotic, so a
    // 12-race sample can miss them by chance (it did once hull HP shifted the
    // lines). Widen the sample for coverage only, until it shows up.
    for (var seed = 13;
        seed <= 48 && ((totals[RaceEventType.jellyCleared] ?? 0) == 0 || (totals[RaceEventType.urchinBurst] ?? 0) == 0 || (totals[RaceEventType.creatureGraze] ?? 0) == 0);
        seed++) {
      _run(_botRace(seed * 104729)).forEach((k, v) => totals[k] = (totals[k] ?? 0) + v);
    }
    // Every rulebook system must actually occur across the sample.
    for (final t in [
      RaceEventType.shotHit,
      RaceEventType.novaHit,
      RaceEventType.itemUse,
      RaceEventType.towHit,
      RaceEventType.swarmHit,
      RaceEventType.anchored,
      RaceEventType.disrupted,
      RaceEventType.creatureGraze,
      RaceEventType.urchinBurst,
      RaceEventType.currentEnter,
      RaceEventType.jellyCleared,
    ]) {
      expect(totals[t] ?? 0, greaterThan(0), reason: '$t never happened');
    }
    // ignore: avoid_print
    print('average finish ${avg.toStringAsFixed(1)}s');
    // ignore: avoid_print
    print('totals: ${totals.entries.map((e) => '${e.key.name}=${e.value}').join(' ')}');
    expect(avg, inInclusiveRange(34, 52));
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
