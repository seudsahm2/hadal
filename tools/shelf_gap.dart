// Real races with missing packets, in memory. No sockets, device or timer.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/rival_motion.dart';

import '../server/battle_room.dart';

typedef Seen = ({
  double hold,
  double jump,
  double back,
  double drift,
  int solid,
  bool same,
});

/// Plays a real race whose packets stop at [at] for [gap] seconds and then
/// arrive together, the way the A56 received them on Wi-Fi.
Seen race(double gap, {double at = 12, int seed = 45672, double hz = 60}) {
  final room = BattleRoom(['a', 'b'], seed: seed, laps: 1);
  final s = BattleSession();
  final seat = room.members.indexOf('a');
  s.receivePacket({'type': 'hello', 'v': 1, 'lobby': 1});
  s.receivePacket({'type': 'queued', 'count': 2});
  s.receivePacket({
    'type': 'start',
    'ships': List.filled(2, 'rov7'),
    'v': 1,
    'hz': 60,
    'size': 2,
    'seat': seat,
    'seed': seed,
    'dnf': 1,
    'combat': 1,
  });
  s.loaded();
  final sim = RaceSim(
    seed: seed,
    authoritative: true,
    fairCombat: true,
    viewerSeat: seat,
    setups: s.roster,
    laps: 1,
  );
  final held = <Map>[];
  final path = <int, double>{};
  double hold = 0, longest = 0, jump = 0, back = 0, drift = 0;
  double? before;
  int solid = 0, seq = 0;
  final end = at + gap + 3;
  final shown = <({double tick, double y})>[];
  for (var frame = 0; frame / hz < end; frame++) {
    final now = frame / hz;
    while (room.sim.ticks < now * 60) {
      if (room.sim.ticks % 3 == 0) {
        seq++;
        for (final id in room.members) {
          room.accept(id, {
            'type': 'input',
            'seq': seq,
            'steer': .4 * math.sin(room.sim.ticks / 40),
            'climb': 0,
            'buttons': 0,
          });
        }
      }
      room.step();
      path[room.sim.ticks] = room.sim.racers[seat].y;
      if (room.sim.ticks % 3 == 0) {
        held.add(jsonDecode(jsonEncode(room.takeFrame())) as Map);
      }
    }
    if (now < at || now >= at + gap) {
      held.forEach(s.receivePacket);
      held.clear();
    }
    final alpha = s.advance(1 / hz, sim, () {}) / RaceSim.dt;
    if (alpha < 0 || alpha > ConfirmedClock.maxView + 1e-9) {
      throw StateError('View out of range $alpha');
    }
    if (sim.ticks > room.sim.ticks) throw StateError('Unconfirmed progress');
    if (now < at - 1) continue;
    final me = sim.racers[seat], tick = sim.ticks + alpha;
    double view(double a, double b) => a + (b - a) * alpha;
    shown.add((tick: tick - 1, y: view(me.prevY, me.y)));
    if (alpha > 1 &&
        sim.track.solidAt(
          view(me.prevX, me.x),
          view(me.prevY, me.y),
          view(me.prevH, me.h),
        )) {
      solid++;
    }
    if (before != null) {
      final moved = tick - before;
      jump = math.max(jump, moved - 60 / hz);
      back = math.max(back, -moved);
      hold = moved < 15 / hz ? hold + 1 / hz : 0;
      longest = math.max(longest, hold);
    }
    before = tick;
  }
  for (final p in shown) {
    final a = path[p.tick.floor()], b = path[p.tick.floor() + 1];
    if (a == null || b == null) continue;
    drift = math.max(
      drift,
      (p.y - (a + (b - a) * (p.tick - p.tick.floor()))).abs(),
    );
  }
  s.dispose();
  // Every confirmed step must still be played exactly.
  final same = path[sim.ticks] == sim.racers[seat].y;
  return (
    hold: longest,
    jump: jump,
    back: back,
    drift: drift,
    solid: solid,
    same: same,
  );
}

/// The worst result over several courses and places on the course.
Seen worst(
  double gap, {
  double hz = 60,
  List<int> seeds = const [45672, 638780687, 734712865],
}) {
  Seen all = (hold: 0, jump: 0, back: 0, drift: 0, solid: 0, same: true);
  for (final seed in seeds) {
    for (final at in [8.0, 15.0, 23.0]) {
      final r = race(gap, at: at, seed: seed, hz: hz);
      all = (
        hold: math.max(all.hold, r.hold),
        jump: math.max(all.jump, r.jump),
        back: math.max(all.back, r.back),
        drift: math.max(all.drift, r.drift),
        solid: all.solid + r.solid,
        same: all.same && r.same,
      );
    }
  }
  return all;
}

void main() {
  for (final hz in [60.0, 30.0]) {
    for (final gap in [0.0, .167, .215, .3, .5, .8, 1.3]) {
      final r = worst(gap, hz: hz);
      stdout.writeln(
        '${hz.round()} Hz ${(gap * 1000).round()} ms: hold ${(r.hold * 1000).round()} ms, jump ${r.jump.toStringAsFixed(1)} ticks, back ${r.back.toStringAsFixed(1)}, drift ${r.drift.toStringAsFixed(0)}, in rock ${r.solid}, same race ${r.same}',
      );
    }
  }
}
