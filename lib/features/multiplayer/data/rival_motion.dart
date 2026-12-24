import 'dart:math' as math;

import '../../descent/sim/race_entities.dart';
import '../../descent/sim/race_sim.dart';

/// Shared by the game and the in-memory jitter benchmark. This clock only
/// budgets already-confirmed steps. It cannot advance the host.
class ConfirmedClock {
  bool playing = false;
  double _elapsed = 0;

  int budget(
    double seconds,
    int available,
    bool finalFrame, {
    double? target,
    int playedTick = 0,
  }) {
    if (!playing && !finalFrame && available < 6) return 0;
    playing = true;
    var rate = available > 9
        ? 1.08
        : (available < 3 && !finalFrame ? .96 : 1.0);
    if (target != null && !finalFrame && available >= 3 && available <= 9) {
      // Correct phase gradually within the original pace limits. A clock
      // sample cannot authorize extra ticks or override starvation handling.
      final error = (target - playedTick - (_elapsed + seconds) / RaceSim.dt)
          .clamp(-4.0, 4.0);
      if (error.abs() > .5) {
        // Do not consume the safety margin to chase a delayed clock sample.
        rate = (1 + error * .02).clamp(.96, available >= 8 ? 1.08 : 1.0);
      }
    }
    _elapsed = math.min(.1, _elapsed + seconds * rate);
    return math.max(
      (_elapsed / RaceSim.dt).floor(),
      math.min(12, available - 12),
    );
  }

  void played() {
    _elapsed = math.max(0.0, _elapsed - RaceSim.dt);
  }

  double remainder(bool waiting) {
    if (waiting) _elapsed = math.min(_elapsed, RaceSim.dt);
    return math.min(_elapsed, RaceSim.dt);
  }
}

/// Per-seat display error in the local pilot's moving frame of reference.
/// The host positions, controls and contact tests never read these offsets.
class RivalOffset {
  double x = 0, y = 0, h = 0;
  double _lastX = 0, _lastY = 0, _lastH = 0;
  bool _valid = false;

  void clear() {
    _valid = false;
    x = y = h = 0;
  }
}

class RivalMotion {
  final _seats = List.generate(6, (_) => RivalOffset());
  RivalOffset operator [](int seat) => _seats[seat];
  double? _lastTime;

  void reset() {
    if (_lastTime == null) return;
    _lastTime = null;
    for (final seat in _seats) {
      seat.clear();
    }
  }

  // Check every step so a blink early in a multi-step paint cannot be
  // mistaken for ordinary travel by the final pair of poses.
  void observeStep(RaceSim sim) {
    if (_lastTime == null) return;
    for (final r in sim.racers) {
      if ((r.y - r.prevY).abs() < 100) continue;
      if (r == sim.viewPilot) {
        reset();
        return;
      }
      _seats[r.index].clear();
    }
  }

  static bool _discontinuity(Racer r) =>
      r.finished ||
      r.eliminated ||
      r.rescueTimer > 0 ||
      r.bumpCooldown > 0 ||
      r.hitFlash > 0 ||
      r.stunned ||
      r.breached ||
      (r.y - r.prevY).abs() >= 100;

  void update(RaceSim sim, double seconds, double alpha) {
    final me = sim.viewPilot;
    if (!sim.authoritative ||
        me == null ||
        sim.phase != RacePhase.racing ||
        seconds <= 0 ||
        seconds > .1 ||
        _discontinuity(me)) {
      reset();
      return;
    }

    final time = (sim.ticks + alpha) * RaceSim.dt;
    final elapsed = time - (_lastTime ?? time);
    if (elapsed < 0) reset();
    _lastTime = time;
    // Normal playback, including the existing 1.08x buffer adjustment, is
    // unchanged. Only spread the excess motion of a catch-up burst.
    final excess = elapsed > seconds * 1.08 + 1e-8
        ? 1 - seconds / elapsed
        : 0.0;
    final decay = math.exp(-seconds / .055);
    final mx = me.prevX + (me.x - me.prevX) * alpha;
    final my = me.prevY + (me.y - me.prevY) * alpha;
    final mh = me.prevH + (me.h - me.prevH) * alpha;
    for (final r in sim.racers) {
      if (r == me) continue;
      final offset = _seats[r.index];
      final x = r.prevX + (r.x - r.prevX) * alpha - mx;
      final y = r.prevY + (r.y - r.prevY) * alpha - my;
      final h = r.prevH + (r.h - r.prevH) * alpha - mh;
      if (_discontinuity(r) ||
          (x.abs() < 90 && y.abs() < 140 && h.abs() < 55)) {
        offset.clear();
        continue;
      }
      if (offset._valid) {
        offset.x = (offset.x * decay + (offset._lastX - x) * excess).clamp(
          -10.0,
          10.0,
        );
        offset.y = (offset.y * decay + (offset._lastY - y) * excess).clamp(
          -20.0,
          20.0,
        );
        offset.h = (offset.h * decay + (offset._lastH - h) * excess).clamp(
          -5.0,
          5.0,
        );
        if ((offset.x.abs() < .01 &&
                offset.y.abs() < .01 &&
                offset.h.abs() < .01) ||
            sim.track.solidAt(
              mx + x + offset.x,
              my + y + offset.y,
              mh + h + offset.h,
            )) {
          offset.x = offset.y = offset.h = 0;
        }
      }
      offset
        .._valid = true
        .._lastX = x
        .._lastY = y
        .._lastH = h;
    }
  }
}
