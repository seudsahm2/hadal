// Deterministic, in-memory client clocks. No sockets, device, or real timer.
import 'dart:io';
import 'dart:math' as math;
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/race_clock_sync.dart';
import 'package:hadal/features/multiplayer/data/race_metrics.dart';
import 'package:hadal/features/multiplayer/data/rival_motion.dart';
import '../server/battle_room.dart';
import 'shelf_fairness.dart' show Link;

class Playback {
  final clock = ConfirmedClock();
  int played = 0, freezes = 0;
  double phase = 0, hold = 0;
  void paint(double dt, int received, bool finished, double? target) {
    final available = received - played;
    var budget = clock.budget(
      dt,
      available,
      finished,
      target: target,
      playedTick: played,
      glide: available <= 0,
    );
    if (budget > 12) throw StateError('Step limit');
    while (budget-- > 0 && played < received) {
      clock.played();
      played++;
    }
    final next =
        played +
        clock.remainder(played == received, gliding: !finished) / RaceSim.dt;
    // A freeze is what a pilot would see, not a packet hidden by a glide.
    final moving = !clock.playing || finished || next - phase >= dt * 60 * .25;
    final before = hold;
    hold = moving ? 0 : hold + dt;
    if (before <= .05 && hold > .05) freezes++;
    phase = next;
    if (played > received) throw StateError('Unconfirmed progress');
  }
}

class Viewer {
  Viewer(this.hz, this.ppm);
  final int hz, ppm;
  int us = 0, received = 0;
  late final metrics = RaceMetrics(monotonicUs: () => us);
  final old = Playback(), synced = Playback();
  final errors = <double>[];
  int local(int halfTick) =>
      7654321000 + (halfTick * (1000000 + ppm) / 120).round();
}

double percentile(List<double> values) {
  values.sort();
  return values[(.95 * values.length).ceil() - 1];
}

void run(int ms, int loss) {
  final room = BattleRoom(['a', 'b'], seed: 45672);
  final seat = room.members.indexOf('a');
  final up = Link(ms, loss, 112), down = Link(ms, loss, 832);
  final clients = [
    for (final hz in [30, 60, 120])
      for (final ppm in [-500, 500]) Viewer(hz, ppm),
  ];
  int end = 0, paints = 0;
  double oldPhase = 0, syncedPhase = 0;
  for (int half = 0; half < 120 * 90; half++) {
    for (final c in clients) {
      c.us = c.local(half);
    }
    final t = half ~/ 2;
    if (half.isEven) {
      if (!room.finished) {
        if (t.isEven) {
          final seq = t + 1;
          for (final c in clients) {
            c.metrics.sent(seq);
          }
          up.send(
            t,
            () => room.accept('a', {
              'type': 'input',
              'seq': seq,
              'steer': 0,
              'climb': 0,
              'buttons': 0,
            }),
          );
        }
        up.pump(t);
        if (t > 0) {
          room.step();
          if (room.finished || t % 3 == 0) {
            final packet = room.takeFrame(includeTiming: true);
            if (room.finished) end = t;
            down.send(t, () {
              for (final c in clients) {
                c.received = packet['tick'] as int;
                c.metrics.received(
                  (packet['ack'] as List)[seat],
                  tick: c.received,
                  applied: (packet['ackTick'] as List)[seat],
                );
              }
            });
          }
        }
      }
      down.pump(t);
    }
    for (final c in clients) {
      if (half % (120 ~/ c.hz) != 0) continue;
      final dt = (1000000 + c.ppm) / 1000000 / c.hz;
      final done = end != 0 && c.received == end;
      c.old.paint(dt, c.received, done, null);
      c.synced.paint(dt, c.received, done, c.metrics.playbackTarget);
      final estimate = c.metrics.estimatedHostTick;
      if (t > 120 && end == 0 && estimate != null) {
        c.errors.add((estimate - half / 2).abs());
        // Measure phase against the configured one-way delay, independent
        // of the estimate, allowing the same reserve on both paths.
        final desired = half / 2 - ms * .06 - RaceClockSync.reserve;
        oldPhase += (desired - c.old.phase).abs();
        syncedPhase += (desired - c.synced.phase).abs();
        paints++;
      }
    }
    if (end != 0 &&
        clients.every((c) => c.old.played == end && c.synced.played == end)) {
      break;
    }
  }
  if (end == 0 ||
      clients.any(
        (c) =>
            c.old.played != end ||
            c.synced.played != end ||
            c.errors.length < c.hz * 30,
      )) {
    throw StateError('Incomplete playback or missing synchronization');
  }
  final worst = clients.map((c) => percentile(c.errors)).reduce(math.max);
  int freezes(bool synced) => clients.fold(
    0,
    (sum, c) => sum + (synced ? c.synced.freezes : c.old.freezes),
  );
  stdout.writeln(
    '$ms ms $loss% worst p95=${worst.toStringAsFixed(2)} ticks, mean phase error ${(oldPhase / paints).toStringAsFixed(2)} -> ${(syncedPhase / paints).toStringAsFixed(2)}, freezes ${freezes(false)} -> ${freezes(true)}',
  );
  if (worst > 3) throw StateError('Clock error exceeded three ticks');
  if (freezes(true) > freezes(false) ||
      syncedPhase > oldPhase + paints ||
      (loss == 0 && syncedPhase >= oldPhase)) {
    throw StateError('Playback starvation or phase regression');
  }
}

void main() {
  for (final ms in [40, 100, 200]) {
    for (final loss in [0, 2, 5]) {
      run(ms, loss);
    }
  }
}
