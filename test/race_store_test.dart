import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/new_uuid.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';

import '../server/battle_room.dart';
import '../server/local_battle.dart';
import '../server/race_record.dart';
import '../server/race_store.dart';
import 'restart_test.dart' show Peer;

/// Stands in for record_race. The same race again changes nothing.
class MemoryStore implements RaceStore {
  final saved = <String, RaceRecord>{};
  final attempts = <String>[];

  /// Runs after the race is durable, like a lost reply.
  Object? Function(int attempt)? after;
  Object? Function(int attempt)? before;

  @override
  Future<void> save(RaceRecord record) async {
    attempts.add(record.id);
    final early = before?.call(attempts.length);
    if (early != null) throw early;
    final existing = saved[record.id];
    if (existing != null &&
        jsonEncode(existing.race) != jsonEncode(record.race)) {
      throw RaceRejected('23505');
    }
    saved[record.id] = record;
    final late = after?.call(attempts.length);
    if (late != null) throw late;
  }
}

BattleRoom race([int seats = 6]) =>
    BattleRoom(['a', 'b', 'c', 'd', 'e', 'f'].take(seats).toList(), seed: 431)
      ..recordReplay();

void finish(BattleRoom room) {
  while (!room.finished && room.sim.ticks < 12000) {
    room.step();
    if (room.sim.ticks % 3 == 0) room.takeFrame();
  }
  expect(room.finished, isTrue);
}

RaceRecord record([String id = 'race']) {
  final room = race(2);
  finish(room);
  return RaceRecord.finished(id, room, mode: 'quick');
}

List<Peer> join(LocalRaceHost host, List<Peer> peers) {
  for (final p in peers) {
    p.deliver({'type': 'ready', 'v': 1, 'dnf': 1, 'combat': 1});
  }
  // Two pilots wait 25 seconds for a fuller grid.
  for (var i = 0; i < 1600 && peers.first.sent.last['type'] != 'start'; i++) {
    host.step();
  }
  for (final p in peers) {
    p.deliver({'type': 'loaded'});
  }
  return peers;
}

Map packet(int seq, {double steer = 0, int buttons = 0, int? move}) => {
  'type': 'input',
  'seq': seq,
  'steer': steer,
  'climb': .1,
  'buttons': buttons,
  'move': ?move,
};

