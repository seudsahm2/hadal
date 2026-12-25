import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';

import '../server/local_battle.dart';
import '../server/race_store.dart';
import '../server/seat_tickets.dart';
import 'race_store_test.dart' show MemoryStore;
import 'support/online.dart';

void main() {
  setUp(() => HttpOverrides.global = null);

  Future<LocalRaceHost> open({
    Future<int> Function(String)? finished,
    Records? records,
    bool saves = true,
  }) async {
    final host = LocalRaceHost.authenticated(
      SeatTickets((id) async => id),
      outbox: saves ? RaceOutbox(MemoryStore()) : null,
      records:
          records ?? (finished == null ? null : Records(finished: finished)),
    );
    await host.start(manual: true);
    addTearDown(host.stop);
    return host;
  }

  Future<BattleSession> search(
    LocalRaceHost host,
    String pilot, {
    bool ranked = true,
    bool answer = true,
  }) async {
    final p = Phone(host.port, pilot, ranked: ranked);
    addTearDown(p.session.dispose);
    await p.join();
    if (answer) {
      await until(() => p.session.stage != BattleStage.connecting, pilot);
    }
    return p.session;
  }

  void steps(LocalRaceHost host, int count) {
    for (var i = 0; i < count; i++) {
      host.step();
    }
  }

  test('a ranked race is saved as one, and its rematch is not', () async {
    final store = MemoryStore();
    final trial = await Trial.open(2, store: store, ranked: true);
    final [a, b] = trial.phones;
    for (final p in trial.phones) {
      expect(p.session.ranked, isTrue);
      p.load();
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await trial.finish();
    expect(store.saved.values.single.race['mode'], 'ranked');

    trial.steps(1);
    await until(() => a.session.rematchOpen && b.session.rematchOpen);
    a.session.voteRematch(true);
    b.session.voteRematch(true);
    await until(() {
      trial.steps(1);
      return a.session.rematchStarted;
    }, 'rematch');
    final next = BattleSession(port: trial.host.port);
    addTearDown(next.dispose);
    next.enterRematch(a.session);
    expect(next.stage, BattleStage.loading);
    expect(next.ranked, isFalse);
  });

  test('ranked and quick pilots never meet', () async {
    final host = await open(finished: (_) async => rankedAfter);
    final quick = await search(host, 'q', ranked: false);
    final first = await search(host, 'r1');
    steps(host, 2000);
    expect([quick.count, first.count], [1, 1]);
    expect([quick.ranked, first.ranked], [false, true]);
    final second = await search(host, 'r2');
    steps(host, 1501);
    await until(
      () => [first, second].every((s) => s.stage == BattleStage.loading),
    );
    expect(first.names, hasLength(2));
    expect(quick.stage, BattleStage.queued);
    expect(host.raceTicks, hasLength(1));
  });

  test('a cancelled ranked search frees the place', () async {
    final host = await open(finished: (_) async => rankedAfter);
    final stays = await search(host, 'a');
    final leaves = await search(host, 'b');
    await until(() => stays.count == 2);
    leaves.dispose();
    await until(() => stays.count == 1);
    steps(host, 1600);
    expect(host.raceTicks, isEmpty);
  });

  test('Ranked opens after three saved Quick Battles', () async {
    final asked = <String>[];
    var done = 0;
    final host = await open(
      finished: (pilot) async {
        asked.add(pilot);
        return done;
      },
    );
    for (final (races, text) in [
      (0, 'Finish 3 more Quick Battles to open Ranked'),
      (2, 'Finish 1 more Quick Battle to open Ranked'),
    ]) {
      done = races;
      final refused = await search(host, 'new');
      expect(refused.stage, BattleStage.failed);
      expect(refused.error, text);
      // Quick Battle is never closed.
      final quick = await search(host, 'new', ranked: false);
      expect(quick.stage, BattleStage.queued);
      quick.dispose();
    }
    done = 3;
    for (var i = 0; i < 2; i++) {
      final s = await search(host, 'new');
      expect(s.ranked, isTrue);
      s.dispose();
    }
    // Once open it stays open, without another question.
    expect(asked, ['new', 'new', 'new']);
  });

  test('without the database Ranked is closed, not free', () async {
    for (final host in [
      await open(),
      await open(finished: (_) async => rankedAfter, saves: false),
      await open(finished: (_) => throw const SocketException('down')),
    ]) {
      final s = await search(host, 'a');
      expect(s.stage, BattleStage.failed);
      expect(s.error, contains('Ranked is not available'));
    }
  });

  test('a pilot who left during the check takes no place', () async {
    final answers = <Completer<int>>[];
    final host = await open(
      finished: (_) => (answers..add(Completer())).last.future,
    );
    final gone = await search(host, 'a', answer: false);
    await until(() => answers.length == 1);
    gone.dispose();
    // The same pilot comes back on another connection for a Quick Battle.
    final back = await search(host, 'a', ranked: false);
    answers.single.complete(rankedAfter);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(back.ranked, isFalse);
    final other = await search(host, 'b', answer: false);
    await until(() => answers.length == 2);
    answers.last.complete(rankedAfter);
    await until(() => other.stage == BattleStage.queued);
    expect(other.count, 1, reason: 'nobody else is in the ranked search');
    steps(host, 1600);
    expect(host.raceTicks, isEmpty);
  });

  test('a pilot left alone on a ranked grid searches on in Ranked', () async {
    final trial = await Trial.open(2, store: MemoryStore(), ranked: true);
    final [leaver, other] = trial.phones;
    final quick = Phone(trial.host.port, 'q');
    addTearDown(quick.session.dispose);
    await quick.join();
    await until(() => quick.session.stage == BattleStage.queued);
    leaver.session.forfeit();
    await until(() => other.session.stage == BattleStage.queued);
    expect(other.session.ranked, isTrue);
    expect([other.session.count, quick.session.count], [1, 1]);
  });

  test(
    'rivals of equal rating race first, the others once it is time',
    () async {
      final records = Records(ratings: {'strong': 1420, 'even': 1050});
      final host = await open(records: records);
      final fresh = await search(host, 'fresh');
      final strong = await search(host, 'strong');
      await until(() => fresh.count == 2 && strong.count == 2);
      // 420 points apart, so not before a minute.
      for (final s in [fresh, strong]) {
        expect(s.startsIn, inInclusiveRange(59, 60));
      }
      steps(host, 1800);
      expect(host.raceTicks, isEmpty);
      final even = await search(host, 'even');
      await until(() => fresh.count == 3 && even.startsIn != null);
      steps(host, 2);
      await until(() => even.stage == BattleStage.loading);
      expect(fresh.stage, BattleStage.loading);
      expect(strong.stage, BattleStage.queued);
      await until(() => strong.count == 1);
      expect(strong.startsIn, isNull);

      // Without an answer from the database the last rating still counts.
      even.dispose();
      records.down = true;
      final again = await search(host, 'fresh');
      await until(() => again.count == 2);
      expect(again.startsIn, inInclusiveRange(25, 30));
      steps(host, 1799);
      await until(() => again.stage == BattleStage.loading);
      expect(strong.stage, BattleStage.loading);
    },
  );

  test('quick pilots race anybody', () async {
    final host = await open(records: Records(ratings: {'a': 1000, 'b': 1900}));
    final a = await search(host, 'a', ranked: false);
    final b = await search(host, 'b', ranked: false);
    await until(() => a.count == 2 && b.count == 2);
    expect(a.startsIn, inInclusiveRange(24, 25));
    steps(host, 1501);
    await until(() => a.stage == BattleStage.loading);
  });

  test(
    'the store finds the rating, or the one everybody starts with',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      Uri? asked;
      var rows = '[{"rating":1127.5}]';
      server.listen((req) {
        asked = req.uri;
        req.response
          ..write(rows)
          ..close();
      });
      await HttpOverrides.runWithHttpOverrides(() async {
        final store = SupabaseRaceStore(
          Uri.parse('https://example.supabase.co'),
          'sb_secret_x',
        );
        expect(await store.rating('pilot'), 1127.5);
        rows = '[]';
        expect(await store.rating('pilot'), startRating);
      }, _Here(server.port));
      expect(asked!.path, '/rest/v1/pilot_ratings');
      expect(asked!.queryParameters, {
        'select': 'rating',
        'pilot_id': 'eq.pilot',
      });
    },
  );

  test('the store counts only finished Quick Battles of this pilot', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final asked = <HttpRequest>[];
    var status = 200;
    server.listen((req) {
      asked.add(req);
      req.response
        ..statusCode = status
        ..write('[{"race_id":"1"},{"race_id":"2"}]')
        ..close();
    });
    await HttpOverrides.runWithHttpOverrides(() async {
      final store = SupabaseRaceStore(
        Uri.parse('https://example.supabase.co'),
        'sb_secret_x',
      );
      expect(await store.finishedRaces('pilot'), 2);
      status = 503;
      await expectLater(store.finishedRaces('pilot'), throwsException);
    }, _Here(server.port));
    final req = asked.first;
    expect(req.method, 'GET');
    expect(req.uri.path, '/rest/v1/race_seats');
    expect(req.uri.queryParameters, {
      'select': 'race_id,races!inner(mode)',
      'pilot_id': 'eq.pilot',
      'status': 'eq.finished',
      'races.mode': 'eq.quick',
      'limit': '3',
    });
    expect(req.headers.value('apikey'), 'sb_secret_x');
  });
}

/// Every connection ends at a server on this computer.
class _Here extends HttpOverrides {
  _Here(this.port);
  final int port;
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (_, _, _) =>
            Socket.startConnect(InternetAddress.loopbackIPv4, port);
}
