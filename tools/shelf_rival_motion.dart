// In-memory comparison against the original confirmed-pose interpolation.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/rival_motion.dart';
import 'shelf_fairness.dart' show Link;

class Trace {
  int samples = 0;
  double x = 0, y = 0, h = 0, vx = 0, vy = 0, vh = 0;
  double add(double a, double b, double c) {
    final dx = a - x, dy = b - y, dh = c - h;
    final ax = dx - vx, ay = dy - vy, ah = dh - vh;
    x = a;
    y = b;
    h = c;
    vx = dx;
    vy = dy;
    vh = dh;
    samples++;
    return ax * ax + ay * ay + ah * ah;
  }
}

class Score {
  double raw = 0, smooth = 0;
  int samples = 0, adjusted = 0;
  void report(int hz, int loss) {
    final before = math.sqrt(raw / samples),
        after = math.sqrt(smooth / samples);
    stdout.writeln(
      '$hz Hz loss=$loss% samples=$samples adjusted=$adjusted RMS ${before.toStringAsFixed(3)} -> ${after.toStringAsFixed(3)} (${((1 - after / before) * 100).toStringAsFixed(1)}% lower)',
    );
    if (samples == 0 || (loss > 0 && (adjusted == 0 || smooth >= raw))) {
      throw StateError('No jitter reduction');
    }
    if (loss == 0 && adjusted != 0) {
      throw StateError('Buffered jitter changed the steady path');
    }
  }
}

void trial(Map data, int n, int hz, int ms, int loss, Score score) {
  final frames = data['frames'] as List;
  final steps = frames.expand((f) => f['steps'] as List).toList();
  final sim = RaceSim(
    seed: data['seed'],
    authoritative: true,
    viewerSeat: 0,
    laps: data['laps'],
    setups: (BattleSession()..count = n).roster,
  );
  final clock = ConfirmedClock(), filter = RivalMotion();
  final link = Link(ms, loss, 123 + n);
  final raw = List.generate(n, (_) => Trace()),
      smooth = List.generate(n, (_) => Trace());
  int received = 0, sent = 0, frame = 0;
  for (int paint = 1; paint < 200 * hz && sim.ticks < steps.length; paint++) {
    final tick = paint * 60 ~/ hz;
    while (sent < steps.length && math.min(sent + 3, steps.length) <= tick) {
      final end = math.min(sent + 3, steps.length);
      link.send(end, () {
        received = end;
      });
      sent = end;
    }
    link.pump(tick);
    final done = received == steps.length;
    var budget = clock.budget(1 / hz, received - sim.ticks, done);
    while (sim.ticks < received && budget-- > 0) {
      BattleSession.stepConfirmed(sim, steps[sim.ticks]);
      filter.observeStep(sim);
      clock.played();
      if (sim.ticks == frames[frame]['tick']) {
        final expected = frames[frame++];
        if (sim.order.join(',') != expected['order'].join(',')) {
          throw StateError('Placement drift');
        }
        for (final r in sim.racers) {
          final hull = expected['hulls'][r.index];
          if (r.x != hull[0] ||
              r.y != hull[1] ||
              r.h != hull[2] ||
              r.finishTime != hull[15]) {
            throw StateError('Hull drift at ${sim.ticks}');
          }
        }
      }
    }
    final a = clock.remainder(sim.ticks == received && !done) / RaceSim.dt;
    if (done) {
      filter.reset();
    } else {
      filter.update(sim, 1 / hz, a);
    }
    double x(Racer r) => r.prevX + (r.x - r.prevX) * a;
    double y(Racer r) => r.prevY + (r.y - r.prevY) * a;
    double h(Racer r) => r.prevH + (r.h - r.prevH) * a;
    final me = sim.viewPilot!;
    for (final r in sim.racers.skip(1)) {
      final i = r.index,
          offset = filter[i],
          dx = x(r) - x(me),
          dy = y(r) - y(me),
          dh = h(r) - h(me);
      if (sim.phase != RacePhase.racing ||
          me.finished ||
          r.finished ||
          dy < -200 ||
          dy > 1600) {
        raw[i].samples = smooth[i].samples = 0;
        continue;
      }
      final baseline = raw[i].add(dx, dy, dh);
      final filtered = smooth[i].add(
        dx + offset.x,
        dy + offset.y,
        dh + offset.h,
      );
      if (raw[i].samples < 3) continue;
      score.samples++;
      score.raw += baseline;
      score.smooth += filtered;
      if (offset.x != 0 || offset.y != 0 || offset.h != 0) score.adjusted++;
      if (offset.x.abs() > 10 || offset.y.abs() > 20 || offset.h.abs() > 5) {
        throw StateError('Offset limit');
      }
    }
  }
  if (frame != frames.length || sim.phase != RacePhase.finished) {
    throw StateError('Incomplete race');
  }
}

void main() {
  final fixtures = {
    for (final n in [2, 6])
      n:
          jsonDecode(File('build/shelf-replay/$n.json').readAsStringSync())
              as Map,
  };
  for (final hz in [30, 60, 120]) {
    for (final loss in [0, 2, 5]) {
      final score = Score();
      for (final ms in [40, 100, 200]) {
        fixtures.forEach((n, data) => trial(data, n, hz, ms, loss, score));
      }
      score.report(hz, loss);
    }
  }
}
