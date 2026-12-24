import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';

/// Plays every career event with an ace-level bot in a mid-upgraded ship of
/// the event's class, and reports stars so goals can be tuned.
void main() {
  test('career events are completable and goals are calibrated', () {
    final starsByMode = <RaceMode, List<int>>{};
    for (final series in Career.series) {
      for (final e in series.events) {
        final p = DescentProgress(
          shipClass: {ShipId.rov7: e.classIndex},
          shipLevels: const {ShipId.rov7: [3, 3, 3, 3]},
        );
        final cfg = RaceFactory.career(e, p);
        // One race per event is mostly luck in a two-ship duel.
        for (var k = 0; k < 6; k++) {
        final sim = RaceSim(seed: cfg.seed + k * 101, setups: cfg.setups, mode: cfg.mode, timeLimit: cfg.timeLimit);
        final h = sim.human!;
        for (var i = 0; i < 60 * 120 && sim.phase != RacePhase.finished; i++) {
          sim.bots[h.index].think(sim);
          sim.step();
        }
        expect(sim.phase, RacePhase.finished, reason: '${e.id} never ended');
        final standings = sim.finalStandings();
        final place = standings.indexOf(h) + 1;
        final time = h.finishTime ?? sim.projectedFinish(h);
        final stars = e.starsFor(place: place, racers: sim.racers.length, orbs: h.orbs, score: h.score, time: time, eliminated: h.eliminated);
        starsByMode.putIfAbsent(e.mode, () => []).add(stars);
        // ignore: avoid_print
        print('${e.id} ${e.mode.name.padRight(12)} place $place/${sim.racers.length} '
            'time ${time.toStringAsFixed(1)} orbs ${h.orbs} score ${h.score} '
            'elim ${h.eliminated} → $stars★  goals ${e.goals}');
        }
      }
    }
    // Each mode must be winnable by a strong player (≥1 star on average).
    starsByMode.forEach((mode, list) {
      final avg = list.reduce((a, b) => a + b) / list.length;
      // ignore: avoid_print
      print('${mode.name}: avg ${avg.toStringAsFixed(2)}★');
      expect(avg, greaterThan(0.9), reason: '$mode too hard');
    });
  });
}
