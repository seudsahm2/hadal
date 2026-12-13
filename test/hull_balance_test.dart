import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Phase V3-3 gate: hull HP ("breach & reboot") is meaningful but rare.
/// 4-ship bot races across the roster: how often hulls go critical and
/// breach, and how much hull a typical racer ends with.
void main() {
  test('breaches are occasional dramatic moments, not constant', () {
    var racers = 0, breaches = 0, critical = 0, racesWithBreach = 0;
    var endHull = 0.0;
    const pilots = [PilotSpec.nami, PilotSpec.ozias, PilotSpec.varga, PilotSpec.wick];
    for (var seed = 0; seed < 40; seed++) {
      final sim = RaceSim(seed: 3100 + seed * 17, setups: [
        for (var k = 0; k < 4; k++)
          RacerSetup(
            pilot: pilots[k],
            callsign: 'B$k',
            botTier: 1 + (seed + k) % 3,
            loadout: ShipLoadout.of(ShipSpec.all[(seed * 3 + k) % 8]),
          ),
      ]);
      var any = false;
      final crit = <int>{};
      for (var i = 0; i < 60 * 120 && sim.phase != RacePhase.finished; i++) {
        sim.step();
        for (var k = 0; k < sim.events.count; k++) {
          final e = sim.events[k];
          if (e.type == RaceEventType.hullCritical) crit.add(e.racer);
        }
      }
      for (final r in sim.racers) {
        racers++;
        breaches += r.breaches;
        if (r.breaches > 0) any = true;
        endHull += r.hull / r.maxHull;
      }
      critical += crit.length;
      if (any) racesWithBreach++;
    }
    final perRacer = breaches / racers;
    final raceShare = racesWithBreach / 40;
    // ignore: avoid_print
    print('breaches/racer ${perRacer.toStringAsFixed(2)}  races with a breach ${(raceShare * 100).toStringAsFixed(0)}%  '
        'went critical ${(100 * critical / racers).toStringAsFixed(0)}%  mean end hull ${(100 * endHull / racers).toStringAsFixed(0)}%');
    expect(perRacer, inInclusiveRange(0.08, 0.45));
    expect(raceShare, inInclusiveRange(0.3, 0.9));
  });
}
