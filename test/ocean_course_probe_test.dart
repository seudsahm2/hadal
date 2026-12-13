import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

void main() {
  test('probe: bots lap the ocean course', () {
    for (final seed in [1, 2, 3]) {
      final sim = RaceSim(
        seed: seed,
        setups: [
          for (var i = 0; i < 4; i++)
            RacerSetup(pilot: PilotSpec.all[i % PilotSpec.all.length], callsign: 'B$i', botTier: 1 + i % 3),
        ],
      );
      var scrapes = 0, heads = 0, rings = 0, knives = 0, bumps = 0, rolls = 0;
      final stuck = <String>[];
      final recent = <int, List<String>>{};
      final where = <String, int>{};
      final lastY = [for (final r in sim.racers) r.y];
      var t = 0;
      while (sim.phase != RacePhase.finished && t < 60 * 140) {
        sim.step();
        t++;
        for (var i = 0; i < sim.events.count; i++) {
          final e = sim.events[i];
          if (e.racer >= 0) (recent[e.racer] ??= []).add(e.type.name);
          switch (e.type) {
            case RaceEventType.scrape || RaceEventType.wingClip: scrapes++;
            case RaceEventType.headOn: heads++; final sec = sim.track.course.sectionAt(e.y); where[sec.piece?.name ?? 'road'] = (where[sec.piece?.name ?? 'road'] ?? 0) + 1;
            case RaceEventType.ringPass: rings++;
            case RaceEventType.knifeThread: knives++;
            case RaceEventType.bump: bumps++;
            case RaceEventType.barrelRoll: rolls++;
            default:
          }
        }
        if (t % 120 == 0 && sim.phase == RacePhase.racing) {
          for (final r in sim.racers) {
            if (!r.finished && r.y - lastY[r.index] < 200) {
              stuck.add('r${r.index}@${r.y.toStringAsFixed(0)} h${r.h.toStringAsFixed(0)} x${r.x.toStringAsFixed(0)} ${(recent[r.index] ?? []).toSet()}');
            }
            recent[r.index] = [];
            lastY[r.index] = r.y;
          }
        }
      }
      final times = [for (final r in sim.racers) r.finishTime?.toStringAsFixed(1) ?? 'DNF'];
      // ignore: avoid_print
      print('seed $seed len ${sim.track.lapLength.toStringAsFixed(0)} times $times scrapes $scrapes headOn $heads rings $rings knife $knives bumps $bumps rolls $rolls headOnAt $where');
      // ignore: avoid_print
      if (stuck.isNotEmpty) print('  stuck: ${stuck.take(12).join(', ')}');
    }
  });
}
