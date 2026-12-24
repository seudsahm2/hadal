import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';

import '../server/battle_room.dart';
import 'restart_test.dart' show Peer;

const seed = 126704;
const pilots = ['a', 'b', 'c', 'd', 'e', 'f'];

/// Everything about the guardian and what it did to each pilot.
String guardian(RaceSim sim) => jsonEncode([
  for (final d in sim.predators)
    [
      [d.y, d.age, d.active, d.warned, d.passed, d.hits],
      [d.stunnedUntil, d.strikeAt, d.wokeAt.isFinite ? d.wokeAt : -1],
    ],
  for (final r in sim.racers)
    [r.escapes, r.hull, r.stunTimer, r.vx, r.vy, r.lumen, r.item?.name],
]);

List<List<Object>> cues(RaceSim sim) => [
  for (var i = 0; i < sim.events.count; i++)
    if (sim.events[i] case final e
        when const {
          RaceEventType.dragonWarning,
          RaceEventType.dragonBite,
          RaceEventType.dragonStagger,
        }.contains(e.type))
      [sim.ticks, e.type.name, e.racer, e.x, e.y],
];

/// One race on the host. Half the pilots swim into the jaws and shoot at them,
/// the others turn away.
class HostRace {
  HostRace() {
    while (!room.finished) {
      if (room.sim.ticks % 3 == 0) _steer();
      room.step();
      states.add(guardian(room.sim));
      events.addAll(cues(room.sim));
      if (room.sim.ticks % 3 == 0 || room.finished) {
        frames.add((room.sim.ticks, jsonEncode(room.takeFrame())));
      }
    }
  }

  final room = BattleRoom(pilots, seed: seed);

  /// By tick, the first one at index 0.
  final states = <String>[];
  final events = <List<Object>>[];
  final frames = <(int, String)>[];

  void _steer() {
    final sim = room.sim;
    for (final (seat, id) in room.members.indexed) {
      final r = sim.racers[seat];
      final jaw = sim.predators
          .where((d) => d.active && d.y > r.y && d.y - r.y < 1100)
          .firstOrNull;
      final x = jaw == null
          ? sim.track.lineXAt(r.y + 300)
          : (seat.isEven ? jaw.eyeX : jaw.escapeX);
      final h = jaw == null ? sim.track.lineHAt(r.y + 300) : jaw.height;
      room.accept(id, {
        'type': 'input',
        'seq': sim.ticks,
        'steer': ((x - r.x) / 90).clamp(-1.0, 1.0),
        'climb': ((h - r.h) / 40).clamp(-1.0, 1.0),
        // Tridents are kept for the guardian.
        'buttons':
            (r.item != PowerUp.apexTrident ||
                    sim.predators.any((d) => d.canAim(r, sim.time))
                ? 4
                : 0) |
            (sim.ticks % 90 == 0 ? 1 : 0),
      });
    }
  }
}

/// Answers a lost connection like the host: a new key and the missed frames.
class Link extends BattleTransport {
  Link(this.race) : super(0);
  final HostRace race;

  /// Frames the host has sent so far, on any connection.
  int sent = 0, resumes = 0;

  /// No network at all.
  bool down = false;
  Peer peer = Peer();

  @override
  Future<void> wake() async {}
  @override
  Future<String> ticket(
    String session, {
    String version = BattleTransport.build,
    String pilotName = '',
  }) async => 'local';
  @override
  Future<WebSocket> open(String ticket) async => peer;
  @override
  Future<WebSocket> resume(String key, int tick) async {
    if (down) throw const SocketException('no network');
    final next = peer = Peer();
    final through = race.frames[sent - 1].$1;
    resumes++;
    scheduleMicrotask(() {
      next.deliver({
        'type': 'resumed',
        'v': 1,
        'resume': 'key$resumes',
        'seat': 0,
        'seed': seed,
        'after': tick,
        'through': through,
      });
      for (final (at, wire) in race.frames.take(sent)) {
        if (at > tick) next.inbox.add(wire);
      }
    });
    return next;
  }
}

void main() {
  final race = HostRace();

  test('the race used here has every kind of guardian encounter', () {
    int count(String type) => race.events.where((e) => e[1] == type).length;
    expect(count('dragonWarning'), greaterThanOrEqualTo(6));
    expect(count('dragonBite'), greaterThanOrEqualTo(2));
    expect(race.room.sim.racers.any((r) => r.escapes > 0), isTrue);
    expect(count('dragonStagger'), greaterThanOrEqualTo(1));
  });

  final encounters = {for (final e in race.events) e[0] as int}.toList();
  for (final (name, stall, drop) in [
    ('a steady connection', 0, false),
    ('packets that arrive half a second late in one burst', 30, false),
    ('packets that arrive 1.2 seconds late in one burst', 72, false),
    ('a connection lost at every encounter', 72, true),
  ]) {
    test('guardian and pilots stay the same with $name', () async {
      final link = Link(race);
      final phone = BattleSession(transport: link);
      addTearDown(phone.dispose);
      await phone.join('session');
      link.peer.deliver({'type': 'queued', 'count': 6});
      link.peer.deliver({
        'type': 'start',
        'v': 1,
        'hz': 60,
        'size': 6,
        'seat': 0,
        'seed': seed,
        'resume': 'key',
        'dnf': 1,
        'combat': 1,
      });
      phone.loaded();
      final sim = RaceSim(
        seed: seed,
        authoritative: true,
        fairCombat: true,
        viewerSeat: 0,
        setups: phone.roster,
      );
      final seen = <List<Object>>[];
      Future<void> paint() async {
        phone.advance(1 / 60, sim, () {
          expect(
            guardian(sim),
            race.states[sim.ticks - 1],
            reason: 'tick ${sim.ticks}',
          );
          seen.addAll(cues(sim));
        });
        // Between two frames the phone reads its connection again.
        await Future<void>.delayed(Duration.zero);
      }

      var held = 0;
      final troubles = List.of(encounters);
      for (final (tick, wire) in race.frames) {
        link.sent++;
        if (held == 0 && troubles.isNotEmpty && tick >= troubles.first) {
          held = stall ~/ 3;
          troubles.removeWhere((t) => t <= tick + stall + 20);
          if (drop) {
            link.down = true;
            await link.peer.close();
          }
        }
        if (held > 0) {
          held--;
          if (held == 0 && drop) {
            // The phone comes back by itself and gets what it missed.
            link.down = false;
            final before = link.resumes;
            while (link.resumes == before) {
              await Future<void>.delayed(const Duration(milliseconds: 20));
            }
          } else if (held == 0) {
            final after = race.frames[link.sent - 1 - stall ~/ 3].$1;
            for (final (at, late) in race.frames.take(link.sent)) {
              if (at > after) link.peer.inbox.add(late);
            }
          }
        } else {
          link.peer.inbox.add(wire);
        }
        for (var i = 0; i < 3; i++) {
          await paint();
        }
      }
      for (var i = 0; i < 900 && phone.stage != BattleStage.finished; i++) {
        await paint();
      }
      expect(phone.error, isEmpty);
      expect(phone.stage, BattleStage.finished);
      expect(sim.ticks, race.room.sim.ticks);
      expect(seen, race.events);
      expect(phone.agreement.summary(), {'differ': 0});
      expect(link.resumes, drop ? greaterThan(1) : 0);
    });
  }
}
