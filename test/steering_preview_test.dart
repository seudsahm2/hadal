import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/steering_preview.dart';

RaceSim openWater() {
  final sim = RaceSim(
    seed: 4242,
    authoritative: true,
    viewerSeat: 1,
    setups: (BattleSession()..count = 2).roster,
    laps: 1,
  );
  sim.phase = RacePhase.racing;
  final y = sim.track.startY + 700;
  sim.viewPilot!
    ..x = sim.track.lineXAt(y)
    ..y = y
    ..h = sim.track.lineHAt(y);
  return sim;
}

void main() {
  for (final hz in [30, 60, 90, 120]) {
    test('bounded steering, reversal and reconciliation at $hz Hz', () {
      final sim = openWater(), p = SteeringPreview();
      final r = sim.viewPilot!, other = sim.racers.first;
      final initial = (
        r.x,
        r.y,
        r.h,
        r.bank,
        r.pitch,
        r.vx,
        r.vh,
        other.x,
        other.bank,
      );
      void paint(int frame, int seq, double stick) {
        sim.ticks = (frame + 1) * 60 ~/ hz;
        p.update(sim, 1 / hz, seq, stick, stick);
        expect(p.pending, lessThanOrEqualTo(SteeringPreview.horizon));
        expect(p.x.abs(), lessThanOrEqualTo(12));
        expect(p.h.abs(), lessThanOrEqualTo(6));
      }

      for (int f = 0; f < hz ~/ 3; f++) {
        paint(f, 1, 1);
        if (f + 1 == (hz / 60).ceil()) expect(p.bank, greaterThan(0));
      }
      expect(p.pending, SteeringPreview.horizon);
      expect(p.x, greaterThan(0));
      expect(p.h, greaterThan(0));
      for (int f = hz ~/ 3; f < 2 * hz ~/ 3; f++) {
        paint(f, 2, -1);
      }
      expect(p.x, lessThan(0));
      expect(p.pitch, lessThan(0));
      p.acknowledge(1);
      expect(p.pending, SteeringPreview.horizon);
      final before = p.x;
      p.acknowledge(2);
      expect(p.pending, 0);
      expect(p.x, before);
      paint(2 * hz ~/ 3, 2, 0);
      expect(p.x, inExclusiveRange(before, 0));
      for (int f = 2 * hz ~/ 3 + 1; f < hz; f++) {
        paint(f, 2, 0);
      }
      expect(p.x, closeTo(0, .01));
      expect(p.h, closeTo(0, .01));
      expect((
        r.x,
        r.y,
        r.h,
        r.bank,
        r.pitch,
        r.vx,
        r.vh,
        other.x,
        other.bank,
      ), initial);
    });
  }

  test('tilt covers a longer delay than sideways movement', () {
    final sim = openWater(), p = SteeringPreview();
    (double, double) after(int ticks) {
      p.reset();
      for (var i = 0; i < ticks; i++) {
        sim.ticks++;
        p.update(sim, RaceSim.dt, 1, 1, 0);
      }
      for (var i = 0; i < 40; i++) {
        sim.ticks++;
        p.update(sim, 1e-9, 1, 1, 0);
        p.update(sim, RaceSim.dt, 1, 1, 0);
        if (ticks < SteeringPreview.horizon) break;
      }
      return (p.bank, p.x);
    }

    final short = after(8), long = after(SteeringPreview.horizon);
    expect(long.$1, greaterThan(short.$1 * 1.15));
    expect(long.$2, lessThanOrEqualTo(12));
  });

  test(
    'stalls decay, neutral and stun clear, and old acks cannot reopen inputs',
    () {
      final sim = openWater(), session = BattleSession();
      final p = session.preview;
      for (int i = 0; i < 8; i++) {
        p.update(sim, RaceSim.dt, 3, 1, 0);
      }
      expect(p.bank, greaterThan(0));
      for (int i = 0; i < 36; i++) {
        p.update(sim, RaceSim.dt, 3, 1, 0);
      }
      expect(p.pending, 0);
      expect(p.x, closeTo(0, .001));
      sim.ticks++;
      p.update(sim, .05, 4, 1, 0);
      expect(p.bank, greaterThan(0));
      session.neutral();
      expect(p.x, 0);
      expect(p.pending, 0);
      p.update(sim, .05, 5, 1, 0);
      sim.viewPilot!.stunTimer = 1;
      p.update(sim, .05, 6, 1, 0);
      expect(p.bank, 0);
      expect(p.pending, 0);
      sim.viewPilot!.stunTimer = 0;
      p.acknowledge(8);
      p.acknowledge(5);
      p.update(sim, .05, 7, 1, 0);
      expect(p.pending, 0);
      session.dispose();
    },
  );
}
