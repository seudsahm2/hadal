import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/career/career_data.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/bot_pilot.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/race_factory.dart';

/// The career must ramp: a beginner (tier-1 driving) in the free starter
/// hull with no upgrades wins the opening races, while the late series
/// still challenge an average player. Mean finishing place per series over
/// the race-mode events, several seeds each.
void main() {
  double meanPlace(int series, int skill, {int seeds = 4}) {
    final places = <int>[];
    for (final e in Career.series[series].events) {
      if (e.mode != RaceMode.race) continue;
      for (var k = 0; k < seeds; k++) {
        final p = DescentProgress(shipClass: {ShipId.rov7: e.classIndex});
        final base = RaceFactory.career(e, p);
        final sim = RaceSim(seed: base.seed + k * 131, setups: base.setups, mode: base.mode);
        final h = sim.human!;
        final driver = BotPilot(h, skill, 991 + k);
        for (var i = 0; i < 60 * 150 && sim.phase != RacePhase.finished; i++) {
          driver.think(sim);
          sim.step();
        }
        places.add(sim.finalStandings().indexOf(h) + 1);
      }
    }
    return places.reduce((a, b) => a + b) / places.length;
  }

  test('difficulty ramps from beginner-friendly to demanding', () {
    final novice = [for (var s = 0; s < 5; s++) meanPlace(s, 1)];
    final average = [for (var s = 0; s < 5; s++) meanPlace(s, 2)];
    // ignore: avoid_print
    print('\nmean place  beginner ${novice.map((v) => v.toStringAsFixed(2)).toList()}'
        '\n            average  ${average.map((v) => v.toStringAsFixed(2)).toList()}');
    expect(novice[0], lessThanOrEqualTo(2.0), reason: 'series 1 must be winnable by a beginner');
    expect(average[0], lessThanOrEqualTo(1.6), reason: 'an average player dominates series 1');
    expect(novice[4], greaterThan(novice[0] + 0.5), reason: 'the final series must be harder');
    expect(average[4], greaterThanOrEqualTo(2.0), reason: 'the final series challenges an average player');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
