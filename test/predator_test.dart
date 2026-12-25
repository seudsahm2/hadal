import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/predator.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

/// Nothing like the Crush-Jaw: it waits in a hole and never moves.
class HoleEel extends Predator {
  HoleEel(super.y, this.x, this.height);
  final double x;
  bool awake = false;
  @override
  final double height;
  @override
  String get name => 'HOLE EEL';
  @override
  bool get active => awake;
  @override
  bool get armed => awake;
  @override
  double get eyeX => x;
  @override
  double get escapeX => x - 120;
  @override
  double get side => 1;
  @override
  PredatorBite get bite => const (stun: .3, hull: 10, slow: .8, shove: 90);
  @override
  int get hitsToStun => 1;
  @override
  double warningRange(double speed) => 600;
  @override
  void advance(double now, double dt, Iterable<Racer> racers) {
    prevY = y;
    if (awake) age += dt;
    if (!awake && racers.any((r) => y - r.y < 600)) {
      awake = true;
      wokeAt = now;
    }
  }

  @override
  bool snapsAt(double x, double h) => (x - eyeX).abs() < 100;
  @override
  bool catches(double x, double h, double f) => (x - eyeX).abs() < 50;
  @override
  bool canAim(Racer r, double time) => awake && y > r.y;
  @override
  ({double flight, double x, double h}) meet(Shot shot) =>
      (flight: (y - shot.y) / shot.vy, x: x, h: height);
  @override
  bool isHitBy(Shot shot, double time) =>
      (y - shot.y).abs() < 35 && (x - shot.x).abs() < 40;
  @override
  void strike(double time) => strikeAt = time;
}

void main() {
  test('another animal warns, bites, misses and is stunned the same way', () {
    final sim = RaceSim(
      seed: 3,
      authoritative: true,
      fairCombat: true,
      setups: [
        for (final name in ['CAUGHT', 'CLOSE', 'FAR'])
          RacerSetup(pilot: PilotSpec.nami, callsign: name, isHuman: true),
      ],
    );
    while (sim.phase == RacePhase.countdown) {
      sim.step();
    }
    final [caught, close, far] = sim.racers;
    final eel = HoleEel(caught.y + 900, TrenchTrack.center, caught.h);
    // Open water. The animal that lives here moves out.
    sim.predators
      ..clear()
      ..add(eel);
    final seen = <(RaceEventType, int)>[];
    void step() {
      // Held on three lines past the hole, so only the animal matters.
      for (final (r, x) in [(caught, 0.0), (close, 75.0), (far, -140.0)]) {
        r
          ..x = TrenchTrack.center + x
          ..h = eel.height
          ..vx = 0
          ..rescueTimer = 0;
      }
      sim.step();
      for (var i = 0; i < sim.events.count; i++) {
        final e = sim.events[i];
        if (e.type.name.startsWith('dragon')) seen.add((e.type, e.racer));
      }
    }

    final hull = caught.hull;
    while (sim.time < 6 && eel.passed != 7) {
      step();
    }
    int count(RaceEventType type) => seen.where((e) => e.$1 == type).length;
    expect(count(RaceEventType.dragonWarning), 3);
    expect(
      seen.where((e) => e.$1 == RaceEventType.dragonBite),
      unorderedEquals([
        (RaceEventType.dragonBite, 0),
        (RaceEventType.dragonBite, 1),
      ]),
    );
    expect(caught.stunned, isTrue);
    expect(hull - caught.hull, greaterThanOrEqualTo(10));
    expect(caught.escapes, 0);
    expect(close.escapes, 1);
    expect(far.escapes, 0);
    expect([caught.lumen, close.lumen, far.lumen], [0, eel.escapeReward, 0]);
    expect(
      seen.where((e) => e.$1 == RaceEventType.dragonEscape),
      [(RaceEventType.dragonEscape, 1)],
    );

    // One hit is enough for this one, and it stays quiet afterwards.
    eel.y = eel.prevY = far.y + 400;
    far.item = PowerUp.apexTrident;
    far.itemPressed = true;
    while (sim.time < 12 && eel.stunnedUntil == 0) {
      step();
    }
    expect(eel.stunnedUntil, closeTo(sim.time + eel.stunSeconds, 1e-9));
    expect(seen.last, (RaceEventType.dragonStagger, 2));
  });
}
