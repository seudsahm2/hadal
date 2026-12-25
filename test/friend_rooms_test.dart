import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';

import '../server/friend_rooms.dart';
import '../server/local_battle.dart';
import '../server/seat_tickets.dart';
import 'support/online.dart';

/// Friends on real connections to a host on this computer.
class Friends {
  Friends._(this.host);
  final LocalRaceHost host;
  final phones = <Phone>[];
  late final String code;

  static Future<Friends> meet(int size) async {
    HttpOverrides.global = null;
    final host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
    await host.start(manual: true);
    final all = Friends._(host);
    addTearDown(() async {
      for (final p in all.phones) {
        p.session.dispose();
      }
      await host.stop();
    });
    final first = await all.arrive('create');
    all.code = first.session.roomCode;
    for (var i = 1; i < size; i++) {
      await all.arrive();
    }
    await all.see(() => all.phones.every((p) => p.session.count == size));
    return all;
  }

  /// Another phone enters. Waits for the answer, whatever it is.
  Future<Phone> arrive([String? invite, int? port]) async {
    final phone = Phone(
      port ?? host.port,
      'pilot-${phones.length}',
      invite: invite ?? code,
    );
    phones.add(phone);
    await phone.join();
    await see(() => phone.session.stage != BattleStage.connecting);
    return phone;
  }

  /// Time goes on at the host until something is true.
  Future<void> see(bool Function() done, [String what = '']) => until(() {
    host.step();
    return done();
  }, what);

  void seconds(int count) {
    for (var i = 0; i < count * 60; i++) {
      host.step();
    }
  }

  Future<void> ready(Iterable<Phone> phones) async {
    for (final p in phones) {
      p.session.setReady(true);
    }
    await see(() => phones.every((p) => p.session.ready), 'ready');
  }

  /// Long enough for a message to arrive and be answered.
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 8));
      host.step();
    }
  }
}

