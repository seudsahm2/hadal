// In-memory only. Model ordered delivery with occasional retransmission delays.
// No sockets, account, phone, or wall clock are used.
import 'dart:collection';
import 'dart:convert';
import 'dart:io' show stdout;
import 'dart:math' as math;

import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/steering_preview.dart';
import '../server/battle_room.dart';

class Link {
  Link(this.ms, this.loss, int seed) : random = math.Random(seed);
  final int ms, loss;
  final math.Random random;
  final pending = Queue<(int, void Function())>();
  int retries = 0;

  void send(int tick, void Function() deliver) {
    var delay = ms + random.nextInt(41) - 20;
    if (random.nextInt(100) < loss) {
      delay += 2 * ms;
      retries++;
    }
    final due = tick + (delay * 60 / 1000).ceil();
    pending.add((
      pending.isEmpty ? due : math.max(due, pending.last.$1),
      deliver,
    ));
  }

  void pump(int tick) {
    while (pending.isNotEmpty && pending.first.$1 <= tick) {
      pending.removeFirst().$2();
    }
  }
}

String state(RaceSim sim) => jsonEncode([
  sim.ticks,
  sim.order,
  for (final r in sim.racers)
    [
      r.x,
      r.y,
      r.h,
      r.vx,
      r.vy,
      r.hull,
      r.item?.index,
      r.stunTimer,
      r.aegisTimer,
      r.aegisShatter,
      r.finishTime,
      r.bumps,
      r.hitsLanded,
    ],
  for (final s in sim.shots)
    if (s.active) [s.owner, s.target, s.x, s.y, s.h, s.hitMask],
  for (final c in sim.track.caches)
    if (c.cooldown > 0) [c.y, c.cooldown],
  for (final d in sim.predators)
    [d.y, d.age, d.warned, d.passed, d.hits, d.stunnedUntil],
]);

final counts = <String, int>{};
int checks = 0;
final previewFrames = [0, 0];

void trial(int n, int ms, int loss) {
  final ids = List.generate(n, (i) => 'seat$i');
  final room = BattleRoom(ids, seed: 45670 + n);
  final uplinks = List.generate(n, (i) => Link(ms, loss, 100 + i));
  final downlinks = [Link(ms, loss, 701), Link(ms, loss, 702)];
  final previews = [SteeringPreview(), SteeringPreview()];
  const hz = [30, 120];
  final axes = List.filled(n, 0.0);
  final roster = (BattleSession()..count = n).roster;
  final views = [
    for (final seat in [0, n - 1])
      RaceSim(
        seed: room.sim.seed,
        authoritative: true,
        fairCombat: true,
        viewerSeat: seat,
        laps: 1,
        setups: roster,
      ),
  ];
  for (var t = 0; t < 10800 && !room.finished; t++) {
    if (t % 2 == 0) {
      for (var i = 0; i < n; i++) {
        axes[room.members.indexOf(ids[i])] = ((t ~/ 96 + i) % 3 - 1) * .32;
        final sample = <String, Object>{
          'type': 'input',
          'seq': t + 1,
          'climb': 0,
          'steer': axes[room.members.indexOf(ids[i])],
          'buttons':
              (t % 120 == 0 ? 1 : 0) |
              (t % 180 == 0 ? 2 : 0) |
              (t % 30 == 0 ? 4 : 0) |
              (t % 90 == 0 ? 8 : 0),
        };
        uplinks[i].send(t, () => room.accept(ids[i], sample));
      }
    }
    for (final link in uplinks) {
      link.pump(t);
    }
    room.step();
    if (room.sim.ticks % 3 == 0 || room.finished) {
      final wire = jsonEncode(room.takeFrame());
      final expected = state(room.sim);
      for (var i = 0; i < views.length; i++) {
        downlinks[i].send(t, () {
          final sim = views[i];
          final packet = jsonDecode(wire) as Map;
          final events = <List<Object>>[];
          for (final step in packet['steps'] as List) {
            BattleSession.stepConfirmed(sim, step);
            for (var k = 0; k < sim.events.count; k++) {
              final e = sim.events[k];
              events.add([
                sim.ticks,
                e.type.name,
                e.racer,
                e.other,
                e.kind,
                e.x,
                e.y,
                e.h,
              ]);
              if (i == 0) {
                counts.update(e.type.name, (v) => v + 1, ifAbsent: () => 1);
              }
            }
          }
          previews[i].acknowledge(packet['ack'][sim.viewerSeat!]);
          if (state(sim) != expected ||
              jsonEncode(events) != jsonEncode(packet['events'])) {
            throw StateError(
              'Mismatch n=$n delay=$ms loss=$loss tick=${sim.ticks} view=$i',
            );
          }
          checks++;
        });
      }
    }
    for (final link in downlinks) {
      link.pump(t);
    }
    for (var i = 0; i < views.length; i++) {
      final sim = views[i], preview = previews[i];
      final paints = (t + 1) * hz[i] ~/ 60 - t * hz[i] ~/ 60;
      for (var j = 0; j < paints; j++) {
        preview.update(
          sim,
          1 / hz[i],
          t ~/ 2 * 2 + 1,
          axes[sim.viewerSeat!],
          0,
        );
        if (preview.x.abs() > 12 ||
            preview.h.abs() > 6 ||
            preview.pending > SteeringPreview.horizon) {
          throw StateError('Preview exceeded limits');
        }
        if (preview.bank.abs() > .001) previewFrames[i]++;
      }
    }
  }
  for (final link in downlinks) {
    link.pump(11000);
  }
  final retries = [
    ...uplinks,
    ...downlinks,
  ].fold<int>(0, (s, l) => s + l.retries);
  if (!room.finished ||
      views.any((v) => v.racers.any((r) => !r.finished)) ||
      (loss > 0 && retries == 0)) {
    throw StateError('Incomplete trial');
  }
  stdout.writeln(
    '$n seats, $ms ms, $loss% loss: ${room.sim.ticks} ticks agreed, $retries delayed retries',
  );
}

void main() {
  for (final n in [2, 6]) {
    for (final ms in [40, 100, 200]) {
      for (final loss in [0, 2, 5]) {
        trial(n, ms, loss);
      }
    }
  }
  for (final event in [
    'bump',
    'pickup',
    'itemUse',
    'aegisBlock',
    'shotHit',
    'swarmHit',
    'dragonWarning',
    'dragonBite',
    'finish',
  ]) {
    if (!counts.containsKey(event)) throw StateError('No $event coverage');
  }
  if (previewFrames.contains(0)) throw StateError('No steering preview');
  stdout.writeln('Active preview frames at 30/120 Hz: $previewFrames');
  stdout.writeln('$checks frame comparisons, $counts');
}
