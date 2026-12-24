import 'dart:collection';
import 'dart:math' as math;
import '../../descent/sim/descent_tuning.dart';
import '../../descent/sim/race_entities.dart';
import '../../descent/sim/race_sim.dart';

/// Visual deltas only. Never advance the race, predict forward progress,
/// replay a button, or change a hull that participates in collisions.
class SteeringPreview {
  /// Attitude may follow the stick over a whole mobile round trip. Position
  /// uses only the newest part, so a hull never appears to clear a rock that
  /// the host says it hit.
  static const horizon = 16, positionHorizon = 8;
  final _samples = Queue<({int seq, double steer, double climb})>();
  double _fraction = 0, _idle = 0;
  int _tick = -1, _ack = -1;
  double x = 0, h = 0, bank = 0, pitch = 0;
  int get pending => _samples.length;

  void reset() {
    _samples.clear();
    _fraction = _idle = x = h = bank = pitch = 0;
    _tick = -1;
  }

  // Retire samples when playback reaches the acknowledged packet, not when
  // it arrives on the socket ahead of the displayed world.
  void acknowledge(int seq) {
    if (seq <= _ack) return;
    _ack = seq;
    while (_samples.isNotEmpty && _samples.first.seq <= seq) {
      _samples.removeFirst();
    }
  }

  void update(
    RaceSim sim,
    double seconds,
    int seq,
    double steer,
    double climb,
  ) {
    final r = sim.viewPilot;
    if (!sim.authoritative ||
        sim.phase != RacePhase.racing ||
        r == null ||
        r.finished ||
        r.eliminated ||
        r.stunned ||
        r.breached ||
        r.steerLock > 0 ||
        r.rescueTimer > 0 ||
        r.move != null ||
        r.rolling) {
      reset();
      return;
    }
    if (seconds <= 0) return;
    _idle = sim.ticks == _tick ? _idle + seconds : 0;
    _tick = sim.ticks;
    _fraction += math.min(seconds, .1);
    while (_fraction + 1e-10 >= RaceSim.dt) {
      _fraction -= RaceSim.dt;
      if (_idle > .2 || seq <= _ack) continue;
      if (_samples.length == horizon) _samples.removeFirst();
      _samples.add((seq: seq, steer: steer, climb: climb));
    }
    if (_idle > .2) _samples.clear();
    var changed = false;
    for (final sample in _samples) {
      if (sample.steer != r.steer || sample.climb != r.climb) {
        changed = true;
        break;
      }
    }
    if (!changed &&
        x.abs() < .001 &&
        h.abs() < .001 &&
        bank.abs() < .0001 &&
        pitch.abs() < .0001) {
      x = h = bank = pitch = 0;
      return;
    }
    // Compare with continuing the confirmed controls for the same interval.
    // Only the difference belongs to the local stick. Do not add drift twice.
    var predicted = (bank: r.bank, vx: r.vx, pitch: r.pitch, vh: r.vh);
    var baseline = predicted;
    var moving = predicted, still = predicted;
    double dx = 0, dh = 0;
    var skip = _samples.length - positionHorizon;
    for (final sample in _samples) {
      if (!changed) break;
      predicted = RaceSim.steeringStep(
        r,
        predicted,
        sample.steer,
        sample.climb,
      );
      baseline = RaceSim.steeringStep(r, baseline, r.steer, r.climb);
      if (skip-- > 0) continue;
      moving = RaceSim.steeringStep(r, moving, sample.steer, sample.climb);
      still = RaceSim.steeringStep(r, still, r.steer, r.climb);
      dx += (moving.vx - still.vx) * RaceSim.dt;
      dh += (moving.vh - still.vh) * RaceSim.dt;
    }
    final blend = 1 - math.exp(-seconds * 26);
    x += (dx.clamp(-12.0, 12.0) - x) * blend;
    h += (dh.clamp(-6.0, 6.0) - h) * blend;
    final tilt = 1 - math.exp(-seconds * 45);
    bank += ((predicted.bank - baseline.bank).clamp(-.42, .42) - bank) * tilt;
    pitch +=
        ((predicted.pitch - baseline.pitch).clamp(-.22, .22) - pitch) * tilt;
    // Acknowledged turns already contribute to the displayed attitude.
    bank = bank.clamp(
      -DescentTuning.maxBank - r.bank,
      DescentTuning.maxBank - r.bank,
    );
    pitch = pitch.clamp(
      -DescentTuning.maxPitch - r.pitch,
      DescentTuning.maxPitch - r.pitch,
    );
    if ((x != 0 || h != 0) && sim.track.solidAt(r.x + x, r.y, r.h + h)) {
      x = h = 0;
    }
  }
}
