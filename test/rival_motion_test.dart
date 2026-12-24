import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/rival_motion.dart';

void main() {
  late BattleSession session;
  late RaceSim sim;
  late Racer pilot, rival;
  late RivalMotion motion;
  late RivalOffset delta;
  const dt = RaceSim.dt;
  setUp(() {
    session = BattleSession()
      ..count = 2
      ..seat = 1;
    sim = RaceSim(
      seed: 4242,
      authoritative: true,
      viewerSeat: 1,
      setups: session.roster,
      laps: 1,
    )..phase = RacePhase.racing;
    pilot = sim.viewPilot!;
    rival = sim.racers.first;
    final y = sim.track.startY + 700;
    for (final r in sim.racers) {
      r.y = r.prevY = y + (r == pilot ? 0 : 250);
      r.x = r.prevX = sim.track.lineXAt(r.y);
      r.h = r.prevH = sim.track.lineHAt(r.y);
    }
    motion = session.rivals;
    delta = motion[rival.index];
    motion.update(sim, dt, 1);
  });
  tearDown(() => session.dispose());

  void burst() {
    rival.x += 12;
    rival.y += 18;
    rival.h += 6;
    sim.ticks += 6;
    motion.update(sim, dt, 1);
  }

  void zero(RivalOffset d) => expect((d.x, d.y, d.h), (0.0, 0.0, 0.0));

  test('steady motion and shared forward movement need no delay', () {
    for (var i = 0; i < 10; i++) {
      sim.ticks++;
      rival.x += 1;
      motion.update(sim, dt, 1);
      zero(delta);
    }
    sim.ticks += 5;
    pilot.y += 70;
    rival.y += 70;
    motion.update(sim, dt, 1);
    zero(delta);
  });

  test(
    'only the rival eases after a burst, then settles without another packet',
    () {
      final initial = (rival.x, rival.y, rival.h);
      burst();
      expect(delta.x, inExclusiveRange(-12, 0));
      expect(delta.y, inExclusiveRange(-18, 0));
      expect(delta.h, inExclusiveRange(-6, 0));
      zero(motion[pilot.index]);
      final first = delta.y.abs();
      motion.update(sim, dt, 1);
      expect(delta.y.abs(), lessThan(first));
      for (var i = 0; i < 30; i++) {
        motion.update(sim, dt, 1);
      }
      zero(delta);
      expect(
        (rival.x, rival.y, rival.h),
        (initial.$1 + 12, initial.$2 + 18, initial.$3 + 6),
      );
    },
  );

  test('a blink inside a burst clears the old path', () {
    burst();
    expect(delta.y, isNegative);
    rival.y += 210;
    motion.observeStep(sim);
    rival.prevY = rival.y;
    rival.y += 15;
    sim.ticks += 2;
    motion.update(sim, dt, 1);
    zero(delta);
  });

  for (final reason in [
    'close',
    'hit',
    'bump',
    'finish',
    'DNF',
    'pause',
    'reset',
  ]) {
    test('$reason clears the visual offset', () {
      burst();
      expect(delta.y, isNegative);
      switch (reason) {
        case 'close':
          rival.x = pilot.x;
          rival.y = pilot.y;
          rival.prevY = pilot.y;
          rival.h = pilot.h;
        case 'hit':
          rival.hitFlash = .1;
        case 'bump':
          rival.bumpCooldown = .1;
        case 'finish':
          rival.finishTime = 42;
        case 'DNF':
          sim.retirePilot(rival.index);
        case 'pause':
          session.setActivity(focused: false, hidden: true);
        case 'reset':
          motion.reset();
      }
      motion.update(sim, dt, 1);
      zero(delta);
    });
  }

  test('priming, starvation and catch-up keep the fixed step budget', () {
    final clock = ConfirmedClock();
    expect(clock.budget(dt, 3, false), 0);
    expect(clock.budget(dt, 6, false), 1);
    clock.played();
    expect(clock.budget(.5, 0, false), lessThanOrEqualTo(6));
    expect(clock.remainder(true), dt);
    expect(clock.budget(dt, 240, false), 12);
  });
}
