import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import '../server/local_battle.dart';
import '../server/race_store.dart';
import '../server/battle_room.dart';
import 'race_store_test.dart' show MemoryStore;
import 'six_finish_test.dart' show grid, client;

// Only streams and JSON. No bind, HTTP client, DNS or socket connection.
class Peer implements WebSocket {
  final inbox = StreamController<dynamic>(sync: true);
  final sent = <Map>[];
  bool stalled = false;
  @override
  int readyState = WebSocket.open;
  @override
  int? closeCode;
  @override
  Duration? pingInterval;
  void deliver(Map m) => inbox.add(jsonEncode(m));
  @override
  void add(dynamic data) {
    if (stalled) throw StateError('peer gone');
    sent.add(jsonDecode(data as String));
  }

  @override
  StreamSubscription<dynamic> listen(
    void Function(dynamic)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => inbox.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  Future<void> close([int? code, String? reason]) async {
    if (readyState == WebSocket.closed) return;
    readyState = WebSocket.closed;
    closeCode = code;
    await inbox.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class LostHost extends BattleTransport {
  LostHost() : super(0);
  final peer = Peer();
  int attempts = 0;
  @override
  Future<String> ticket(
    String session, {
    String version = BattleTransport.build,
    String pilotName = '',
  }) async => 'local';
  @override
  Future<WebSocket> open(String ticket) async => peer;
  @override
  Future<WebSocket> resume(String key) async {
    attempts++;
    throw StateError('new process has no previous seat');
  }
}

void main() {
  for (final ticks in [0, 3, 240]) {
    test('restart at $ticks ticks cancels six seats exactly once', () async {
      final peers = List.generate(6, (_) => Peer());
      final store = MemoryStore();
      final host = LocalRaceHost.offlineTest(
        peers: peers,
        outbox: RaceOutbox(store),
      );
      for (final p in peers) {
        p.deliver({'type': 'ready', 'v': 1, 'dnf': 1, 'combat': 1});
      }
      host.step();
      if (ticks > 0) {
        for (final p in peers) {
          p.deliver({'type': 'loaded'});
        }
        for (int i = 0; i < ticks; i++) {
          host.step();
        }
      }
      if (ticks == 240) peers.last.stalled = true;
      await Future.wait([host.stop(), host.stop()]);
      final race = store.saved.values.single.race;
      expect(race['outcome'], 'void');
      expect(race['reason'], 'restart');
      expect(race['seats'], hasLength(6));
      expect('$race', isNot(contains('lumen')));
      host.step();
      for (final p in peers) {
        expect(p.closeCode, WebSocketStatus.goingAway);
        if (p.stalled) continue;
        expect(p.sent.where((m) => m['type'] == 'void'), hasLength(1));
        expect(p.sent.last['reason'], 'restart');
        expect(
          p.sent.any((m) => m['type'] == 'finish' || m.containsKey('retired')),
          isFalse,
        );
        final s = BattleSession();
        addTearDown(s.dispose);
        final sim = BattleRoom([
          'a',
          'b',
          'c',
          'd',
          'e',
          'f',
        ], seed: p.sent.firstWhere((m) => m['type'] == 'start')['seed']).sim;
        for (final m in p.sent) {
          s.receivePacket(m);
          if (m['type'] == 'start' && ticks > 0) s.loaded();
          if (m['type'] == 'frame') s.advance(.05, sim, () {});
        }
        expect(s.stage, BattleStage.failed);
        expect(s.error, contains('without penalty'));
        expect(s.times, isEmpty);
        expect(s.order, isEmpty);
        expect(s.forfeits, isEmpty);
        s.dispose();
      }
    });
  }

  test('lost process expires once without a forfeit or late results', () async {
    final transport = LostHost();
    final s = BattleSession(transport: transport);
    addTearDown(s.dispose);
    await s.join('test');
    final p = transport.peer;
    p.deliver({'type': 'queued', 'count': 6});
    p.deliver({
      'type': 'start',
      'ships': List.filled(6, 'rov7'),
      'v': 1,
      'size': 6,
      'seat': 0,
      'hz': 60,
      'seed': 431,
      'resume': 'old',
      'hold': 2,
      'dnf': 1,
    });
    s.loaded();
    final room = grid([2, 2, 120, 120, 120, 120]);
    for (int i = 0; i < 6; i++) {
      room.step();
      if (i % 3 == 2) p.deliver(room.takeFrame());
    }
    s.advance(.05, grid([2, 2, 120, 120, 120, 120]).sim, () {});
    expect(s.pilotFinished, isTrue);
    unawaited(p.close());
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect(s.reconnecting, isTrue);
    expect(transport.attempts, greaterThan(1));
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(s.stage, BattleStage.failed);
    expect(s.reconnecting, isFalse);
    expect(s.pilotFinished, isFalse);
    expect(p.sent.any((m) => m['type'] == 'forfeit'), isFalse);
    s.receivePacket((grid(List.filled(6, 4.0))..step()).takeFrame());
    expect(s.order, isEmpty);
    expect(s.times, isEmpty);
    expect(s.forfeits, isEmpty);
    s.dispose();
  });

  test('a confirmed finish awaiting playback survives a restart', () {
    final gaps = List.filled(6, 4.0);
    final room = grid(gaps)..step();
    final s = client(1)
      ..receivePacket(room.takeFrame())
      ..receivePacket({'type': 'void', 'reason': 'restart'});
    s.advance(.05, grid(gaps).sim, () {});
    expect(s.stage, BattleStage.finished);
    expect(s.order, room.sim.order);
    expect(s.resultTitle, 'Joint victory');
  });
}
