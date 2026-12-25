import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';

import '../server/battle_room.dart';
import '../server/local_battle.dart';
import '../server/race_store.dart';
import 'race_store_test.dart' show MemoryStore;

/// Two joined ends in memory. No network.
class Wire implements WebSocket {
  Wire._();
  static (Wire, Wire) pair() {
    final a = Wire._(), b = Wire._();
    a._far = b;
    b._far = a;
    return (a, b);
  }

  late final Wire _far;
  final _inbox = StreamController<dynamic>(sync: true);

  /// An answer sent while a message is still being read arrives after it, as
  /// on a real connection.
  final _waiting = <dynamic>[];
  bool _delivering = false;
  void _deliver(dynamic data) {
    _waiting.add(data);
    if (_delivering) return;
    _delivering = true;
    while (_waiting.isNotEmpty && !_inbox.isClosed) {
      _inbox.add(_waiting.removeAt(0));
    }
    _delivering = false;
  }

  @override
  int readyState = WebSocket.open;
  @override
  int? closeCode;
  @override
  Duration? pingInterval;
  @override
  void add(dynamic data) {
    if (readyState != WebSocket.open) throw StateError('closed');
    if (_far.readyState == WebSocket.open) _far._deliver(data);
  }

  @override
  StreamSubscription<dynamic> listen(
    void Function(dynamic)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => _inbox.stream.listen(onData, onDone: onDone);

  @override
  Future<void> close([int? code, String? reason]) async {
    for (final end in [this, _far]) {
      if (end.readyState != WebSocket.open) continue;
      end
        ..readyState = WebSocket.closed
        ..closeCode = code;
      unawaited(end._inbox.close());
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Direct extends BattleTransport {
  _Direct(this.wire) : super(0);
  final Wire wire;
  @override
  Future<void> wake() async {}
  @override
  Future<String> ticket(
    String session, {
    String version = BattleTransport.build,
    String pilotName = '',
  }) async => 'local';
  @override
  Future<WebSocket> open(String ticket) async => wire;
}

/// Plays like the battle screen does.
class Pilot {
  Pilot(this.name, Wire wire)
    : session = BattleSession(pilotName: name, transport: _Direct(wire)) {
    _follow();
  }
  final String name;
  BattleSession session;
  RaceSim? _sim;

  void _follow() => session.changed = () {
    if (!session.rematchStarted) return;
    final last = session;
    session = BattleSession(pilotName: name);
    _sim = null;
    _follow();
    session.enterRematch(last);
    last.dispose();
  };

  void tick() {
    if (session.stage == BattleStage.loading && _sim == null) {
      _sim = BattleRoom(
        [for (var i = 0; i < session.count; i++) '$i'],
        seed: session.seed,
        fairCombat: session.fairCombat,
      ).sim;
      session.loaded();
    }
    if (_sim case final sim?) session.advance(1 / 60, sim, () {});
  }

  Future<bool> again() async {
    final last = session;
    session = BattleSession(pilotName: name);
    _sim = null;
    _follow();
    final kept = await session.continueFrom(last);
    last.dispose();
    return kept;
  }
}

typedef _Table = ({LocalRaceHost host, List<Pilot> pilots, MemoryStore store});

Future<_Table> _race(int count) async {
  final wires = [for (var i = 0; i < count; i++) Wire.pair()];
  final store = MemoryStore();
  final host = LocalRaceHost.offlineTest(
    peers: [for (final w in wires) w.$1],
    outbox: RaceOutbox(store),
  );
  final pilots = [for (final (i, w) in wires.indexed) Pilot('PILOT$i', w.$2)];
  addTearDown(() async {
    for (final p in pilots) {
      p.session.dispose();
    }
    await host.stop();
  });
  await Future.wait([for (final p in pilots) p.session.join('')]);
  // The greeting is waiting in each connection.
  await pumpEventQueue();
  final table = (host: host, pilots: pilots, store: store);
  _until(table, () => pilots.every((p) => p.session.stage == .finished));
  host.step();
  return table;
}

void _until(_Table t, bool Function() done) {
  for (var i = 0; i < 14000; i++) {
    if (done()) return;
    t.host.step();
    for (final p in t.pilots) {
      p.tick();
    }
  }
  fail(
    'Never happened: ${t.pilots.map((p) => '${p.session.stage} ${p.session.error}')}',
  );
}

void main() {
  test('a rematch starts on the same connections once all agree', () async {
    final t = await _race(2);
    final [a, b] = t.pilots;
    final first = (a.session.raceId, a.session.seed);
    expect(first.$1, isNotEmpty);
    expect(b.session.raceId, first.$1);
    expect(a.session.rematchOpen, isTrue);
    expect(a.session.rematchSeconds, inInclusiveRange(28, 30));

    a.session.voteRematch(true);
    t.host.step();
    expect(b.session.rematchVotes, [a.session.seat]);
    a.session.voteRematch(false);
    t.host.step();
    expect(b.session.rematchVotes, isEmpty);
    b.session.voteRematch(true);
    t.host.step();
    expect(a.session.stage, BattleStage.finished);
    a.session.voteRematch(true);
    t.host.step();

    for (final p in t.pilots) {
      expect(p.session.stage, BattleStage.loading, reason: p.session.error);
      expect(p.session.names.toSet(), {'PILOT0', 'PILOT1'});
      expect(p.session.raceId, isNot(first.$1));
      expect(p.session.seed, isNot(first.$2));
    }
    _until(t, () => t.pilots.every((p) => p.session.stage == .finished));
    await pumpEventQueue();
    expect(t.store.saved.keys, [first.$1, a.session.raceId]);
    // Arranged races never count for public records.
    expect(t.store.saved.values.map((r) => r.race['mode']), [
      'quick',
      'private',
    ]);
    t.host.step();
    expect(a.session.rematchOpen, isTrue, reason: 'and again');
  });

  test('time decides when someone does not answer', () async {
    final t = await _race(3);
    final [a, b, c] = t.pilots;
    a.session.voteRematch(true);
    b.session.voteRematch(true);
    // Playback of the finish already used up part of the time.
    for (var i = 0; i < (LocalRaceHost.rematchSeconds - 2) * 60; i++) {
      t.host.step();
    }
    expect(a.session.stage, BattleStage.finished);
    for (var i = 0; i < 120; i++) {
      t.host.step();
    }
    expect(
      [a, b].map((p) => p.session.stage),
      everyElement(BattleStage.loading),
    );
    expect(a.session.count, 2);
    expect(c.session.stage, BattleStage.finished);
    expect(c.session.rematchOpen, isFalse);
    expect(await c.again(), isFalse, reason: 'needs a new connection');
  });

  test('one vote alone starts nothing and frees the connection', () async {
    final t = await _race(2);
    t.pilots.first.session.voteRematch(true);
    for (var i = 0; i <= LocalRaceHost.rematchSeconds * 60; i++) {
      t.host.step();
    }
    for (final p in t.pilots) {
      expect(p.session.stage, BattleStage.finished);
      expect(p.session.rematchOpen, isFalse);
    }
  });

  test('leaving takes back the vote and the others go on', () async {
    final t = await _race(3);
    final [a, b, c] = t.pilots;
    a.session.voteRematch(true);
    c.session.voteRematch(true);
    c.session.dispose();
    await pumpEventQueue();
    t.host.step();
    expect(a.session.rematchHere, hasLength(2));
    expect(a.session.rematchVotes, [a.session.seat]);
    b.session.dispose();
    await pumpEventQueue();
    t.host.step();
    expect(a.session.stage, BattleStage.finished);
    expect(a.session.rematchOpen, isFalse);
  });

  test('racing again keeps the connection and the pilot name', () async {
    final t = await _race(2);
    final [a, b] = t.pilots;
    a.session.voteRematch(true);
    expect(await a.again(), isTrue);
    expect(a.session.stage, BattleStage.queued, reason: a.session.error);
    t.host.step();
    expect(b.session.rematchOpen, isFalse);
    expect(b.session.rematchVotes, isEmpty);
    expect(await b.again(), isTrue);
    expect(b.session.names, ['PILOT0', 'PILOT1']);
    _until(t, () => t.pilots.every((p) => p.session.stage == .finished));
  });

  test('a connection that dies with the first answer ends the search', () async {
    final (near, far) = Wire.pair();
    final last = BattleSession(transport: _Direct(near));
    final next = BattleSession();
    addTearDown(next.dispose);
    await last.join('');
    last.stage = BattleStage.finished;
    far.listen((data) {
      if ((jsonDecode(data as String) as Map)['type'] != 'ready') return;
      near.readyState = WebSocket.closed;
      near._deliver(jsonEncode({'type': 'queued', 'count': 1}));
    });
    await next.continueFrom(last);
    expect(next.stage, BattleStage.failed);
  });

  test('a rematch that began first wins over a late request', () async {
    final t = await _race(2);
    final [a, b] = t.pilots;
    a.session.voteRematch(true);
    b.session.voteRematch(true);
    // Sent before the host's next step starts the rematch.
    final last = a.session;
    a.session = BattleSession(pilotName: a.name);
    a._sim = null;
    final asked = a.session.continueFrom(last);
    t.host.step();
    expect(await asked, isTrue);
    expect(a.session.stage, anyOf(BattleStage.queued, BattleStage.loading));
    expect(a.session.error, isEmpty);
  });

  testWidgets('a pilot who goes away leaves the rematch', (tester) async {
    final wire = Wire.pair();
    final s = BattleSession(transport: _Direct(wire.$2));
    addTearDown(s.dispose);
    await s.join('');
    final room = BattleRoom(['a', 'b'], seed: 431);
    s
      ..receivePacket({'type': 'queued', 'count': 2})
      ..receivePacket({
        'type': 'start',
        'ships': List.filled(2, 'rov7'),
        'v': 1,
        'hz': 60,
        'size': 2,
        'seat': 0,
        'seed': 431,
        'rematch': 1,
        'race': 'r',
      })
      ..loaded();
    final sim = BattleRoom(['a', 'b'], seed: 431).sim;
    while (s.stage != BattleStage.finished) {
      while (!room.finished && room.sim.ticks - sim.ticks < 30) {
        room.step();
        if (room.sim.ticks % 3 == 0 || room.finished) {
          wire.$1.add(jsonEncode(room.takeFrame()));
        }
      }
      s.advance(1 / 60, sim, () {});
    }
    wire.$1.add('{"type":"rematch","here":[0,1],"votes":[1],"left":30000}');
    expect(s.rematchOpen, isTrue);
    expect(s.counts, hasLength(2));
    s.setActivity(focused: false, hidden: true);
    await tester.pump(const Duration(seconds: 2));
    s.setActivity(focused: true, hidden: false);
    await tester.pump(const Duration(seconds: 8));
    expect(s.rematchOpen, isTrue, reason: 'a short look away is fine');
    s.setActivity(focused: false, hidden: true);
    await tester.pump(const Duration(seconds: 6));
    expect(s.rematchOpen, isFalse);
    expect(s.stage, BattleStage.finished);
    expect(wire.$1.closeCode, 4001);
  });
}
