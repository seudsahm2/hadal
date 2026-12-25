@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';

import '../server/battle_room.dart';
import '../server/local_battle.dart';
import '../server/race_record.dart';
import '../server/race_store.dart';
import '../server/seat_tickets.dart';
import 'race_store_test.dart' show MemoryStore;
import 'support/online.dart';

Map<String, Object> input(int seq, {double steer = 0, int buttons = 0}) => {
  'type': 'input',
  'seq': seq,
  'steer': steer,
  'climb': 0,
  'buttons': buttons,
};

/// Sends everything and lets the host read it before its clock moves on.
/// Windows sends one small packet per turn of the event loop.
Future<void> pump(Phone phone, List<String> messages) async {
  messages.forEach(phone.line.socket!.add);
  for (var i = 0; i < messages.length * 2; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('sending faster gives no advantage and no bigger record', () {
    BattleRoom race(int perTick) {
      final room = BattleRoom(['fast', 'other'], seed: 77)..recordReplay();
      var seq = 0;
      while (!room.finished) {
        // The same wishes, once or two hundred times per step.
        final tick = room.sim.ticks;
        for (var i = 0; i < perTick; i++) {
          room.accept(
            'fast',
            input(
              seq++,
              steer: sin(tick / 40),
              buttons: tick % 3 == 0 ? 15 : 0,
            ),
          );
        }
        room.step();
      }
      return room;
    }

    final once = race(1), flood = race(200);
    expect(flood.sim.ticks, once.sim.ticks);
    expect(
      [for (final r in flood.sim.racers) r.finishTime],
      [for (final r in once.sim.racers) r.finishTime],
    );
    final small = once.recordReplay().encode().length;
    final big = flood.recordReplay().encode().length;
    expect(big, lessThan(small * 2));
    final record = RaceRecord.finished('id', flood, mode: 'quick');
    expect(
      RaceRecord.reproduces(
        jsonDecode(jsonEncode(record.race)) as Map,
        record.inputs!,
      ),
      isTrue,
    );
  });

  test('nonsense on the wire harms nobody', () async {
    final trial = await Trial.race(3);
    final bad = trial.phones.first;
    final random = Random(5);
    Object? junk(int depth) => switch (random.nextInt(depth > 2 ? 6 : 8)) {
      0 => null,
      1 => random.nextInt(1 << 32) - (1 << 31),
      2 => random.nextDouble() * 1e308,
      3 => random.nextBool(),
      4 => 'x' * random.nextInt(40),
      5 => -random.nextInt(9),
      6 => [for (var i = 0; i < random.nextInt(4); i++) junk(depth + 1)],
      _ => {for (var i = 0; i < random.nextInt(4); i++) 'k$i': junk(depth + 1)},
    };
    const types = [
      'ready', 'loaded', 'input', 'rematch', 'startNow', 'timing', 'back', //
      'hello', 'finish', 'void', 'frame',
    ];
    for (var i = 0; i < 400; i++) {
      bad.line.socket!.add(
        random.nextInt(5) == 0
            ? '{"type":${'[' * random.nextInt(60)}'
            : jsonEncode({
                'type': types[random.nextInt(types.length)],
                for (final key in [
                  'seq',
                  'steer',
                  'climb',
                  'buttons',
                  'move',
                  'v',
                  'invite',
                  'name',
                  'ship',
                  'want',
                  'ms',
                  'after',
                  'left',
                ])
                  if (random.nextBool()) key: junk(0),
              }),
      );
      if (i % 40 == 0) await trial.play(6);
    }
    await trial.finish();
    final [_, second, third] = trial.phones;
    expect(second.session.stage, BattleStage.finished, reason: trial.state);
    expect(third.session.times, second.session.times);
    expect(second.session.agreement.summary(), {'differ': 0});
  });

  test('a flood of messages ends in leaving the race', () async {
    final trial = await Trial.race(3);
    final bad = trial.phones.removeAt(0);
    addTearDown(bad.session.dispose);
    for (var i = 0; i < 10 && !trial.logged('forfeit=true'); i++) {
      await pump(bad, List.filled(500, '{"type":"input"}'));
      // The others keep getting their race meanwhile.
      await trial.play(6);
    }
    expect(trial.logged('forfeit=true'), isTrue, reason: trial.state);
    await trial.finish();
    expect(trial.phones.first.session.stage, BattleStage.finished);
  });

  test('a phone that was cut off may send its backlog', () async {
    final trial = await Trial.race(2);
    // Fifteen seconds of controls on a fast display, almost at once. The
    // phones hear from the host in between, or they would reconnect.
    for (var part = 0; part < 3; part++) {
      await pump(trial.phones.first, [
        for (var i = 0; i < 5 * 130; i++) jsonEncode(input(100 + i)),
      ]);
      await trial.play(6);
    }
    await trial.play(300);
    expect(trial.logged('departed'), isFalse);
    expect(trial.logged('detached'), isFalse);
  });

  test('leaving the grid does not cancel the race for the others', () async {
    final trial = await Trial.open(4);
    final leaver = trial.phones.removeAt(1);
    final seat = leaver.session.seat;
    leaver.session.forfeit();
    await until(() => trial.logged('departed'));
    for (final p in trial.phones) {
      p.load();
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await trial.finish();
    for (final p in trial.phones) {
      expect(p.session.stage, BattleStage.finished, reason: trial.state);
      expect(p.session.times[seat], isNull);
      expect(p.session.times[p.session.seat], isNotNull);
      expect(p.session.agreement.summary(), {'differ': 0});
    }
  });

  test('a phone that never loads loses only its own seat', () async {
    final trial = await Trial.open(3);
    final stuck = trial.phones.removeAt(0);
    addTearDown(stuck.session.dispose);
    for (final p in trial.phones) {
      p.load();
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    trial.steps(60 * 60 + 1);
    await until(() => stuck.session.stage == BattleStage.failed);
    expect(stuck.session.error, contains('timed out'));
    await trial.finish();
    for (final p in trial.phones) {
      expect(p.session.stage, BattleStage.finished, reason: trial.state);
    }
  });

  test('a pilot left alone on the grid searches on by itself', () async {
    final trial = await Trial.open(2);
    final [leaver, other] = trial.phones;
    // The other one may have loaded already.
    other.load();
    leaver.session.forfeit();
    await until(() => other.session.stage == BattleStage.queued);
    expect(other.session.count, 1);
    // The end of that grid is not the end of the race to come.
    trial.log.clear();
    final next = Phone(trial.host.port, 'pilot-9');
    trial.phones[0] = next;
    await next.join();
    await until(() => other.session.count == 2);
    trial.steps(1501);
    await until(() => other.session.stage == BattleStage.loading);
    for (final p in trial.phones) {
      p.load();
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await trial.finish();
    for (final p in trial.phones) {
      expect(p.session.stage, BattleStage.finished, reason: trial.state);
      expect(p.session.agreement.summary(), {'differ': 0});
    }
  });

  test('breaking grid after grid means a wait, only for that pilot', () async {
    HttpOverrides.global = null;
    final host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
    await host.start(manual: true);
    addTearDown(host.stop);
    final other = BattleSession(transport: BattleTransport(host.port));
    addTearDown(other.dispose);
    await other.join('other');
    await until(() => other.stage == BattleStage.queued);
    Future<BattleSession> search() async {
      final session = BattleSession(transport: BattleTransport(host.port));
      addTearDown(session.dispose);
      await session.join('breaker');
      await until(() => session.stage != BattleStage.connecting);
      return session;
    }

    void steps(int n) {
      for (var i = 0; i < n; i++) {
        host.step();
      }
    }

    for (var i = 0; i < LocalRaceHost.brokenGrids; i++) {
      final breaker = await search();
      expect(breaker.stage, BattleStage.queued, reason: 'search $i');
      steps(1501);
      await until(() => breaker.stage == BattleStage.loading);
      breaker.dispose();
      await until(() => other.stage == BattleStage.queued);
    }
    final refused = await search();
    expect(refused.stage, BattleStage.failed);
    expect(refused.error, contains('left several races'));
    steps(LocalRaceHost.gridWaitSeconds * 60);
    expect((await search()).stage, BattleStage.queued);
  });

  test('a cancelled grid is saved once and pays nobody', () async {
    HttpOverrides.global = null;
    final store = MemoryStore();
    final host = LocalRaceHost.authenticated(
      SeatTickets((id) async => id),
      outbox: RaceOutbox(store),
    );
    await host.start(manual: true);
    addTearDown(host.stop);
    final phones = [Phone(host.port, 'a'), Phone(host.port, 'b')];
    for (final p in phones) {
      addTearDown(p.session.dispose);
      await p.join();
    }
    await until(() => phones.every((p) => p.session.count == 2));
    for (var i = 0; i < 1501; i++) {
      host.step();
    }
    await until(
      () => phones.every((p) => p.session.stage == BattleStage.loading),
    );
    phones.first.session.dispose();
    await until(() => store.saved.isNotEmpty);
    final race = store.saved.values.single.race;
    expect(race['outcome'], 'void');
    expect('$race', isNot(contains('lumen')));
  });
}
