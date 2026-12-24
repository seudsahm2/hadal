import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/race_clock_sync.dart';
import 'package:hadal/features/multiplayer/data/race_metrics.dart';
import 'package:hadal/features/multiplayer/data/rival_motion.dart';
import '../server/battle_room.dart';

void main() {
  test('only the host stamps the applied input per seat', () {
    final room = BattleRoom(['a', 'b'], seed: 3);
    final a = room.members.first;
    const input = {
      'type': 'input',
      'seq': 1,
      'steer': 0,
      'climb': 0,
      'buttons': 0,
    };
    expect(room.accept(a, {...input, 'ackTick': 999}), isFalse);
    expect(room.accept(a, input), isTrue);
    room.step();
    expect(room.accept(a, input), isFalse);
    room.step();
    room.step();
    final frame = room.takeFrame(includeTiming: true);
    expect(frame['ackTick'], [1, -1]);
    expect(frame['ack'], [1, -1]);
    room.step();
    expect(room.takeFrame().containsKey('ackTick'), isFalse);
  });

  test('batch wait is removed and repeated or legacy acks cannot lock', () {
    var us = 9000000000;
    final metrics = RaceMetrics(monotonicUs: () => us);
    metrics.sent(0);
    metrics.received(0);
    for (int i = 1; i <= 3; i++) {
      metrics.sent(i);
      if (i < 3) us += 50000;
    }
    us += 25000;
    for (int i = 1; i <= 3; i++) {
      if (i < 3) expect(metrics.estimatedHostTick, isNull);
      metrics.received(i, tick: i * 3, applied: i * 3 - 1);
      metrics.received(i, tick: i * 3 + 1, applied: i * 3);
      us += 50000;
    }
    expect(metrics.estimatedHostTick, closeTo(15, 1e-6));
    expect(metrics.playbackTarget, closeTo(7.5, 1e-6));
    metrics.breakWindow();
    expect(metrics.playbackTarget, isNull);
  });

  test('stale or impossible exchanges cannot lock or rewind a clock', () {
    final sync = RaceClockSync();
    for (int i = 1; i <= 3; i++) {
      sync.observe(i * 50000, 125000, i * 3, i * 3 - 1);
    }
    final before = sync.hostTick(150000)!;
    sync.observe(150000, 40000, 12, 11);
    expect(sync.hostTick(150000), before);
    sync.observe(300000, 10000, 15, 13);
    sync.observe(400000, 125000, 18, 15);
    sync.observe(500000, 125000, 21, 22);
    sync.observe(600000, 1000001, 24, 23);
    expect(sync.hostTick(1150001), isNull);
    sync.observe(1200000, 125000, 72, 71);
    expect(sync.hostTick(1200000), isNull);
  });

  test('a delay spike does not hold the picture back', () {
    final sync = RaceClockSync();
    for (int i = 1; i <= 64; i++) {
      final us = i * 50000;
      sync.observe(us, i == 4 ? 900000 : 125000, i * 3, i * 3 - 1);
      if (i >= 3) {
        expect(
          sync.playbackTarget(us),
          closeTo(i * 3 - RaceClockSync.reserve, 1e-6),
        );
      }
    }
  });

  test('clock correction respects priming, rate, finish and burst bounds', () {
    double progress(
      double target, {
      int available = 8,
      bool finalFrame = false,
    }) {
      final clock = ConfirmedClock()..playing = true;
      int played = 0;
      for (int i = 0; i < 100; i++) {
        var steps = clock.budget(
          RaceSim.dt,
          available,
          finalFrame,
          target: target,
          playedTick: played,
        );
        while (steps-- > 0) {
          clock.played();
          played++;
        }
      }
      return played + clock.remainder(false) / RaceSim.dt;
    }

    expect(ConfirmedClock().budget(RaceSim.dt, 5, false, target: 1e6), 0);
    expect(progress(1e6), closeTo(108, 1e-6));
    expect(progress(-1e6), closeTo(96, 1e-6));
    expect(progress(1e6, available: 7), closeTo(108, 1e-6));
    expect(progress(1e6, available: 2), closeTo(100, 1e-6));
    expect(progress(-1e6, finalFrame: true), closeTo(100, 1e-6));
    expect(ConfirmedClock().budget(1, 100, false, target: 1e6), 12);
  });
}
