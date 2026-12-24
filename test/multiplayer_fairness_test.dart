import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';
import '../server/battle_room.dart';

RaceSim arena(int seats, {int seed = 4242, bool fair = true}) {
  final sim = BattleRoom(
    List.generate(seats, (i) => 'p$i'),
    seed: seed,
    fairCombat: fair,
  ).sim;
  sim.phase = RacePhase.racing;
  sim.track.caches.clear();
  final y = sim.track.startY + 700;
  for (final r in sim.racers) {
    r
      ..x = sim.track.lineXAt(y)
      ..y = y
      ..h = sim.track.lineHAt(y)
      ..vy = 900
      ..special = 0;
  }
  return sim;
}

int events(RaceSim sim, RaceEventType type) => List.generate(
  sim.events.count,
  (i) => sim.events[i].type,
).where((v) => v == type).length;

void main() {
  for (final leading in [0, 1]) {
    test('first contact wins a contested cache, seat $leading', () {
      final sim = arena(2);
      final a = sim.racers[leading], b = sim.racers[1 - leading];
      final cache = CacheSpot(a.x, a.y + 45, a.h, PowerUp.forceAegis);
      sim.track.caches.add(cache);
      b.y -= 5;
      sim.step();
      expect(a.item, PowerUp.forceAegis);
      expect(b.item, isNull);
      expect(events(sim, RaceEventType.pickup), 1);
      expect(cache.cooldown, DescentTuning.cacheCooldown);
      sim.step();
      expect(events(sim, RaceEventType.pickup), 0);
    });

    test(
      'a closer lateral rival wins the lock at equal range, seat $leading',
      () {
        final sim = arena(3);
        final shooter = sim.racers[2],
            near = sim.racers[leading],
            far = sim.racers[1 - leading];
        near.y += 260;
        far
          ..y += 260
          ..x += 95;
        shooter
          ..item = PowerUp.stingerSwarm
          ..itemPressed = true;
        expect(sim.lockTarget(shooter, shooter.item!), same(near));
        sim.step();
        final shots = sim.shots.where((s) => s.active);
        expect(shots.length, PowerUpTuning.swarmCount);
        expect(shots.every((s) => s.target == near.index), isTrue);
        near.cloakTimer = 2;
        expect(sim.lockTarget(shooter, PowerUp.stingerSwarm), same(far));
        sim.retirePilot(far.index);
        expect(sim.lockTarget(shooter, PowerUp.stingerSwarm), isNull);
      },
    );

    test('shield pressed on impact blocks a hit, seat $leading', () {
      final sim = arena(2);
      final victim = sim.racers[leading], owner = sim.racers[1 - leading];
      owner.y -= 260;
      victim
        ..item = PowerUp.forceAegis
        ..itemPressed = true;
      final hull = victim.hull;
      sim.shots.first
        ..active = true
        ..owner = owner.index
        ..x = victim.x
        ..y = victim.y + 15
        ..h = victim.h;
      sim.step();
      expect(events(sim, RaceEventType.aegisBlock), 1);
      expect(victim.hull, hull);
      expect(victim.stunTimer, 0);
      expect(victim.item, isNull);
      expect(victim.aegisTimer, 0);
      expect(victim.aegisShatter, greaterThan(0));
    });

    test('overlapping shot volumes resolve one closest hit, seat $leading', () {
      final sim = arena(3);
      final near = sim.racers[leading],
          far = sim.racers[1 - leading],
          owner = sim.racers[2];
      owner.y -= 260;
      // Different depths avoid hull contact, but both intersect the shot.
      far.h += 34;
      sim.shots.first
        ..active = true
        ..owner = 2
        ..x = near.x
        ..y = near.y + 15
        ..h = near.h + 10;
      sim.step();
      expect(events(sim, RaceEventType.shotHit), 1);
      expect(near.stunTimer, greaterThan(0));
      expect(far.stunTimer, 0);
    });
  }

  test('exact cache ties are repeatable without fixed seat priority', () {
    int winner(int seed) {
      final sim = arena(2, seed: seed);
      final r = sim.racers.first;
      sim.track.caches.add(CacheSpot(r.x, r.y, r.h, PowerUp.forceAegis));
      sim.step();
      return sim.racers.singleWhere((r) => r.item != null).index;
    }

    final wins = List.generate(8, winner);
    expect(List.generate(8, winner), wins);
    expect(wins.toSet(), {0, 1});
  });

  test('three-hull contact follows geometry under roster reversal', () {
    List<double> result(bool reverse) {
      final sim = arena(3);
      final roles = reverse ? sim.racers.reversed.toList() : sim.racers;
      for (var i = 0; i < 3; i++) {
        roles[i]
          ..x += (i - 1) * 38
          ..vx = (1 - i) * 65.0;
      }
      sim.step();
      expect(events(sim, RaceEventType.bump), greaterThan(0));
      return [
        for (final r in roles) ...[r.x, r.vx, r.hull, r.bumpCooldown],
      ];
    }

    expect(result(true), result(false));
  });

  test('Slipwarp skips caches along the blink and can collect on landing', () {
    final sim = arena(2);
    final pilot = sim.racers.first;
    sim.racers.last.y -= 250;
    pilot
      ..item = PowerUp.slipwarpSurge
      ..itemPressed = true;
    sim.track.caches.addAll([
      CacheSpot(pilot.x, pilot.y + 100, pilot.h, PowerUp.anchorVortex),
      CacheSpot(
        pilot.x,
        pilot.y + PowerUpTuning.slipBlink + 15,
        pilot.h,
        PowerUp.forceAegis,
      ),
    ]);
    sim.step();
    expect(sim.track.caches.first.cooldown, 0);
    expect(pilot.item, PowerUp.forceAegis);
  });

  test('a shield expiring on the impact tick does not block the hit', () {
    final sim = arena(2);
    final victim = sim.racers.last;
    sim.racers.first.y -= 260;
    victim.aegisTimer = RaceSim.dt;
    sim.shots.first
      ..active = true
      ..owner = 0
      ..x = victim.x
      ..y = victim.y + 15
      ..h = victim.h;
    sim.step();
    expect(events(sim, RaceEventType.shotHit), 1);
    expect(events(sim, RaceEventType.aegisBlock), 0);
  });

  test('legacy room retains original pickup order', () {
    final sim = arena(2, fair: false);
    final r = sim.racers.first;
    sim.track.caches.add(CacheSpot(r.x, r.y + 45, r.h, PowerUp.forceAegis));
    sim.racers.last.y += 5;
    sim.step();
    expect(r.item, PowerUp.forceAegis);
  });
}
