// Display delay against smoothness for one playback reserve, in memory.
import 'dart:io';
import 'dart:math' as math;
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/race_clock_sync.dart';
import 'package:hadal/features/multiplayer/data/race_metrics.dart';
import 'package:hadal/features/multiplayer/data/rival_motion.dart';

/// One-way delay in ms: a fixed path, everyday jitter and rare holds.
class Path {
  Path(this.floor, this.jitter, this.holds, int seed)
    : random = math.Random(seed);
  final double floor, jitter, holds;
  final math.Random random;
  double _free = 0;
  double arrive(double ms) {
    var d = floor - jitter * math.log(1 - random.nextDouble());
    if (random.nextDouble() < holds) d += 60 + random.nextDouble() * 110;
    return _free = math.max(_free, ms + d);
  }
}

double pct(List<double> v, double p) =>
    (v..sort())[((v.length - 1) * p).round()];

void main() {
  for (final (name, floor, jitter, holds) in [
    ('Wi-Fi/PC', 3.0, 2.0, 0.0),
    ('LTE', 9.0, 18.0, .004),
    ('Poor LTE', 25.0, 30.0, .015),
  ]) {
    final behind = <double>[], reply = <double>[], speed = <double>[];
    var freezes = 0, glides = 0, paints = 0;
    double longest = 0, back = 0;
    for (var seed = 0; seed < 12; seed++) {
      var us = 0;
      final metrics = RaceMetrics(monotonicUs: () => us);
      final up = Path(floor, jitter, holds, seed);
      final down = Path(floor, jitter, holds, seed + 100);
      final clock = ConfirmedClock();
      final inputs = <({double at, int seq})>[];
      final frames = <({double at, int tick, int ack, int applied})>[];
      final pressed = <int, double>{}, shownAt = <int, double>{};
      var seq = 0, received = 0, played = 0, ack = -1, applied = -1;
      double before = 0, hold = 0;
      for (var half = 0; half < 120 * 50; half++) {
        final now = half * 1000 / 120;
        us = (now * 1000).round();
        if (half % 4 == 1) {
          metrics.sent(++seq);
          pressed[seq] = now;
          inputs.add((at: up.arrive(now), seq: seq));
        }
        if (half.isEven) {
          final tick = half ~/ 2;
          while (inputs.isNotEmpty && inputs.first.at <= now) {
            ack = inputs.removeAt(0).seq;
            applied = tick;
          }
          if (tick > 0 && tick % 3 == 0) {
            frames.add((
              at: down.arrive(now),
              tick: tick,
              ack: ack,
              applied: applied,
            ));
          }
        }
        while (frames.isNotEmpty && frames.first.at <= now) {
          final f = frames.removeAt(0);
          received = f.tick;
          shownAt[f.ack] ??= f.applied.toDouble();
          metrics.received(
            f.ack,
            tick: f.tick,
            applied: f.applied < 0 ? null : f.applied,
          );
        }
        if (half.isOdd) continue;
        var budget = clock.budget(
          RaceSim.dt,
          received - played,
          false,
          target: metrics.playbackTarget,
          playedTick: played,
          glide: received - played <= 0,
        );
        while (budget-- > 0 && played < received) {
          clock.played();
          played++;
        }
        final view = played + clock.remainder(false, gliding: true) / RaceSim.dt;
        for (final e in shownAt.entries.toList()) {
          if (view >= e.value) {
            if (now > 5000 && pressed[e.key] != null) {
              reply.add(now - pressed[e.key]!);
            }
            shownAt.remove(e.key);
          }
        }
        if (now > 5000) {
          paints++;
          final moved = view - before;
          behind.add((half / 2 - view) * 1000 / 60);
          speed.add((moved - 1).abs());
          back = math.max(back, -moved);
          if (view > played + 1.01) glides++;
          hold = moved < .25 ? hold + 1000 / 60 : 0;
          longest = math.max(longest, hold);
          if (hold > 50 && hold - 1000 / 60 <= 50) freezes++;
        }
        before = view;
      }
    }
    stdout.writeln(
      'reserve ${RaceClockSync.reserve} $name: input to screen ${pct(reply, .5).round()}/${pct(reply, .95).round()} ms, behind ${pct(behind, .5).round()} ms, gliding ${(100 * glides / paints).toStringAsFixed(1)}%, uneven p99 ${pct(speed, .99).toStringAsFixed(2)}, freezes $freezes longest ${longest.round()} ms',
    );
  }
}
