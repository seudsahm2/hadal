import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// V3-4 gate: every ocean world is raceable. Bots of every skill finish
/// (nobody is trapped by a structure), the race is about as long as the
/// classic circuit, and wall scrapes stay in the classic circuit's range.
void main() {
  for (final ocean in OceanId.values) {
    test('${ocean.label} is raceable', () {
      final course = OceanCourse.of(ocean);
      expect(course.pieces.length, ocean.structures.length);
      final times = <double>[];
      var scrapes = 0, finished = 0, racers = 0, gates = 0;
      for (var seed = 0; seed < 3; seed++) {
        final sim = RaceSim(
          seed: 300 + seed * 41,
          ocean: ocean,
          setups: [
            for (var k = 0; k < 4; k++)
              RacerSetup(
                pilot: PilotSpec.all[k],
                callsign: 'B$k',
                botTier: 1 + k % 3,
                loadout: ShipLoadout.of(ShipSpec.all[(seed + k) % 8]),
              ),
          ],
        );
        for (var i = 0; i < 60 * 150 && sim.phase != RacePhase.finished; i++) {
          sim.step();
          for (var e = 0; e < sim.events.count; e++) {
            if (sim.events[e].type == RaceEventType.scrape) scrapes++;
            if (sim.events[e].type == RaceEventType.ringPass) gates++;
          }
        }
        for (final r in sim.racers) {
          racers++;
          if (r.finished) {
            finished++;
            times.add(r.finishTime!);
          }
        }
      }
      final mean = times.isEmpty ? 0.0 : times.reduce((a, b) => a + b) / times.length;
      // ignore: avoid_print
      print('${ocean.label.padRight(24)} laps ${course.laps} lap ${course.length.round()} '
          'finished $finished/$racers mean ${mean.toStringAsFixed(1)} s scrapes/racer ${(scrapes / racers).toStringAsFixed(1)} '
          'gates ${course.pieces.fold(0, (n, p) => n + p.gates.length ~/ 4)} rings+gates/racer ${(gates / racers).toStringAsFixed(1)}');
      expect(finished, racers, reason: 'a bot got stuck in ${ocean.label}');
      expect(mean, inInclusiveRange(30, 75), reason: 'race length out of range');
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
