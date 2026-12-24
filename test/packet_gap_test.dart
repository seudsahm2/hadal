import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/race_timing.dart';
import 'package:hadal/features/multiplayer/data/rival_motion.dart';

import '../tools/shelf_freeze.dart' as combat;
import '../tools/shelf_gap.dart' show worst;

void main() {
  test('short gaps glide, long gaps hold, the race never changes', () {
    for (final (gap, hold, jump) in [
      (0.0, 0.0, .5),
      (.215, 0.0, .5),
      (.5, .02, 1.5),
      (.8, .25, 4.0),
      (1.3, .75, 10.0),
    ]) {
      final r = worst(gap, seeds: const [45672]);
      expect(r.same, isTrue, reason: '$gap s changed the race');
      expect(r.solid, 0, reason: '$gap s drew a ship inside rock');
      expect(r.back, lessThan(.01), reason: '$gap s moved backwards');
      expect(r.hold, lessThanOrEqualTo(hold), reason: '$gap s froze');
      expect(r.jump, lessThanOrEqualTo(jump), reason: '$gap s jumped');
    }
  });

  test('a stunned or broken ship keeps drifting through short gaps', () {
    var hurt = 0;
    for (var seed = 1; seed <= 6; seed++) {
      final r = combat.race(seed * 7919, .2, 1.1);
      hurt += r['hurt glides'] ?? 0;
      expect(r['freezes'], 0, reason: 'course ${seed * 7919}: $r');
      expect(r['backwards'] ?? 0, 0);
    }
    expect(hurt, greaterThan(0));
  });

  test('a glide is bounded and stops when it is not allowed', () {
    ConfirmedClock started() {
      final clock = ConfirmedClock();
      clock.budget(RaceSim.dt, 6, false);
      clock.played();
      return clock;
    }

    final clock = started();
    for (var i = 0; i < 600; i++) {
      expect(clock.budget(RaceSim.dt, 0, false, glide: true), lessThan(2));
    }
    final far = clock.remainder(true, gliding: true);
    expect(far, greaterThan(.3));
    expect(far, lessThanOrEqualTo(RaceSim.dt + ConfirmedClock.glideLimit));
    clock.budget(RaceSim.dt, 0, false);
    expect(clock.remainder(true, gliding: true), far);
    expect(clock.remainder(true), RaceSim.dt);
  });

  test('timing separates packet gaps from visible freezes', () {
    final t = RaceTiming();
    var us = 0;
    double tick = 0;
    void paint(int frames, double speed) {
      for (var i = 0; i < frames; i++) {
        us += 16667;
        tick += speed;
        t.shown(tick, us);
      }
    }

    paint(30, 1);
    paint(20, .6);
    expect(t.summary()['seen'], 0);
    paint(12, 0);
    paint(30, 1);
    expect(t.summary()['seen'], 1);
    expect(t.summary()['seenMax'], closeTo(200, 2));
    paint(1, 10);
    expect(t.summary()['jumpTicks'], 9);
  });
}
