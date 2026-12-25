// Which moments still freeze when packets are late? Real combat, in memory.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import '../server/battle_room.dart';

String cause(RaceSim sim, int seat, double view) {
  final r = sim.racers[seat];
  if (r.finished) return 'finished';
  if (r.rescueTimer > 0) return 'rescue';
  if (r.breached) return 'breached';
  if (r.stunned) return 'stunned';
  for (final o in sim.racers) {
    if ((o.y - o.prevY).abs() > 45 || (o.x - o.prevX).abs() > 45) {
      return o == r ? 'own blink' : 'rival blink';
    }
  }
  double at(double a, double b) => a + (b - a) * view;
  if (sim.track.solidAt(at(r.prevX, r.x), at(r.prevY, r.y), at(r.prevH, r.h))) {
    return 'wall';
  }
  return 'long gap';
}

/// A gap of [gap] seconds in every [every] seconds of one race.
Map<String, int> race(int seed, double gap, double every) {
  final room = BattleRoom(['a', 'b'], seed: seed);
  final seat = room.members.indexOf('a');
  final s = BattleSession();
  for (final m in [
    {'type': 'hello', 'v': 1, 'lobby': 1},
    {'type': 'queued', 'count': 2},
    {
      'type': 'start',
      'ships': List.filled(2, 'rov7'),
      'v': 1,
      'hz': 60,
      'size': 2,
      'seat': seat,
      'seed': seed,
      'dnf': 1,
      'combat': 1,
    },
  ]) {
    s.receivePacket(m);
  }
  s.loaded();
  final sim = RaceSim(
    seed: seed,
    authoritative: true,
    fairCombat: true,
    viewerSeat: seat,
    setups: s.roster,
    laps: 1,
  );
  final rng = math.Random(seed), held = <Map>[];
  final out = <String, int>{'paints': 0, 'freezes': 0};
  // Where the ship was drawn against where the host had it at that time.
  final path = <int, double>{};
  final views = <({double tick, double y, String kind})>[];
  double before = 0, hold = 0;
  var seq = 0;
  String why = '';
  while (!room.finished && room.sim.ticks < 60 * 90) {
    if (room.sim.ticks % 3 == 0) {
      seq++;
      for (final id in room.members) {
        final r = room.sim.racers[room.members.indexOf(id)];
        final line = room.sim.track.lineXAt(r.y + 260);
        room.accept(id, {
          'type': 'input',
          'seq': seq,
          'steer': ((line - r.x) * .02 + rng.nextDouble() - .5).clamp(-1, 1),
          'climb': ((room.sim.track.lineHAt(r.y + 260) - r.h) * .02).clamp(
            -1,
            1,
          ),
          'buttons':
              (rng.nextInt(25) == 0 ? 1 : 0) |
              (rng.nextInt(12) == 0 ? 4 : 0) |
              (rng.nextInt(60) == 0 ? 8 : 0),
        });
      }
    }
    room.step();
    path[room.sim.ticks] = room.sim.racers[seat].y;
    if (room.sim.ticks % 3 == 0) {
      held.add(jsonDecode(jsonEncode(room.takeFrame())) as Map);
    }
    if (room.sim.ticks / 60 % every >= gap || room.finished) {
      held.forEach(s.receivePacket);
      held.clear();
    }
    final alpha = s.advance(RaceSim.dt, sim, () {}) / RaceSim.dt;
    final now = sim.ticks + alpha;
    if (sim.phase == RacePhase.racing && !sim.racers[seat].finished) {
      out['paints'] = out['paints']! + 1;
      final me = sim.racers[seat];
      views.add((
        tick: now - 1,
        y: me.prevY + (me.y - me.prevY) * alpha,
        kind: alpha <= 1
            ? 'shown'
            : me.stunned || me.breached
            ? 'hurt'
            : 'glide',
      ));
      if (alpha > 1 && (me.stunned || me.breached)) {
        out['hurt glides'] = (out['hurt glides'] ?? 0) + 1;
      }
      if (now < before - .01) out['backwards'] = (out['backwards'] ?? 0) + 1;
      if (now - before < .25) {
        if (hold == 0) why = cause(sim, seat, alpha + 1);
        hold += RaceSim.dt;
        if (hold > .05 && hold - RaceSim.dt <= .05) {
          out['freezes'] = out['freezes']! + 1;
          out[why] = (out[why] ?? 0) + 1;
        }
      } else {
        hold = 0;
      }
    }
    before = now;
  }
  s.dispose();
  final drift = <String, double>{};
  for (final v in views) {
    final i = v.tick.floor(), a = path[i], b = path[i + 1];
    if (a == null || b == null || (b - a).abs() > 45) continue;
    final off = (v.y - (a + (b - a) * (v.tick - i))).abs();
    drift[v.kind] = math.max(drift[v.kind] ?? 0, off);
    if (off > 60) out['far ${v.kind}'] = (out['far ${v.kind}'] ?? 0) + 1;
  }
  drift.forEach((k, v) => out['drift $k'] = v.round());
  return out;
}

void main() {
  for (final (gap, every) in [(.2, 1.1), (.3, 1.7)]) {
    final all = <String, int>{};
    for (var seed = 1; seed <= 24; seed++) {
      race(seed * 7919, gap, every).forEach((k, v) {
        final sum = all[k] ?? 0;
        all[k] = k.startsWith('drift') ? math.max(sum, v) : sum + v;
      });
    }
    stdout.writeln(
      '${(gap * 1000).round()} ms gap every $every s, 24 races: $all',
    );
  }
}
