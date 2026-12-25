import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/domain/quick_message.dart';

import '../server/local_battle.dart';
import '../server/seat_tickets.dart';
import 'support/online.dart';

void main() {
  late LocalRaceHost host;
  final phones = <Phone>[];
  setUp(() async {
    HttpOverrides.global = null;
    host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
    await host.start(manual: true);
  });
  tearDown(() async {
    for (final p in phones) {
      p.session.dispose();
    }
    phones.clear();
    await host.stop();
  });

  Future<Phone> arrive(String pilot, [String invite = '']) async {
    final phone = Phone(host.port, pilot, invite: invite);
    phones.add(phone);
    await phone.join();
    await until(() {
      host.step();
      return phone.session.stage == BattleStage.queued;
    }, pilot);
    return phone;
  }

  /// Long enough for a message to arrive and be passed on.
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 8));
      host.step();
    }
  }

  /// What a phone shows beside each pilot.
  List<QuickMessage?> shown(Phone p) => [
    for (var i = 0; i < p.session.count; i++) p.session.saidBy(i),
  ];

  test(
    'a message reaches the search it was said in, and nobody else',
    () async {
      final alone = await arrive('a');
      expect(alone.session.maySay, isFalse);
      final other = await arrive('b');
      final friend = await arrive('c', 'create');
      final guest = await arrive('d', friend.session.roomCode);
      await until(
        () => alone.session.count == 2 && friend.session.count == 2,
        'both groups',
      );
      expect(phones.map((p) => p.session.maySay), everyElement(isTrue));

      alone.session.say(QuickMessage.ahoy);
      await until(() => shown(other).contains(QuickMessage.ahoy), 'heard');
      await settle();
      expect(shown(other), [QuickMessage.ahoy, null]);
      // Also where it was said, as the proof that it arrived.
      expect(shown(alone), [QuickMessage.ahoy, null]);
      expect([...shown(friend), ...shown(guest)], everyElement(isNull));

      guest.session.say(QuickMessage.luck);
      await until(() => shown(friend).contains(QuickMessage.luck), 'the room');
      expect(shown(friend), [null, QuickMessage.luck]);
      await settle();
      expect(shown(alone), [QuickMessage.ahoy, null]);
    },
  );

  test('a few messages at once, then they need time', () async {
    final a = await arrive('a'), b = await arrive('b');
    await until(() => a.session.count == 2);
    Future<int> heard() async {
      var count = 0;
      for (final m in QuickMessage.values) {
        a.session.say(m);
        await settle();
        if (shown(b).first == m) count++;
      }
      return count;
    }

    expect(await heard(), inInclusiveRange(4, 5));
    for (var i = 0; i < 60 * 8; i++) {
      host.step();
    }
    a.session.say(QuickMessage.again);
    await until(() => shown(b).first == QuickMessage.again, 'after a while');
  });

  test('only known messages are passed on', () async {
    final a = await arrive('a'), b = await arrive('b');
    await until(() => a.session.count == 2);
    for (final text in ['"m":"free text"', '"m":7', '"m":null', '"x":1']) {
      a.line.socket!.add('{"type":"say",$text}');
    }
    await settle();
    expect(shown(b), everyElement(isNull));
    expect(a.session.stage, BattleStage.queued);
    // A newer host may say what this app does not know yet, or name somebody
    // who left.
    b.session
      ..receivePacket({'type': 'said', 'by': 'P1', 'm': 'song'})
      ..receivePacket({'type': 'said', 'by': 'GONE', 'm': 'ahoy'})
      ..receivePacket({'type': 'said', 'by': null, 'm': 'ahoy'});
    expect(shown(b), everyElement(isNull));
    expect(b.session.stage, BattleStage.queued);
  });

  test('an older app hears nothing, and an older host is not asked', () async {
    final a = await arrive('a'), b = await arrive('b');
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final code = (await arrive('c', 'create')).session.roomCode;
    // An app from before quick messages in that room.
    final old = await a.line.open(await a.line.ticket('old'));
    final got = <String>[];
    old.listen((m) => got.add((jsonDecode(m as String) as Map)['type']));
    old.add(jsonEncode({'type': 'ready', 'v': 1, 'resume': 1, 'invite': code}));
    final c = phones.last;
    await until(() {
      host.step();
      return c.session.count == 2;
    }, 'the old app');
    c.session.say(QuickMessage.ahoy);
    await settle();
    expect(got, contains('queued'));
    expect(got, isNot(contains('said')));
    await old.close();

    final session = b.session;
    session.receivePacket({'type': 'hello', 'v': 1, 'lobby': 1});
    expect(session.maySay, isFalse);
  });

  test('not in a race, but after it and into the next search', () async {
    final trial = await Trial.race(2);
    final [a, b] = trial.phones;
    expect(a.session.maySay, isFalse);
    a.line.socket!.add('{"type":"say","m":"ahoy"}');
    await trial.play(30);
    expect(shown(b), everyElement(isNull));
    await trial.finish();
    await until(() {
      trial.host.step();
      return a.session.rematchOpen && b.session.rematchOpen;
    }, 'the results');
    a.session.say(QuickMessage.flown);
    await until(() {
      trial.host.step();
      return shown(b).contains(QuickMessage.flown);
    }, 'after the race');
    expect(b.session.saidBy(a.session.seat), QuickMessage.flown);

    // The host reads the message first and the wish for the next race right
    // after it, so the message arrives before the answer. It is none.
    final next = BattleSession(transport: b.line);
    addTearDown(next.dispose);
    a.session.say(QuickMessage.again);
    final answered = next.continueFrom(b.session).then((kept) {
      expect(kept, isTrue);
      return next.stage;
    });
    await until(() {
      trial.host.step();
      return next.stage == BattleStage.queued;
    }, 'the next search');
    expect(await answered, BattleStage.queued);
    await until(() {
      trial.host.step();
      return a.session.rematchOpen == false;
    }, 'alone at the results');
    expect(a.session.maySay, isFalse);

    // The other one follows, and both can talk there.
    final last = BattleSession(transport: a.line);
    addTearDown(last.dispose);
    final follows = last.continueFrom(a.session);
    await until(() {
      trial.host.step();
      return last.count == 2 && next.count == 2;
    }, 'both search');
    expect(await follows, isTrue);
    expect(last.maySay, isTrue);
    next.say(QuickMessage.ahoy);
    await until(() {
      trial.host.step();
      return [last.saidBy(0), last.saidBy(1)].contains(QuickMessage.ahoy);
    }, 'in the next search');
  });

  test('after a rematch too', () async {
    final trial = await Trial.race(2);
    await trial.finish();
    await until(() {
      trial.host.step();
      return trial.phones.every((p) => p.session.rematchOpen);
    }, 'the results');
    for (final p in trial.phones) {
      p.session.voteRematch(true);
    }
    await until(() {
      trial.host.step();
      return trial.phones.every((p) => p.session.rematchStarted);
    }, 'the rematch');
    for (final p in trial.phones) {
      final last = p.session;
      p
        ..session = (BattleSession(transport: p.line)..enterRematch(last))
        ..load();
      last.dispose();
    }
    expect(trial.phones.first.session.maySay, isFalse);
    trial.log.clear();
    await trial.finish();
    await until(() {
      trial.host.step();
      return trial.phones.every((p) => p.session.maySay);
    }, 'the results of the rematch');
  });
}
