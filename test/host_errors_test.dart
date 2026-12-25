import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';

import '../server/local_battle.dart';
import '../server/problem_log.dart';
import '../server/race_store.dart';
import '../server/seat_tickets.dart';
import 'race_store_test.dart' show MemoryStore;
import 'support/online.dart';

/// The host answers this often that it is busy or just starting.
class _Busy extends BattleTransport {
  _Busy(super.port, this.left, this.status);
  int left;
  final int status;
  @override
  Future<String> ticket(
    String session, {
    String version = BattleTransport.build,
    String pilotName = '',
  }) {
    if (left-- > 0) throw TicketDenied(status);
    return super.ticket(session, version: version, pilotName: pilotName);
  }
}

void main() {
  setUp(() => HttpOverrides.global = null);
  final log = <String>[];
  setUp(log.clear);

  Future<LocalRaceHost> open([MemoryStore? store]) async {
    final host = LocalRaceHost.authenticated(
      SeatTickets((id) async => id),
      outbox: RaceOutbox(store ?? MemoryStore()),
      records: Records(finished: (_) async => 0),
    )..problems = ProblemLog(log.add);
    await host.start(manual: true);
    addTearDown(host.stop);
    return host;
  }

  /// A connection that says what it wants, whenever it wants.
  Future<(WebSocket, List<Map>)> raw(LocalRaceHost host, String pilot) async {
    final line = BattleTransport(host.port);
    final socket = await line.open(await line.ticket(pilot));
    final heard = <Map>[];
    socket.listen((data) => heard.add(jsonDecode(data as String) as Map));
    addTearDown(socket.close);
    return (socket, heard);
  }

  test('a refused pilot who still talks stops nobody', () async {
    final host = await open();
    for (final wish in [
      {'ranked': 1},
      {'invite': 'ABCDEF'},
      {'name': 'x'},
    ]) {
      final (socket, heard) = await raw(host, 'refused');
      // All of it is on its way before the host answers.
      socket.add(jsonEncode({'type': 'ready', 'v': 1, ...wish}));
      for (var i = 0; i < 20; i++) {
        socket.add('{"type":"ping"}');
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await until(() => socket.closeCode != null, '$wish');
      expect(
        heard.map((m) => m['type']),
        contains(anyOf('denied', 'nameTaken')),
      );
    }
    // An error that nobody catches would have failed this test as well.
    expect(log, isEmpty);
    final next = Phone(host.port, 'refused');
    addTearDown(next.session.dispose);
    await next.join();
    await until(() => next.session.stage == BattleStage.queued);
  });

  test('an error for one pilot leaves the race to the others', () async {
    final trial = await Trial.race(3);
    trial.host.problems = ProblemLog(log.add);
    final trace = trial.host.recoveryTrace!;
    trial.host.recoveryTrace = (line) {
      if (line.contains('departed')) throw StateError('broken');
      trace(line);
    };
    trial.phones.removeAt(0)
      ..session.forfeit()
      ..session.dispose();
    await until(() => log.isNotEmpty);
    expect(log.single, contains('PROBLEM message: Bad state: broken'));
    await trial.finish();
    for (final p in trial.phones) {
      expect(p.session.stage, BattleStage.finished, reason: trial.state);
      expect(p.session.agreement.summary(), {'differ': 0});
    }
  });

  void stranger(RaceSim sim) => sim.racers.add(
    Racer(
      index: 9,
      pilot: sim.racers.first.pilot,
      isHuman: true,
      callsign: 'x',
      loadout: sim.racers.first.loadout,
    ),
  );
  // Before the start pilots normally search again, after an error they do not.
  // Without racers even the record of the race cannot be written.
  for (final (moment, steps, harm, recorded) in [
    ('at the start', 0, stranger, true),
    ('while racing', 216, (RaceSim sim) => sim.racers.clear(), false),
  ]) {
    test('a race that breaks $moment ends without the others', () async {
      final store = MemoryStore();
      final host = await open(store);
      final phones = [for (var i = 0; i < 4; i++) Phone(host.port, 'p$i')];
      // Both wait at the start, so that every race is played as it runs.
      for (final pair in [phones.sublist(0, 2), phones.sublist(2)]) {
        for (final p in pair) {
          addTearDown(p.session.dispose);
          await p.join();
        }
        await until(() => pair.every((p) => p.session.count == 2));
        for (var i = 0; i < 1501; i++) {
          host.step();
        }
        await until(
          () => pair.every((p) => p.session.stage == BattleStage.loading),
        );
      }
      for (final p in phones) {
        p.load();
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
      for (var i = 0; i < steps; i++) {
        host.step();
      }
      expect(host.races, hasLength(2));
      expect(log, isEmpty);
      harm(host.races.first.sim);
      host.step();
      expect(host.races, hasLength(1));
      expect(host.raceTicks.single, steps + 1);
      expect(log.first, contains('PROBLEM race: '));
      expect(log.skip(1), [if (!recorded) contains('PROBLEM record: ')]);
      final hit = phones.take(2);
      await until(
        () => hit.every((p) => p.session.stage == BattleStage.failed),
      );
      for (final p in hit) {
        expect(p.session.error, startsWith('Race cancelled'));
      }
      if (recorded) {
        await until(() => store.saved.isNotEmpty);
        expect(store.saved.values.single.race['outcome'], 'void');
        expect(store.saved.values.single.race['reason'], 'error');
      }
    });
  }

  test('a busy host is asked again, a refusal is final', () async {
    BattleSession.joinRetryDelay = const Duration(milliseconds: 5);
    addTearDown(
      () => BattleSession.joinRetryDelay = const Duration(milliseconds: 600),
    );
    final host = await open();
    for (final (status, stage) in [
      (502, BattleStage.queued),
      (503, BattleStage.queued),
      (401, BattleStage.failed),
    ]) {
      final s = BattleSession(transport: _Busy(host.port, 2, status));
      addTearDown(s.dispose);
      await s.join('pilot');
      await until(() => s.stage != BattleStage.connecting);
      expect(s.stage, stage, reason: '$status ${s.error}');
    }
  });

  test('the log names our errors, never what a phone sent', () {
    final problems = ProblemLog(log.add);
    final here = StackTrace.current;
    for (var i = 0; i < 3600; i++) {
      problems('race', StateError('empty'), here);
    }
    expect(log, hasLength(2), reason: 'once, then once a minute');
    expect(log.first, contains('Bad state: empty'));
    expect(log.first, contains('host_errors_test'));
    problems('message', const FormatException('secret text'), here);
    expect(log.last, isNot(contains('secret')));
  });
}
