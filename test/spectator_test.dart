import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/spectator.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

void main() {
  RaceSim race({bool online = true}) {
    final sim = RaceSim(
      seed: 5,
      authoritative: online,
      viewerSeat: 0,
      laps: 1,
      setups: [
        for (var i = 0; i < 4; i++)
          RacerSetup(pilot: PilotSpec.nami, callsign: 'P$i', isHuman: true),
      ],
    );
    while (sim.phase != RacePhase.racing) {
      sim.step();
    }
    return sim;
  }

  void wait(RaceSim sim, double seconds) {
    for (var i = 0; i < (seconds / RaceSim.dt).ceil(); i++) {
      sim.step();
    }
  }

  void finish(RaceSim sim, int seat) =>
      sim.racers[seat].y = sim.track.finishY + 1;

  test('the camera follows the race on after the own finish', () {
    final sim = race(), me = sim.racers[0], eye = Spectator();
    for (final (i, r) in sim.racers.indexed) {
      r.y += 300.0 * (4 - i);
    }
    sim.step();
    expect(eye.follow(sim, me), isNull);
    eye.next(sim);
    expect(eye.follow(sim, me), isNull, reason: 'still racing');
    finish(sim, 0);
    sim.step();
    expect(me.finished, isTrue);
    expect(eye.follow(sim, me), isNull, reason: 'the own finish is shown');
    wait(sim, Spectator.settle);
    expect(eye.follow(sim, me)?.index, 1);

    // It stays with a pilot who is overtaken, until asked to change.
    sim.racers[2].y = sim.racers[1].y + 500;
    sim.step();
    expect(eye.follow(sim, me)?.index, 1);
    final seen = <int>{};
    for (var i = 0; i < 3; i++) {
      eye.next(sim);
      seen.add(eye.follow(sim, me)!.index);
    }
    expect(seen, {1, 2, 3});

    // A finish is seen before the camera moves on, a dropout is not waited for.
    while (eye.follow(sim, me)!.index != 2) {
      eye.next(sim);
    }
    finish(sim, 2);
    sim.step();
    expect(eye.follow(sim, me)?.index, 2);
    wait(sim, Spectator.linger);
    expect(eye.follow(sim, me)?.index, 1);
    sim.retirePilot(1);
    expect(eye.follow(sim, me)?.index, 3);

    // The last one home stays in view until the results.
    finish(sim, 3);
    wait(sim, Spectator.linger + .5);
    expect(sim.phase, RacePhase.finished);
    expect(eye.follow(sim, me)?.index, 3);
    eye.next(sim);
    expect(eye.follow(sim, me)?.index, 3);

    // A new race starts with the own ship.
    final again = race();
    expect(eye.follow(again, again.racers[0]), isNull);
  });

  test('offline the race ends with the own finish', () {
    final sim = race(online: false), eye = Spectator();
    finish(sim, 0);
    wait(sim, Spectator.settle + 1);
    expect(eye.follow(sim, sim.racers[0]), isNull);
  });
}
