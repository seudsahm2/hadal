import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/predator.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

void main() {
  final races = [
    for (var seed = 1; seed <= 60; seed++)
      RaceSim(
        seed: seed,
        setups: const [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'A', isHuman: true),
          RacerSetup(pilot: PilotSpec.nami, callsign: 'B', isHuman: true),
        ],
      ),
  ];

  test('a cave stands beside the route, on the side it attacks from', () {
    var caves = 0;
    for (final sim in races) {
      final d = sim.predators.single as ReefDragon;
      final den = guardianDen(sim.track, d);
      if (!den.cave) {
        // Open water: it starts on its swim line.
        expect([den.x, den.y, den.h], [d.xAt(0), d.station, d.hAt(0)]);
        continue;
      }
      caves++;
      final left = sim.track.leftAt(den.y), right = sim.track.rightAt(den.y);
      expect(den.x < left || den.x > right, isTrue, reason: 'in the way');
      expect((den.x - d.midX) * d.side, isPositive);
      expect(den.h, greaterThan(sim.track.floorAt(den.y)));
      expect(den.h, lessThan(sim.track.ceilAt(den.y)));
    }
    // Both kinds belong to the course.
    expect(caves, inInclusiveRange(15, 45));
  });

  test('the jaws are drawn on their swim line before anyone can aim', () {
    for (final sim in races) {
      final d = sim.predators.single as ReefDragon;
      final den = guardianDen(sim.track, d);
      if (!den.cave) continue;
      expect(guardianAside(0), 1);
      final widest = [
        for (var age = 0.0; age < 1; age += .05) (den.x - d.xAt(age)).abs(),
      ].reduce(math.max);
      for (var speed = 200.0; speed <= 1800; speed += 25) {
        // It wakes at the warning range and can be aimed at from 780 away.
        final closing = speed + d.swimSpeed;
        final travel =
            d.swimSpeed * (d.warningRange(speed) - 780) / closing;
        // Less than the half width a shot may miss the weak point by.
        expect(guardianAside(travel) * widest, lessThan(48), reason: '$speed');
      }
    }
  });
}
