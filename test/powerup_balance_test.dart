import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Phase V3-3 balance gate: what each power-up actually buys its user in
/// real 4-ship bot races — places gained over the 5 s after using it,
/// relative to what racers in the same place normally do over 5 s (leaders
/// draw shields/traps and can only lose places; back-markers draw Slipwarp
/// and have room to gain — raw deltas would be biased by placement odds).
/// None may be dead weight, none a guaranteed overtake.
void main() {
  test('every power-up earns its slot; none is a free overtake', () {
    final gain = <PowerUp, double>{};
    final uses = <PowerUp, int>{};
    // Baseline: mean place change over 5 s for any racer starting in place p.
    final baseSum = List<double>.filled(5, 0);
    final baseN = List<int>.filled(5, 0);
    final pending = <(PowerUp, int, int)>[]; // (item, place at use, place after)
    const pilots = [PilotSpec.nami, PilotSpec.ozias, PilotSpec.varga, PilotSpec.wick];
    for (var seed = 0; seed < 60; seed++) {
      final sim = RaceSim(seed: 9100 + seed * 13, setups: [
        for (var k = 0; k < 4; k++)
          RacerSetup(
            pilot: pilots[k],
            callsign: 'B$k',
            botTier: 2 + (seed + k) % 2,
            loadout: ShipLoadout.of(ShipSpec.all[(seed + k * 2) % 8]),
          ),
      ]);
      final open = <(int, PowerUp, int, int)>[]; // (racer, item, place, tick)
      final probes = <(int, int, int)>[]; // (racer, place, tick)
      for (var tick = 0; tick < 60 * 120 && sim.phase != RacePhase.finished; tick++) {
        sim.step();
        for (var k = 0; k < sim.events.count; k++) {
          final e = sim.events[k];
          if (e.type == RaceEventType.itemUse) {
            open.add((e.racer, PowerUp.values[e.kind], sim.racers[e.racer].place, tick));
          }
        }
        if (tick % 60 == 0 && sim.phase == RacePhase.racing) {
          for (final r in sim.racers) {
            if (!r.finished) probes.add((r.index, r.place, tick));
          }
        }
        probes.removeWhere((o) {
          if (tick - o.$3 < 300) return false;
          final r = sim.racers[o.$1];
          if (!r.finished) {
            baseSum[o.$2] += o.$2 - r.place;
            baseN[o.$2]++;
          }
          return true;
        });
        open.removeWhere((o) {
          if (tick - o.$4 < 300) return false;
          final r = sim.racers[o.$1];
          if (!r.finished) pending.add((o.$2, o.$3, r.place));
          return true;
        });
      }
    }
    for (final (item, before, after) in pending) {
      final base = baseN[before] == 0 ? 0.0 : baseSum[before] / baseN[before];
      gain[item] = (gain[item] ?? 0) + (before - after) - base;
      uses[item] = (uses[item] ?? 0) + 1;
    }
    final buf = StringBuffer()
      ..writeln()
      ..writeln('power-up            uses   places gained / use (vs same-place baseline)');
    for (final p in PowerUp.values) {
      final n = uses[p] ?? 0;
      buf.writeln('${p.label.padRight(18)}  ${'$n'.padLeft(4)}   ${n == 0 ? '-' : (gain[p]! / n).toStringAsFixed(2)}');
    }
    // ignore: avoid_print
    print(buf);
    for (final p in PowerUp.values) {
      final n = uses[p] ?? 0;
      expect(n, greaterThan(8), reason: '${p.label} rarely used');
      final g = gain[p]! / n;
      expect(g, inInclusiveRange(-0.15, 0.6), reason: '${p.label} gains $g places/use');
    }
  });
}
