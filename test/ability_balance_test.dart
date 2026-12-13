import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Phase V3-2 balance gate: ship specials in isolation.
///
/// Every racer flies an identical hull that differs ONLY in its special; all
/// 70 four-way combinations of the 8 specials race on several seeds with
/// ace bots (each special fired at its sensible moment). An ability whose
/// mean finishing place drifts far from the field average is over/under
/// powered. Prints the table so tuning is evidence-based.
void main() {
  test('no ship special dominates or is dead weight', () {
    ShipSpec hull(ShipSpecial sp) => ShipSpec(
      id: ShipId.values[sp.index],
      tier: 1,
      modelId: 'balance',
      code: 'BAL',
      name: sp.name,
      sprite: 'pod_vespera_dart.png',
      blurb: '',
      special: sp,
      accel: 0.55,
      speed: 0.6,
      handling: 0.6,
      strength: 0.5,
      mass: 1.2,
    );

    final placeSum = List<double>.filled(ShipSpecial.values.length, 0);
    final wins = List<int>.filled(ShipSpecial.values.length, 0);
    final races = List<int>.filled(ShipSpecial.values.length, 0);
    final used = List<int>.filled(ShipSpecial.values.length, 0);
    const pilots = [PilotSpec.nami, PilotSpec.ozias, PilotSpec.varga, PilotSpec.wick];
    const n = 8;
    var combo = 0;
    for (var a = 0; a < n; a++) {
      for (var b = a + 1; b < n; b++) {
        for (var c = b + 1; c < n; c++) {
          for (var d = c + 1; d < n; d++) {
            final set = [a, b, c, d];
            for (var seed = 0; seed < 6; seed++) {
              combo++;
              // Rotate grid slots and pilots so neither biases a special.
              final order = [for (var k = 0; k < 4; k++) set[(k + seed + combo) % 4]];
              final sim = RaceSim(
                seed: 7000 + combo * 31 + seed,
                setups: [
                  for (var k = 0; k < 4; k++)
                    RacerSetup(
                      pilot: pilots[(k + combo) % 4],
                      callsign: 'B$k',
                      botTier: 3,
                      loadout: ShipLoadout.of(hull(ShipSpecial.values[order[k]])),
                    ),
                ],
              );
              for (var i = 0; i < 60 * 120 && sim.phase != RacePhase.finished; i++) {
                sim.step();
              }
              final standings = sim.finalStandings();
              for (var k = 0; k < 4; k++) {
                final sp = order[k];
                final place = standings.indexOf(sim.racers[k]) + 1;
                placeSum[sp] += place;
                races[sp]++;
                used[sp] += sim.racers[k].specialsUsed;
                if (place == 1) wins[sp]++;
              }
            }
          }
        }
      }
    }
    final buf = StringBuffer('\nspecial                 meanPlace  win%   uses/race\n');
    for (final sp in ShipSpecial.values) {
      final i = sp.index;
      buf.writeln(
        '${sp.name.padRight(22)}  ${(placeSum[i] / races[i]).toStringAsFixed(2)}      '
        '${(100 * wins[i] / races[i]).toStringAsFixed(0).padLeft(3)}%   '
        '${(used[i] / races[i]).toStringAsFixed(2)}',
      );
    }
    // ignore: avoid_print
    print(buf);
    for (final sp in ShipSpecial.values) {
      final mean = placeSum[sp.index] / races[sp.index];
      expect(mean, inInclusiveRange(2.25, 2.75), reason: '${sp.name} mean place $mean');
      expect(used[sp.index] / races[sp.index], greaterThan(0.8), reason: '${sp.name} rarely used');
    }
  });
}