void main() {
  group('record', () {
    test('saved inputs alone reproduce the saved result', () {
      for (final combat in [true, false]) {
        final room = BattleRoom(
          ['a', 'b', 'c', 'd', 'e', 'f'],
          seed: 97,
          fairCombat: combat,
        )..recordReplay();
        for (var seq = 0; !room.finished && seq < 12000; seq++) {
          if (seq % 2 == 0) {
            for (final (i, id) in room.members.indexed) {
              room.accept(
                id,
                packet(
                  seq,
                  steer: ((seq ~/ 20 + i) % 5 - 2) / 3,
                  buttons: (seq ~/ 30 + i) % 16,
                  move: seq % 200 == 0 ? i % 5 : null,
                ),
              );
            }
          }
          if (seq == 500) room.neutralize(room.members[0]);
          if (seq == 900) room.depart(room.members[1], forfeit: true);
          if (seq == 1000) room.depart(room.members[2], forfeit: false);
          room.step();
          if (seq % 3 == 0) room.takeFrame();
        }
        final r = RaceRecord.finished('x', room, mode: 'quick');
        final seats = r.race['seats'] as List;
        expect(seats[1]['status'], 'forfeit');
        expect(seats[2]['status'], 'dnf');
        for (final s in seats.skip(1).take(2)) {
          expect(s.keys, isNot(anyOf(contains('lumen'), contains('place'))));
        }
        final wire = jsonDecode(jsonEncode(r.race)) as Map;
        expect(RaceRecord.reproduces(wire, r.inputs!), isTrue);
        expect(r.inputs!.length, lessThan(300000));
        for (final (key, value) in [('time', 1.5), ('lumen', 999)]) {
          final forged = jsonDecode(jsonEncode(r.race)) as Map;
          forged['seats'][0][key] = value;
          expect(RaceRecord.reproduces(forged, r.inputs!), isFalse);
        }
      }
    });

    test('exact ties share a place and its payout', () {
      final room = race(2);
      for (final r in room.sim.racers) {
        r.x = 0;
      }
      finish(room);
      final a = room.sim.racers[0], b = room.sim.racers[1];
      b
        ..finishTime = a.finishTime
        ..place = a.place = 1
        ..lumen = a.lumen = 0;
      final seats =
          RaceRecord.finished('x', room, mode: 'quick').race['seats'] as List;
      expect(seats.map((s) => s['place']), [1, 1]);
      expect(seats.map((s) => s['lumen']), [60, 60]);
    });

    test('an unfinished race cannot be recorded as finished', () {
      expect(
        () => RaceRecord.finished('x', race(), mode: 'quick'),
        throwsStateError,
      );
    });

    test('race IDs are unique version 4 UUIDs', () {
      final ids = {for (var i = 0; i < 1000; i++) newUuid()};
      expect(ids, hasLength(1000));
      final uuid = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      );
      expect(ids.every(uuid.hasMatch), isTrue);
    });
  });

  group('outbox', () {
    test('a lost reply is retried until confirmed and saved once', () async {
      final store = MemoryStore()
        ..after = (n) => n < 4 ? TimeoutException('lost reply') : null;
      final waits = <int>[];
      final box = RaceOutbox(
        store,
        pause: (d) async => waits.add(d.inMilliseconds),
      );
      box.add(record());
      await pumpEventQueue();
      expect(box.length, 0);
      expect(store.attempts, hasLength(4));
      expect(store.saved, hasLength(1));
      for (final (i, base) in [1000, 2000, 4000].indexed) {
        expect(waits[i], inInclusiveRange(base * .75, base * 1.25));
      }
    });

    test('an outage keeps order and the wait stops growing', () async {
      final store = MemoryStore()
        ..before = (n) => n <= 20 ? const SocketException('down') : null;
      final waits = <int>[];
      final box = RaceOutbox(
        store,
        pause: (d) async => waits.add(d.inMilliseconds),
      );
      for (final id in ['1', '2', '3']) {
        box.add(record(id));
      }
      await pumpEventQueue(times: 200);
      expect(store.saved.keys, ['1', '2', '3']);
      expect(waits.last, lessThanOrEqualTo(75000));
    });

    test('a refused race is reported and does not block the next', () async {
      final trace = <String>[];
      final store = MemoryStore()
        ..before = (n) => n == 1 ? RaceRejected('22023') : null;
      final box = RaceOutbox(store, trace: trace.add);
      box
        ..add(record('bad'))
        ..add(record('good'));
      await pumpEventQueue();
      expect(store.saved.keys, ['good']);
      expect(trace.single, 'race rejected bad 22023');
    });

    test('a full queue drops the new race and says so', () {
      final trace = <String>[];
      final store = MemoryStore();
      final box = RaceOutbox(store, trace: trace.add);
      final r = record();
      for (var i = 0; i <= RaceOutbox.capacity; i++) {
        box.add(r);
      }
      expect(box.length, RaceOutbox.capacity);
      expect(trace.single, startsWith('race store full'));
    });

    test('shutdown skips the current wait and stops in time', () async {
      final trace = <String>[];
      final store = MemoryStore()
        ..before = (n) => n == 7 ? null : const SocketException('down');
      final box = RaceOutbox(store, trace: trace.add)..add(record());
      // Reach a wait of several seconds, then close.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final clock = Stopwatch()..start();
      await box.close(const Duration(seconds: 3));
      expect(store.saved, hasLength(1));
      expect(clock.elapsedMilliseconds, lessThan(2500));

      final dead = MemoryStore()..before = (_) => const SocketException('down');
      final stuck = RaceOutbox(dead, trace: trace.add)..add(record('lost'));
      clock.reset();
      await stuck.close(const Duration(milliseconds: 600));
      expect(clock.elapsedMilliseconds, lessThan(1500));
      expect(trace.last, 'race not saved before shutdown lost');
    });

    test('only errors that cannot recover are permanent', () {
      Exception of(int status, String code) =>
          SupabaseRaceStore.failure(status, jsonEncode({'code': code}));
      for (final code in ['22023', '23505', '23514', '22P02', '23502']) {
        expect(of(400, code), isA<RaceRejected>());
      }
      // A deleted account, a missing function, bad key, timeout, gateway page.
      for (final (status, code) in [
        (409, '23503'),
        (404, 'PGRST202'),
        (401, ''),
        (500, '57014'),
      ]) {
        expect(of(status, code), isA<HttpException>());
      }
      expect(SupabaseRaceStore.failure(502, '<html>'), isA<HttpException>());
    });

    test('the store accepts only a secret key over HTTPS', () {
      final https = Uri.parse('https://example.supabase.co');
      expect(
        () => SupabaseRaceStore(https, 'sb_publishable_x'),
        throwsArgumentError,
      );
      expect(
        () => SupabaseRaceStore(https.replace(scheme: 'http'), 'sb_secret_x'),
        throwsArgumentError,
      );
    });
  });

  group('host', () {
    test('saves a finished race once under its own ID', () async {
      final store = MemoryStore();
      final peers = [Peer(), Peer()];
      final host = LocalRaceHost.offlineTest(
        peers: peers,
        course: 431,
        outbox: RaceOutbox(store),
      );
      join(host, peers);
      for (
        var i = 0;
        i < 12000 && peers.first.sent.last['type'] != 'finish';
        i++
      ) {
        host.step();
      }
      await pumpEventQueue();
      final r = store.saved.values.single;
      expect(r.race['outcome'], 'finished');
      expect(r.race['mode'], 'quick');
      final wire = jsonDecode(jsonEncode(r.race)) as Map;
      expect(RaceRecord.reproduces(wire, r.inputs!), isTrue);
      await host.stop();
      expect(store.saved, hasLength(1));
    });

    test('a finisher keeps the result when everyone then leaves', () async {
      final store = MemoryStore();
      final peers = [Peer(), Peer()];
      final host = LocalRaceHost.offlineTest(
        peers: peers,
        course: 431,
        outbox: RaceOutbox(store),
      );
      join(host, peers);
      // The first seat boosts and the second is held back by hitting nothing.
      var seq = 0;
      int? winner;
      while (winner == null && seq < 12000) {
        for (final (i, p) in peers.indexed) {
          if (p.sent.isEmpty) continue;
          p.deliver(packet(seq, buttons: i == 0 ? 1 : 0));
        }
        seq++;
        host.step();
        final last = peers.first.sent.last;
        if (last['type'] == 'finish') fail('Both finished together');
        final hulls = last['hulls'] as List?;
        if (hulls == null) continue;
        for (final (i, h) in hulls.indexed) {
          if (h[15] != null) winner = i;
        }
      }
      for (final p in peers) {
        p.deliver({'type': 'forfeit'});
      }
      await pumpEventQueue();
      for (var i = 0; i < 5; i++) {
        host.step();
      }
      await pumpEventQueue();
      final r = store.saved.values.single;
      expect(r.race['outcome'], 'finished');
      final seats = r.race['seats'] as List;
      expect(seats[winner!]['place'], 1);
      expect(seats[winner]['lumen'], greaterThanOrEqualTo(60));
      expect(seats[1 - winner]['status'], 'forfeit');
      await host.stop();
    });

    for (final seats in [2, 6]) {
      test('$seats pilots, the time limit spares those who finished', () async {
        final store = MemoryStore();
        final peers = List.generate(seats, (_) => Peer());
        final host = LocalRaceHost.offlineTest(
          peers: peers,
          course: 431,
          outbox: RaceOutbox(store),
        );
        join(host, peers);
        List? hulls;
        for (var i = 0; i < 12000; i++) {
          // One pilot flies clean and boosts. The rest scrape along a wall.
          for (final (n, p) in peers.indexed) {
            p.deliver(
              packet(i, steer: n == 0 ? 0 : 1, buttons: n == 0 ? 1 : 0),
            );
          }
          host.step();
          hulls = peers.first.sent.last['hulls'] as List?;
          if (hulls != null && hulls.any((h) => h[15] != null)) break;
        }
        final done = [for (final h in hulls!) h[15] != null];
        expect(done, contains(false));
        host.timeLimit = 0;
        host.step();
        host.step();
        await pumpEventQueue();
        final r = store.saved.values.single;
        expect(r.race['outcome'], 'finished');
        for (final p in peers) {
          final seat = p.sent.firstWhere((m) => m['type'] == 'start')['seat'];
          final saved = (r.race['seats'] as List)[seat];
          final voids = p.sent.where((m) => m['type'] == 'void');
          expect(saved['status'], done[seat] ? 'finished' : 'dnf');
          expect(voids, hasLength(done[seat] ? 0 : 1));
          // The app already on phones must accept what it is sent.
          final app = BattleSession();
          addTearDown(app.dispose);
          final sim = BattleRoom([
            for (var i = 0; i < seats; i++) '$i',
          ], seed: r.race['seed'] as int).sim;
          for (final m in p.sent) {
            app.receivePacket(m);
            if (m['type'] == 'start') app.loaded();
            for (var n = 0; n < 4 && app.stage == BattleStage.racing; n++) {
              app.advance(.05, sim, () {});
            }
          }
          for (var n = 0; n < 40 && app.stage == BattleStage.racing; n++) {
            app.advance(.05, sim, () {});
          }
          expect(
            app.stage,
            done[seat] ? BattleStage.finished : BattleStage.failed,
          );
          if (!done[seat]) expect(app.error, contains('timed out'));
        }
        expect(RaceRecord.reproduces(r.race, r.inputs!), isTrue);
        await host.stop();
        expect(store.saved, hasLength(1));
      });
    }

    test('a race nobody finishes in time is void', () async {
      final store = MemoryStore();
      final peers = [Peer(), Peer()];
      final host = LocalRaceHost.offlineTest(
        peers: peers,
        course: 431,
        outbox: RaceOutbox(store),
      );
      join(host, peers);
      for (var i = 0; i < 600; i++) {
        host.step();
      }
      host.timeLimit = 0;
      host.step();
      await pumpEventQueue();
      final race = store.saved.values.single.race;
      expect(race['outcome'], 'void');
      expect(race['reason'], 'timeout');
      for (final p in peers) {
        expect(p.sent.last['reason'], 'timeout');
      }
      await host.stop();
    });

    test('a race everyone leaves before a finish is void', () async {
      final store = MemoryStore();
      final peers = [Peer(), Peer()];
      final host = LocalRaceHost.offlineTest(
        peers: peers,
        course: 431,
        outbox: RaceOutbox(store),
      );
      join(host, peers);
      for (var i = 0; i < 300; i++) {
        host.step();
      }
      for (final p in peers) {
        p.deliver({'type': 'forfeit'});
      }
      await pumpEventQueue();
      final race = store.saved.values.single.race;
      expect(race['outcome'], 'void');
      expect(race['reason'], 'disconnected');
      await host.stop();
      expect(store.saved, hasLength(1));
    });
  });
}
