import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Oceans rebuilt "one at a time" from the designer originals (Sunlit
/// Vortex Shelf, Volcanic Helix): every structure is drawn rigidly and the
/// course rides its own road. The lane is open with headroom, curves stay
/// readable at race speed, and a hands-off human (pilot assist) threads them
/// with only occasional glancing contact ("bumped again and again" was the
/// playtest complaint).
void main() {
  const rebuilt = {
    OceanId.sunlitShelf: ['canyon_road', 'ruins_avenue', 'caldera', 'charybdis'],
    OceanId.volcanicHelix: ['magma_helix', 'geo_escalator', 'hydro_helix', 'tectonic_road'],
    OceanId.spireColonnade: ['spire_road', 'needle_road', 'gorge_road', 'cascade_road'],
    OceanId.frostShelf: ['glacial_road', 'chasm_road', 'frost_road', 'gorge_road'],
  };

  for (final MapEntry(key: ocean, value: names) in rebuilt.entries) {
    test('${ocean.name} races its structures rigidly on their roads', () {
      final course = OceanCourse.of(ocean);
      expect(course.pieces.map((p) => p.name).toList(), names);
      expect(course.laps, 1, reason: 'four structures make one long lap, not repeated short laps');
      for (final p in course.pieces) {
        expect(p.rigid, isTrue, reason: '${p.name} drawn as authored');
        // Curves no tighter than ~600 units: the road ahead stays on screen.
        for (var v = 40.0; v < p.length - 40; v += 20) {
          final dh = (p.pathHeading(v + 20) - p.pathHeading(v - 20)).abs();
          expect(40 / (dh + 1e-9), greaterThan(600), reason: '${p.name} curve radius at $v');
          expect(p.laneR(v) - p.laneL(v), greaterThan(110), reason: '${p.name} lane at $v');
          expect(p.ceilAt(v) - p.lineW(v), greaterThan(40), reason: '${p.name} headroom at $v');
        }
        // Elevation follows the road through the structure.
        expect(course.elevation(p.s1 - 1) - course.elevation(p.s0), closeTo(p.pathY(p.length), 80),
            reason: '${p.name} elevation');
      }
    });

    test('${ocean.name}: hands-off pilot threads every structure with few contacts', () {
      final course = OceanCourse.of(ocean);
      final contacts = <String, int>{};
      var hullLoss = 0.0;
      const seeds = 3;
      for (var seed = 0; seed < seeds; seed++) {
        final sim = RaceSim(seed: 77 + seed, ocean: ocean, setups: [
          RacerSetup(pilot: PilotSpec.all[0], callsign: 'ME', isHuman: true, loadout: ShipLoadout.of(ShipSpec.all[seed % 8])),
          for (var k = 1; k < 4; k++)
            RacerSetup(pilot: PilotSpec.all[k], callsign: 'B$k', botTier: 1, loadout: ShipLoadout.of(ShipSpec.all[k])),
        ]);
        final me = sim.racers[0];
        for (var i = 0; i < 60 * 180 && sim.phase != RacePhase.finished; i++) {
          sim.step();
          for (var e = 0; e < sim.events.count; e++) {
            final ev = sim.events[e];
            if (ev.racer != 0) continue;
            final hit = ev.type == RaceEventType.scrape || ev.type == RaceEventType.wingClip || ev.type == RaceEventType.headOn;
            final p = sim.track.course.pieceAt(ev.y);
            // Deliberate slalom misses are measured against steered runs in
            // sunlit_shelf_test. Keep counting all incidental wall collisions.
            if (hit && sim.track.passageAt(ev.y,195)!=null) continue;
            if (hit && p != null) contacts[p.name] = (contacts[p.name] ?? 0) + 1;
          }
        }
        expect(me.finished, isTrue);
        // No bot gets stuck in a structure (the slowest may still be on its
        // way when the race closes).
        final total = sim.track.course.length * course.laps;
        for (final r in sim.racers) {
          expect(r.finished || r.y - sim.track.course.gateS > 0.9 * total, isTrue, reason: '${r.callsign} progress');
        }
        hullLoss += me.loadout.maxHull - me.hull;
      }
      final passes = seeds * course.laps;
      // ignore: avoid_print
      print('${ocean.name} contacts per pass: ${{for (final n in names) n: ((contacts[n] ?? 0) / passes).toStringAsFixed(2)}}'
          '  mean hull loss ${(hullLoss / seeds).toStringAsFixed(0)}');
      for (final n in names) {
        expect((contacts[n] ?? 0) / passes, lessThan(2.0), reason: '$n contacts');
      }
    }, timeout: const Timeout(Duration(minutes: 4)));
  }
}
