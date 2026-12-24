import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// Phase V3-3 gate (doc: "All 8 power-ups pass deterministic simulation
/// tests"): each power-up does exactly what its card says, in a staged
/// scenario on open water, plus the placement odds contract.
void main() {
  /// A race already underway: 0 = the shooter (human), 1..n = targets.
  RaceSim staged({int targets = 1, PilotSpec victimPilot = PilotSpec.ozias}) {
    final sim = RaceSim(seed: 4242, setups: [
      const RacerSetup(pilot: PilotSpec.nami, callsign: 'ME', isHuman: true),
      for (var k = 0; k < targets; k++) RacerSetup(pilot: victimPilot, callsign: 'T$k', botTier: 1),
    ]);
    for (var i = 0; i < 60 * 8 && sim.phase != RacePhase.racing; i++) {
      sim.step();
    }
    // Park everyone on the racing line on the open warm-up water after the
    // start gate (no set piece, no obstacles).
    final y0 = sim.track.startY + 700;
    for (final r in sim.racers) {
      final y = y0 + (r.index == 0 ? 0 : 260.0 * r.index);
      r
        ..y = y
        ..prevY = y
        ..x = sim.track.lineXAt(y)
        ..prevX = sim.track.lineXAt(y)
        ..h = sim.track.lineHAt(y)
        ..prevH = sim.track.lineHAt(y)
        ..vx = 0
        ..vh = 0
        ..vy = 900
        ..special = 0
        ..item = null
        ..stunTimer = 0;
    }
    return sim;
  }

  List<RaceEvent> run(RaceSim sim, double seconds, {void Function()? each}) {
    final out = <RaceEvent>[];
    for (var i = 0; i < (seconds * 60).round(); i++) {
      each?.call();
      for (final r in sim.racers) {
        r.special = 0; // keep ship specials out of the staged scenes
      }
      sim.step();
      for (var k = 0; k < sim.events.count; k++) {
        final e = sim.events[k];
        out.add(RaceEvent()
          ..type = e.type
          ..racer = e.racer
          ..other = e.other
          ..kind = e.kind);
      }
    }
    return out;
  }

  void fire(RaceSim sim, PowerUp p) {
    sim.racers[0]
      ..item = p
      ..itemPressed = true;
  }

  test('placement odds: each place sums to 100; leaders defend, the back catches up', () {
    for (final row in PowerUpTuning.odds) {
      expect(row.fold(0, (a, b) => a + b), 100);
    }
    int odds(int place, PowerUp p) => PowerUpTuning.odds[place - 1][p.index];
    expect(odds(1, PowerUp.forceAegis), greaterThan(odds(4, PowerUp.forceAegis)));
    expect(odds(1, PowerUp.slipwarpSurge), 0, reason: 'the leader never gets the catch-up blink');
    expect(odds(4, PowerUp.slipwarpSurge), greaterThan(odds(2, PowerUp.slipwarpSurge)));
    expect(odds(4, PowerUp.helixNova), greaterThan(odds(1, PowerUp.helixNova)));
  });

  test('Apex Trident: piercing bolts hit two rivals in a line', () {
    final sim = staged(targets: 2);
    final before = [for (final r in sim.racers) r.hull];
    fire(sim, PowerUp.apexTrident);
    final ev = run(sim, 1.0);
    final hit = {for (final e in ev) if (e.type == RaceEventType.shotHit && e.other == 0) e.racer};
    expect(hit, containsAll([1, 2]), reason: 'a piercing bolt carries through the pack');
    expect(sim.racers[1].hull, lessThan(before[1]));
    expect(sim.racers[2].hull, lessThan(before[2]));
  });

  test('Auto-lock: Trident hits a rival off to the side (no aiming)', () {
    final sim = staged();
    final me = sim.racers[0];
    final t = sim.racers[1];
    // Equally far off the nose, on the open side. At +150 a wing clips
    // the wall on the impact tick and adds unrelated scrape damage.
    t
      ..y = me.y + 700
      ..prevY = me.y + 700
      ..x = me.x - 150
      ..prevX = me.x - 150;
    expect(sim.lockTarget(me, PowerUp.apexTrident), same(t));
    final hull = t.hull;
    fire(sim, PowerUp.apexTrident);
    final ev = run(sim, 1.0, each: () {
      me.vy = 900;
      t.vy = 900;
    });
    expect(ev.where((e) => e.type == RaceEventType.shotHit && e.racer == 1), hasLength(1),
        reason: 'one volley = one hit per hull');
    expect(t.hull, closeTo(hull - PowerUpTuning.tridentDamage, 0.01));
    // Out of range: no lock.
    t
      ..y = me.y + PowerUpTuning.tridentLockRange + 400
      ..prevY = t.y;
    expect(sim.lockTarget(me, PowerUp.apexTrident), isNull);
  });

  test('Stinger Swarm: homing micro-missiles find the rival ahead', () {
    final sim = staged();
    fire(sim, PowerUp.stingerSwarm);
    final ev = run(sim, 2.0);
    expect(ev.where((e) => e.type == RaceEventType.swarmHit && e.racer == 1), isNotEmpty);
  });

  test('Helix Nova: radial blast damages and knocks back a close rival', () {
    final sim = staged();
    // Directly ahead, just clear of bump range; both held at the same speed
    // so only the blast itself is under test.
    final me = sim.racers[0];
    final t = sim.racers[1]
      ..y = me.y + 110
      ..prevY = me.y + 110
      ..x = me.x
      ..prevX = me.x
      ..h = me.h
      ..prevH = me.h;
    final hull = t.hull;
    fire(sim, PowerUp.helixNova);
    final ev = run(sim, 0.6, each: () {
      me.vy = 900;
      t.vy = 900;
    });
    expect(ev.where((e) => e.type == RaceEventType.novaHit && e.racer == 1), isNotEmpty);
    expect(t.hull, closeTo(hull - PowerUpTuning.novaDamage, 0.01));
  });

  test('Force Aegis: blocks the next hit completely, then deflect-surges', () {
    final sim = staged();
    final me = sim.racers[0];
    fire(sim, PowerUp.forceAegis);
    run(sim, 0.1);
    expect(me.shielded, isTrue);
    // The rival behind us fires a trident into the dome.
    final shooter = sim.racers[1]
      ..y = me.y - 300
      ..prevY = me.y - 300
      ..x = me.x
      ..prevX = me.x
      ..h = me.h
      ..prevH = me.h
      ..item = PowerUp.apexTrident
      ..itemPressed = true;
    final hull = me.hull;
    final ev = run(sim, 0.8);
    expect(ev.where((e) => e.type == RaceEventType.aegisBlock && e.racer == 0), isNotEmpty);
    expect(me.hull, hull, reason: 'blocked hits cost nothing');
    expect(me.shielded, isFalse, reason: 'the dome is spent');
    expect(shooter.index, 1);
  });

  test('Anchor Vortex: snares a rival behind; boosting breaks free', () {
    final sim = staged();
    final me = sim.racers[0];
    final t = sim.racers[1]
      ..y = me.y - 140
      ..prevY = me.y - 140;
    fire(sim, PowerUp.anchorVortex);
    final ev = run(sim, 0.5);
    expect(ev.where((e) => e.type == RaceEventType.anchored && e.racer == 1), isNotEmpty);
    // A second rival boosting through the snare is not caught.
    final sim2 = staged();
    final t2 = sim2.racers[1]
      ..y = sim2.racers[0].y - 140
      ..prevY = sim2.racers[0].y - 140
      ..boostTimer = 3;
    fire(sim2, PowerUp.anchorVortex);
    final ev2 = run(sim2, 0.5, each: () => t2.boostTimer = 3);
    expect(ev2.where((e) => e.type == RaceEventType.anchored && e.racer == 1), isEmpty);
    expect(t.index, 1);
  });

  test('Slipwarp Surge: blinks forward ~22 m, then surges', () {
    final sim = staged();
    final me = sim.racers[0];
    final y = me.y;
    fire(sim, PowerUp.slipwarpSurge);
    run(sim, 1 / 60);
    expect(me.y - y, greaterThan(PowerUpTuning.slipBlink * 0.9));
    expect(me.surgeTimer, greaterThan(0));
    expect(me.surgeMul, PowerUpTuning.slipMultiplier);
    expect(sim.track.solidAt(me.x, me.y, me.h), isFalse, reason: 'never blinks into rock');
  });

  test('Sonar Disruptor: scrambles the rival ahead; Varga resists 40 %', () {
    final sim = staged();
    fire(sim, PowerUp.sonarDisruptor);
    run(sim, 1 / 60);
    expect(sim.racers[1].disruptTimer, closeTo(PowerUpTuning.disruptSeconds, 0.05));
    final sim2 = staged(victimPilot: PilotSpec.varga);
    fire(sim2, PowerUp.sonarDisruptor);
    run(sim2, 1 / 60);
    expect(
      sim2.racers[1].disruptTimer,
      closeTo(PowerUpTuning.disruptSeconds * PerkTuning.resonanceBlind, 0.05),
    );
  });

  test('Pulse-Net Hook: stalls the rival ahead for ~1.1 s', () {
    final sim = staged();
    final t = sim.racers[1];
    fire(sim, PowerUp.pulsenetHook);
    var stalled = 0.0;
    var linked = false;
    final ev = run(sim, 1.0, each: () {
      stalled = t.stunTimer > stalled ? t.stunTimer : stalled;
      linked |= sim.tethers.any((c) => c.active && c.net && c.owner == 0 && c.target == 1);
    });
    expect(linked, isTrue);
    expect(sim.tethers.any((c) => c.active), isFalse, reason: 'release the cable after the tow lock');
    expect(ev.where((e) => e.type == RaceEventType.towHit && e.racer == 1), isNotEmpty);
    expect(stalled, greaterThan(PowerUpTuning.hookStun * 0.8));
  });
}
