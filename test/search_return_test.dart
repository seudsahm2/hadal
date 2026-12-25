import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';

import '../server/local_battle.dart';
import '../server/race_store.dart';
import '../server/seat_tickets.dart';
import 'race_store_test.dart' show MemoryStore;
import 'support/online.dart';

/// A pilot whose connection breaks during a public search goes on searching.
void main() {
  setUp(() => HttpOverrides.global = null);
  const hold = LocalRaceHost.searchHoldSeconds * 60;

  Future<LocalRaceHost> open({Records? records}) async {
    final host = LocalRaceHost.authenticated(
      SeatTickets((id) async => id),
      outbox: records == null ? null : RaceOutbox(MemoryStore()),
      records: records,
    );
    await host.start(manual: true);
    addTearDown(host.stop);
    return host;
  }

  Future<Phone> search(int port, String pilot, {bool ranked = false}) async {
    final p = Phone(port, pilot, ranked: ranked);
    addTearDown(() => p.session.dispose());
    await p.join();
    await until(() => p.session.stage == BattleStage.queued, pilot);
    return p;
  }

  void steps(LocalRaceHost host, int count) {
    for (var i = 0; i < count; i++) {
      host.step();
    }
  }

  test('an absent pilot is not matched, and keeps the time waited', () async {
    final host = await open();
    final a = await search(host.port, 'a');
    steps(host, 1200);
    final b = await search(host.port, 'b');
    await until(() => a.session.count == 2);

    await a.line.drop();
    await until(() => b.session.count == 1, 'the host heard of it');
    expect(a.session.stage, BattleStage.queued);
    expect(a.session.reconnecting, isTrue);
    // Long after this grid would have started.
    steps(host, 2400);
    expect(host.raceTicks, isEmpty);

    a.line.down = false;
    await until(() => !a.session.reconnecting && b.session.count == 2);
    expect(a.session.count, 2);
    expect(a.session.waitSeconds, 60);
    expect(a.session.recoveries, 1);
    steps(host, 1);
    await until(
      () => [a, b].every((p) => p.session.stage == BattleStage.loading),
      'race',
    );
  });

  test('a race that found the pilot meanwhile is not missed', () async {
    final host = await open();
    final relay = await Relay.to(host.port);
    final a = await search(relay.port, 'a');
    final b = await search(host.port, 'b');
    await until(() => a.session.count == 2);
    // The host still believes in the connection, so it starts the race.
    a.line.down = true;
    relay.cut();
    await until(() => a.session.reconnecting);
    steps(host, 1501);
    await until(() => b.session.stage == BattleStage.loading);
    expect(a.session.stage, BattleStage.queued);

    a.line.down = false;
    await until(() => a.session.stage == BattleStage.loading, 'the seat');
    expect(a.session.reconnecting, isFalse);
    expect(a.session.seed, b.session.seed);
    for (final p in [a, b]) {
      p.load();
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    steps(host, 60);
    await until(
      () => [a, b].every((p) => p.session.stage == BattleStage.racing),
      'both race',
    );
  });

  test('the host does not have to notice the loss first', () async {
    final host = await open();
    final relay = await Relay.to(host.port);
    final a = await search(relay.port, 'a');
    final b = await search(host.port, 'b');
    await until(() => a.session.count == 2);
    relay.cut();
    await until(() => a.session.recoveries == 1, 'back');
    expect([a.session.count, b.session.count], [2, 2]);
    // Whatever the old connection still does has no effect.
    steps(host, 60);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect([a.session.count, b.session.count], [2, 2]);
  });

  test('the place is kept for a minute, then the pilot is told', () async {
    final host = await open();
    final a = await search(host.port, 'a');
    final b = await search(host.port, 'b');
    await until(() => b.session.count == 2);
    await a.line.drop();
    await until(() => b.session.count == 1);
    steps(host, hold - 1);
    a.line.down = false;
    await until(() => !a.session.reconnecting, 'just in time');

    await until(() => b.session.count == 2);
    // Away again without a race, so that only the minute counts.
    b.session.dispose();
    await until(() => a.session.count == 1);
    await a.line.drop();
    await until(() => a.session.reconnecting);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    steps(host, hold);
    a.line.down = false;
    await until(() => a.session.stage == BattleStage.failed);
    expect(a.session.error, contains('Search again'));
    expect(a.session.error, isNot(contains('room')));
  });

  test('who cancels or searches anew leaves nothing behind', () async {
    final host = await open();
    final b = await search(host.port, 'b');
    final a = await search(host.port, 'a');
    await until(() => b.session.count == 2);
    a.session.dispose();
    await until(() => b.session.count == 1);

    // The app was closed and opened again, on a new connection.
    final before = await search(host.port, 'a');
    await until(() => b.session.count == 2);
    await before.line.drop();
    final after = await search(host.port, 'a');
    await until(() => after.session.count == 2);
    before.line.down = false;
    await until(() => before.session.stage == BattleStage.failed);
    steps(host, hold + 1);
    await until(
      () => [b, after].every((p) => p.session.stage == BattleStage.loading),
    );
    expect(after.session.names, hasLength(2));
  });

  test('a room opened after a lost search outlives that search', () async {
    final host = await open();
    Future<void> see(bool Function() done, String what) => until(() {
      steps(host, 1);
      return done();
    }, what);
    final a = Phone(host.port, 'a', ship: ShipId.viper);
    addTearDown(() => a.session.dispose());
    await a.join();
    await until(() => a.session.stage == BattleStage.queued);
    await a.killed(invite: 'create');
    await a.join();
    await see(() => a.session.roomCode.isNotEmpty, 'room');
    final friend = Phone(host.port, 'b', invite: a.session.roomCode);
    addTearDown(() => friend.session.dispose());
    await friend.join();
    await see(() => friend.session.count == 2, 'friend');

    // Away from the room at the moment the old search would have ended.
    await a.line.drop();
    await see(() => friend.session.awaySeats.isNotEmpty, 'away');
    steps(host, hold + 1);
    a.line.down = false;
    await see(() => friend.session.awaySeats.isEmpty, 'back in the room');
    friend.session.setReady(true);
    await see(() => a.session.mayStart, 'ready');
    a.session.startNow();
    await see(() => friend.session.stage == BattleStage.loading, 'race');
    // The grid order is drawn by lot.
    expect(
      friend.session.roster.map((r) => r.loadout?.ship.id),
      unorderedEquals([ShipId.viper, ShipId.rov7]),
    );
  });

  test('a ranked search stays ranked, even without the database', () async {
    final records = Records(ratings: {'a': 1400, 'b': 1010, 'c': 1000});
    final host = await open(records: records);
    final a = await search(host.port, 'a', ranked: true);
    final b = await search(host.port, 'b', ranked: true);
    await until(() => a.session.count == 2);
    records.down = true;
    await b.line.drop();
    await until(() => a.session.count == 1);
    b.line.down = false;
    await until(() => !b.session.reconnecting && b.session.count == 2);
    expect(b.session.ranked, isTrue);
    records.down = false;
    // The rating still counts: the closest rival comes first.
    final c = await search(host.port, 'c', ranked: true);
    steps(host, 1501);
    await until(
      () => [b, c].every((p) => p.session.stage == BattleStage.loading),
    );
    expect(a.session.stage, BattleStage.queued);
  });

  test('left alone before the start, the new search is kept too', () async {
    final host = await open();
    final a = await search(host.port, 'a');
    final b = await search(host.port, 'b');
    await until(() => a.session.count == 2);
    steps(host, 1501);
    await until(() => a.session.stage == BattleStage.loading);
    b.session.forfeit();
    await until(() => a.session.stage == BattleStage.queued);
    await a.line.drop();
    await until(() => a.session.reconnecting);
    a.line.down = false;
    await until(() => !a.session.reconnecting);
    expect(a.session.stage, BattleStage.queued);
  });

  test('an older app gets no key it could misuse', () async {
    final host = await open();
    final ticket = await Line(host.port).ticket('old');
    final socket = await Line(host.port).open(ticket);
    addTearDown(socket.close);
    final heard = <Map>[];
    socket.listen((m) => heard.add(jsonDecode(m as String) as Map));
    socket.add(jsonEncode({'type': 'ready', 'v': 1, 'resume': 1, 'dnf': 1}));
    await until(() => heard.any((m) => m['type'] == 'queued'));
    expect(heard.last.containsKey('resume'), isFalse);
  });
}
