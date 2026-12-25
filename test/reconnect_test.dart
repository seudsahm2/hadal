@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';

import '../server/local_battle.dart';
import 'support/online.dart';

/// Every phone finished with the same places, times and world as the host.
void agreed(Trial trial) {
  final first = trial.phones.first.session;
  for (final p in trial.phones) {
    expect(p.session.error, isEmpty, reason: trial.state);
    expect(p.session.stage, BattleStage.finished);
    expect(p.session.order, first.order);
    expect(p.session.times, first.times);
    expect(p.session.agreement.summary(), {'differ': 0});
  }
}

void main() {
  for (final size in [2, 6]) {
    test(
      '$size pilots: a lost connection comes back to the same race',
      () async {
        final trial = await Trial.race(size);
        final me = trial.phones.first, session = me.session;
        session.knife = true;
        await me.line.drop();
        await until(() => session.reconnecting, 'loss noticed');
        expect(session.steer, 0);
        expect(session.knife, isFalse);
        // Fourteen seconds, longer than any outage measured on the phone.
        await trial.play(14 * 60);
        expect(session.stage, BattleStage.racing);
        me.line.down = false;
        await until(() => !session.reconnecting, 'reconnected');
        expect(session.recoveries, 1);
        expect(me.line.keys, hasLength(1));
        await trial.finish();
        agreed(trial);
        expect(trial.logged('departed'), isFalse);
      },
    );
  }

  test('a reply that gets lost does not lock the pilot out', () async {
    final trial = await Trial.race(2);
    final me = trial.phones.first;
    me.line.lostReplies = 2;
    await me.line.socket!.close(WebSocketStatus.goingAway);
    await until(() => me.session.reconnecting);
    await until(() => !me.session.reconnecting, 'third attempt');
    expect(me.line.attempts, 3);
    expect(me.line.keys, hasLength(1));
    await trial.play(300);
    // The two connections nobody uses must not take the seat back.
    expect(me.session.reconnecting, isFalse);
    expect(me.session.recoveries, 1);
    await trial.finish();
    agreed(trial);
  });

  test('the host does not have to notice the loss first', () async {
    final trial = await Trial.race(2);
    final me = trial.phones.first;
    final old = me.line.socket!;
    // The phone hears nothing for 1.5 seconds. The old connection stays open
    // on the host, as when a phone changes from Wi-Fi to mobile data.
    await until(() => me.session.recoveries == 1, 'silence noticed');
    expect(me.line.socket, isNot(same(old)));
    await trial.finish();
    agreed(trial);
    expect(trial.logged('departed'), isFalse);
  });

  test('the seat is held for exactly fifteen seconds', () async {
    final trial = await Trial.race(3);
    final [me, other, third] = trial.phones;
    await me.line.drop();
    await until(() => trial.logged('detached'), 'host noticed');
    trial.steps(LocalRaceHost.holdSeconds * 60 - 1);
    expect(trial.logged('departed'), isFalse);
    trial.steps(1);
    expect(trial.log.last, contains('forfeit=false'));
    me.line.down = false;
    await until(() => me.session.stage == BattleStage.failed);
    expect(me.session.error, contains('over for you'));
    final tries = me.line.attempts;
    trial.phones.remove(me);
    addTearDown(me.session.dispose);
    await trial.finish();
    expect(me.line.attempts, tries, reason: 'no attempts after the answer');
    for (final p in [other, third]) {
      expect(p.session.stage, BattleStage.finished);
      expect(p.session.times[me.session.seat], isNull);
      expect(p.session.times[p.session.seat], isNotNull);
      expect(p.session.order.last, me.session.seat);
    }
  });

  test('a pilot who was away sees who left meanwhile', () async {
    final trial = await Trial.race(3);
    final [me, leaver, other] = trial.phones;
    await me.line.drop();
    await until(() => trial.logged('detached'));
    await trial.play(60);
    // In the middle of a packet, not on its edge.
    trial.steps(1);
    final seat = leaver.session.seat;
    leaver.session.forfeit();
    trial.phones.remove(leaver);
    await until(() => trial.logged('forfeit=true'));
    trial.steps(2);
    await trial.play(300);
    me.line.down = false;
    await until(() => !me.session.reconnecting);
    await trial.finish();
    agreed(trial);
    expect(me.session.forfeits, {seat});
    expect(me.session.forfeits, other.session.forfeits);
  });

  test('a race that ends meanwhile still gives its result', () async {
    final trial = await Trial.race(2);
    final [me, other] = trial.phones;
    while (other.sim!.racers.any((r) => !r.finished) &&
        !other.sim!.racers.every(
          (r) => r.y > other.sim!.track.finishY - 2500 || r.finished,
        )) {
      await trial.play(6);
    }
    await me.line.drop();
    await until(() => me.session.reconnecting);
    while (other.session.stage != BattleStage.finished) {
      await trial.play(6);
    }
    expect(me.session.stage, BattleStage.racing);
    me.line.down = false;
    await until(() {
      me.paint();
      return me.session.stage == BattleStage.finished;
    }, 'result');
    agreed(trial);
    // Both can still agree on a rematch.
    trial.steps(1);
    await until(() => me.session.rematchOpen && other.session.rematchOpen);
  });

  test('a race that ends before the host hears of the loss', () async {
    final trial = await Trial.race(2);
    final [me, other] = trial.phones;
    final lost = me.line.drop();
    // The host runs on without a moment to read its connections.
    while (!trial.logged('end=finish')) {
      trial.steps(60);
    }
    await lost;
    await until(() => me.session.reconnecting);
    trial.steps(LocalRaceHost.holdSeconds * 60 - 120);
    me.line.down = false;
    for (final p in [me, other]) {
      await until(() {
        p.paint();
        return p.session.stage == BattleStage.finished;
      }, 'result');
    }
    agreed(trial);
    trial.steps(1);
    await until(() => me.session.rematchOpen && other.session.rematchOpen);
  });

  test('a finished seat is not kept for longer than needed', () async {
    final trial = await Trial.race(2);
    final line = trial.phones.first.line;
    await line.drop();
    line.down = false;
    await until(() => trial.phones.first.session.recoveries == 1);
    await trial.finish();
    trial.steps(LocalRaceHost.holdSeconds * 60 + 1);
    await expectLater(
      BattleTransport(trial.host.port).resume(line.keys.single),
      throwsA(
        isA<WebSocketException>().having((e) => e.httpStatusCode, 'code', 410),
      ),
    );
    // The connection itself stays for the rematch.
    await until(() => trial.phones.first.session.rematchHere.isNotEmpty);
    expect(trial.phones.first.session.rematchOpen, isTrue);
  });

  test('a loss while the course loads does not cancel the race', () async {
    final trial = await Trial.open(2);
    final [me, other] = trial.phones;
    await me.line.drop();
    await until(() => me.session.reconnecting);
    // Done loading while the connection is gone.
    me.load();
    other.load();
    trial.steps(120);
    me.line.down = false;
    await until(() => !me.session.reconnecting);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await trial.play(60);
    expect(me.session.stage, BattleStage.racing);
    expect(other.session.stage, BattleStage.racing);
    await trial.finish();
    agreed(trial);
  });

  test(
    'a pilot who never comes back does not block the loading grid',
    () async {
      final trial = await Trial.open(2);
      final [me, other] = trial.phones;
      other.load();
      await me.line.drop();
      await until(() => trial.logged('detached'));
      trial.steps(LocalRaceHost.holdSeconds * 60);
      // Nobody is left to race, so the other one searches on.
      await until(() => other.session.stage == BattleStage.queued);
      expect(other.session.count, 1);
    },
  );

  test('a closed app returns to its race from the start menu', () async {
    final trial = await Trial.race(2);
    final [me, other] = trial.phones;
    await trial.play(900);
    final seat = me.session.seat, seed = me.session.seed;
    await me.killed();
    await until(() => trial.logged('detached'));
    await trial.play(300);
    // The race does not wait while the app connects and says who it is.
    final joining = me.join();
    while (const {
      BattleStage.connecting,
      BattleStage.queued,
    }.contains(me.session.stage)) {
      await trial.play(6);
    }
    await joining;
    expect(me.session.error, isEmpty);
    await until(() => me.session.stage == BattleStage.loading, 'assignment');
    expect(me.session.returning, isTrue);
    expect(me.session.seat, seat);
    expect(me.session.seed, seed);
    // Loading takes a while on a phone, and may lose the connection too.
    await trial.play(120);
    expect(me.session.received, 0);
    await me.line.drop();
    await until(() => me.session.reconnecting);
    await trial.play(60);
    me.line.down = false;
    await until(() => !me.session.reconnecting);
    await trial.play(60);
    expect(me.session.stage, BattleStage.loading);
    me.load();
    await until(() => me.session.stage == BattleStage.racing, 'back in');
    await until(() {
      me.paint(1 / 60);
      return me.session.received - me.sim!.ticks <= 12;
    }, 'caught up');
    expect(me.session.returning, isFalse);
    // The controls work again.
    me.session.steer = .5;
    await Future<void>.delayed(const Duration(milliseconds: 80));
    trial.steps(6);
    var seen = 0.0;
    await until(() {
      me.paint(1 / 60);
      return (seen = me.sim!.racers[seat].steer) == .5;
    }, 'steering, last $seen');
    await trial.finish();
    agreed(trial);
    expect(other.session.recoveries, 0);
  });

  test('a race that ends while the app loads again gives its result', () async {
    final trial = await Trial.race(2);
    final [me, other] = trial.phones;
    await me.killed();
    await until(() => trial.logged('detached'));
    await me.join();
    await until(() => me.session.returning);
    while (other.session.stage != BattleStage.finished) {
      await trial.play(12);
    }
    me.load();
    await until(() {
      me.paint();
      return me.session.stage == BattleStage.finished;
    }, 'result');
    agreed(trial);
  });

  test('a restarted app that is too late joins no other race', () async {
    final trial = await Trial.race(3);
    final me = trial.phones.removeAt(0);
    await me.killed();
    await until(() => trial.logged('detached'));
    Future<BattleSession> back() async {
      final session = BattleSession(transport: me.line, returnOnly: true);
      addTearDown(session.dispose);
      await session.join(me.pilot);
      await until(() => session.stage != BattleStage.connecting);
      return session;
    }

    final inTime = await back();
    expect(inTime.stage, BattleStage.loading);
    expect(inTime.returning, isTrue);
    inTime.setActivity(focused: false, hidden: true);
    await me.line.drop();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    trial.steps(LocalRaceHost.holdSeconds * 60);
    expect(trial.logged('departed'), isTrue);
    me.line.down = false;
    final late = await back();
    expect(late.stage, BattleStage.failed);
    expect(late.error, contains('while you were away'));
    // The next search is an ordinary one.
    final next = BattleSession(transport: me.line);
    addTearDown(next.dispose);
    await next.join(me.pilot);
    await until(() => next.stage == BattleStage.queued);
    expect(next.count, 1);
  });

  test(
    'two phones of one pilot do not take the seat from each other',
    () async {
      final trial = await Trial.race(2);
      final me = trial.phones.first;
      await me.line.drop();
      await until(() => me.session.reconnecting);
      // Another phone joins during the outage and gets the race.
      final tablet = Phone(trial.host.port, me.pilot);
      addTearDown(tablet.session.dispose);
      await tablet.join();
      await until(() => tablet.session.stage == BattleStage.loading);
      // The first one was faster to come back than the other to load.
      me.line.down = false;
      await until(() => !me.session.reconnecting);
      await until(() => tablet.session.stage == BattleStage.failed);
      expect(tablet.session.error, contains('another phone'));
      await trial.finish();
      agreed(trial);
    },
  );

  test('a new connection does not stretch the fifteen seconds', () async {
    final trial = await Trial.race(3);
    final me = trial.phones.removeAt(0);
    await me.killed();
    await until(() => trial.logged('detached'));
    trial.steps(600);
    final ticket = await BattleTransport(trial.host.port).ticket(me.pilot);
    final idle = await BattleTransport(trial.host.port).open(ticket);
    idle.listen((_) {});
    await idle.close();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    trial.steps(300);
    expect(trial.logged('departed'), isTrue);
  });

  test('leaving arrives although the race is still streaming in', () async {
    final trial = await Trial.race(6);
    for (var gone = 1; gone <= 4; gone++) {
      final leaver = trial.phones.removeLast();
      trial.steps(9);
      leaver.session.forfeit();
      // The host has not read it yet and keeps sending.
      trial.steps(30);
      await until(
        () => trial.log.where((l) => l.contains('forfeit=true')).length == gone,
        'forfeit $gone',
      );
      await trial.play(30);
    }
    expect(trial.logged('detached'), isFalse);
    await trial.finish();
    agreed(trial);
  });

  test('leaving without a connection is final', () async {
    final trial = await Trial.race(3);
    final me = trial.phones.removeAt(0);
    await me.line.drop();
    await until(() => me.session.reconnecting);
    me.session.forfeit();
    final next = Phone(trial.host.port, me.pilot);
    addTearDown(next.session.dispose);
    await next.join();
    await until(() => next.session.stage == BattleStage.queued);
    expect(next.session.returning, isFalse);
    expect(trial.logged('forfeit=true'), isTrue);
    await trial.finish();
    agreed(trial);
    expect(next.session.stage, BattleStage.queued);
  });

  test('leaving while loading without a connection is final too', () async {
    final trial = await Trial.open(2);
    final [me, other] = trial.phones;
    await me.line.drop();
    await until(() => me.session.reconnecting);
    me.session.dispose();
    final next = Phone(trial.host.port, me.pilot);
    addTearDown(next.session.dispose);
    await next.join();
    // Both look for a race again, and may well meet.
    await until(() => next.session.count == 2);
    await until(() => other.session.count == 2);
    expect(next.session.stage, BattleStage.queued);
    expect(other.session.stage, BattleStage.queued);
  });

  test('the newest phone of a pilot takes over, the old one is told', () async {
    final trial = await Trial.race(2);
    final me = trial.phones.first;
    final tablet = Phone(trial.host.port, me.pilot);
    trial.phones[0] = tablet;
    addTearDown(me.session.dispose);
    await tablet.join();
    await until(() => me.session.stage == BattleStage.failed);
    expect(me.session.error, contains('another phone'));
    await until(() => tablet.session.stage == BattleStage.loading);
    tablet.load();
    await until(() => tablet.session.stage == BattleStage.racing);
    await trial.finish();
    agreed(trial);
  });

  test('a hidden app stops streaming, then catches up without noise', () async {
    final trial = await Trial.race(2);
    final me = trial.phones.first;
    me.session.setActivity(focused: false, hidden: true);
    me.line.down = true;
    // The clock of the race runs much faster here than the phone's.
    for (var i = 0; i < 33; i++) {
      await trial.play(6);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(me.session.reconnecting, isTrue);
    expect(me.line.attempts, 0, reason: 'nobody is watching');
    await until(() => trial.logged('detached'));
    // The game does not paint while it is hidden.
    final world = me.sim;
    me.sim = null;
    await trial.play(600);
    me.sim = world;
    final heard = me.effects;
    me.line.down = false;
    me.session.setActivity(focused: true, hidden: false);
    await until(() => !me.session.reconnecting);
    await until(() {
      me.paint(1 / 60);
      return me.session.received - me.sim!.ticks <= 12;
    }, 'caught up');
    expect(me.effects - heard, lessThanOrEqualTo(60));
    await trial.finish();
    agreed(trial);
  });

  test('strangers and wrong keys get nothing', () async {
    final trial = await Trial.race(2);
    final me = trial.phones.first;
    await expectLater(
      BattleTransport(trial.host.port).resume('wrong'),
      throwsA(
        isA<WebSocketException>().having((e) => e.httpStatusCode, 'code', 410),
      ),
    );
    // The right key alone does not disturb the race.
    await me.line.drop();
    me.line.down = false;
    await until(() => me.session.recoveries == 1);
    final idle = await BattleTransport(
      trial.host.port,
    ).resume(me.line.keys.single);
    final invalid = await BattleTransport(
      trial.host.port,
    ).resume(me.line.keys.single);
    invalid.add('{"type":"back","after":999999}');
    await invalid.drain<void>();
    expect(invalid.closeCode, 4004);
    await trial.play(60);
    expect(me.session.recoveries, 1);
    expect(me.session.reconnecting, isFalse);
    await idle.close();
    await trial.finish();
    agreed(trial);
  });
}