void main() {
  test('three laps are raced, agreed on and raced again', () async {
    final all = await Friends.meet(2);
    final [host, friend] = all.phones;
    expect([host.session.host, friend.session.host], [true, false]);
    expect(friend.session.laps, 1);
    await all.ready([friend]);
    host.session.chooseLaps(3);
    await all.see(() => friend.session.laps == 3);
    // Agreed to one lap, not to three.
    expect(friend.session.ready, isFalse);
    host.session.startNow();
    await all.settle();
    expect(host.session.stage, BattleStage.queued);

    await all.ready([friend]);
    expect(host.session.mayStart, isTrue);
    host.session.startNow();
    await all.see(
      () => all.phones.every((p) => p.session.stage == BattleStage.loading),
      'the race',
    );
    for (final p in all.phones) {
      expect(p.session.laps, 3);
      p.load();
      expect(p.sim!.track.laps, 3);
    }
    await until(
      () {
        for (var i = 0; i < 6; i++) {
          // No further than the phones can follow.
          if ((all.host.raceTicks.firstOrNull ?? 0) - friend.sim!.ticks < 40) {
            all.host.step();
          }
        }
        for (final p in all.phones) {
          p.paint();
        }
        return all.phones.every((p) => p.session.stage == BattleStage.finished);
      },
      'the finish',
      const Duration(seconds: 60),
    );
    for (final p in all.phones) {
      expect(p.session.times, everyElement(greaterThan(110)));
      expect(p.session.agreement.differed, 0);
      expect(p.session.lapText, '3 laps');
    }
    for (final p in all.phones) {
      await all.see(() => p.session.rematchOpen);
      p.session.voteRematch(true);
    }
    await all.see(() => all.phones.every((p) => p.session.rematchStarted));
    final next = BattleSession()..enterRematch(host.session);
    addTearDown(next.dispose);
    expect(next.laps, 3);
  });

  test('only the host changes the race, and a duel is for two', () async {
    final all = await Friends.meet(2);
    final [host, friend] = all.phones;
    friend.session
      ..chooseLaps(2)
      ..chooseDuel(true);
    await all.settle();
    expect([host.session.laps, host.session.duel], [1, false]);

    host.session.chooseDuel(true);
    await all.see(() => friend.session.duel);
    final third = await all.arrive();
    expect(third.session.error, 'This room is full.');
    host.session.chooseDuel(false);
    await all.see(() => !friend.session.duel);
    await all.arrive();
    await all.see(() => host.session.count == 3);
    host.session.chooseDuel(true);
    await all.settle();
    expect(host.session.duel, isFalse);
    final lost = await all.arrive('AAAAAA');
    expect(lost.session.error, contains('Room not found'));
  });

  test('a code works on while the host is away to send it', () async {
    final all = await Friends.meet(1);
    final host = all.phones.first;
    await host.line.drop();
    await until(() => host.session.reconnecting);
    all.seconds(120);
    final friend = await all.arrive();
    expect(friend.session.stage, BattleStage.queued);
    await all.see(() => friend.session.count == 2);
    expect(friend.session.awaySeats, {0});
    // Someone who is here has to be able to go on.
    expect(friend.session.host, isTrue);
    friend.session.startNow();
    await all.settle();
    expect(friend.session.stage, BattleStage.queued, reason: 'alone');

    host.line.down = false;
    await all.see(() => !host.session.reconnecting, 'back in the room');
    expect(host.session.stage, BattleStage.queued);
    expect(host.line.keys, hasLength(1));
    await all.see(() => friend.session.awaySeats.isEmpty);
    expect([host.session.host, friend.session.host], [true, false]);
    await all.ready([friend]);
    host.session.startNow();
    await all.see(() => friend.session.stage == BattleStage.loading);
  });

  test('a room nobody returns to closes', () async {
    final all = await Friends.meet(1);
    final host = all.phones.first;
    await host.line.drop();
    await until(() => host.session.reconnecting);
    // The host notices, and then counts.
    await all.settle();
    all.seconds(FriendRooms.holdSeconds);
    host.line.down = false;
    await until(() => host.session.stage == BattleStage.failed);
    expect(host.session.error, contains('room is closed'));
    final friend = await all.arrive();
    expect(friend.session.error, contains('Room not found'));
  });

  test('a short outage stops the start, a long one does not', () async {
    final all = await Friends.meet(3);
    final [host, friend, gone] = all.phones;
    await all.ready([friend, gone]);
    await gone.line.drop();
    await all.see(() => host.session.awaySeats.isNotEmpty);
    expect(host.session.mayStart, isFalse);
    host.session.startNow();
    await all.settle();
    expect(host.session.stage, BattleStage.queued);
    // Back in time, and still ready.
    gone.line.down = false;
    await all.see(() => host.session.mayStart);

    await gone.line.drop();
    await all.see(() => host.session.awaySeats.isNotEmpty);
    all.seconds(FriendRooms.blinkSeconds + 1);
    await all.see(() => host.session.mayStart);
    host.session.startNow();
    await all.see(() => host.session.stage == BattleStage.loading);
    expect(host.session.count, 2);
    gone.line.down = false;
    await until(() => gone.session.stage == BattleStage.failed);
    expect(gone.session.error, contains('started without you'));
  });

  test('the race begins just as a friend loses the connection', () async {
    final all = await Friends.meet(1);
    final host = all.phones.first;
    final relay = await Relay.to(all.host.port);
    final friend = await all.arrive(null, relay.port);
    await all.ready([friend]);
    await all.see(() => host.session.mayStart);
    friend.line.down = true;
    relay.cut();
    await until(() => friend.session.reconnecting);
    // The host of the race knows nothing of it.
    host.session.startNow();
    await all.see(() => host.session.stage == BattleStage.loading);
    friend.line.down = false;
    await all.see(() => friend.session.stage == BattleStage.loading);
    expect(friend.session.reconnecting, isFalse);
    for (final p in all.phones) {
      p.load();
    }
    await all.see(
      () => all.phones.every((p) => p.session.stage == BattleStage.racing),
      'both race',
    );
  });

  test('nobody is ready behind another app', () async {
    final all = await Friends.meet(2);
    final [host, friend] = all.phones;
    await all.ready([friend]);
    friend.session.setActivity(focused: false, hidden: true);
    await all.see(() => host.session.readySeats.isEmpty);
    friend.session.setActivity(focused: true, hidden: false);
    await all.see(() => friend.session.ready, 'ready again');
    friend.session.setActivity(focused: false, hidden: true);
    await all.see(() => host.session.readySeats.isEmpty);
    host.session.chooseLaps(2);
    await all.see(() => friend.session.laps == 2);
    friend.session.setActivity(focused: true, hidden: false);
    await all.settle();
    expect(friend.session.ready, isFalse, reason: 'never saw the two laps');
  });

  test('a closed app gets its place back with the code', () async {
    final all = await Friends.meet(2);
    final [host, friend] = all.phones;
    await host.killed(invite: all.code);
    await all.see(() => friend.session.host);
    await host.join();
    await all.see(() => host.session.stage == BattleStage.queued);
    expect(host.session.count, 2);
    expect(host.session.host, isTrue);
  });

  test('leaving frees the place, and the next pilot is the host', () async {
    final all = await Friends.meet(3);
    final [host, friend, third] = all.phones;
    host.session.dispose();
    await all.see(() => friend.session.count == 2 && third.session.count == 2);
    expect(friend.session.host, isTrue);
    expect(friend.session.awaySeats, isEmpty);
    await all.ready([third]);
    friend.session.startNow();
    await all.see(() => third.session.stage == BattleStage.loading);
  });
}
