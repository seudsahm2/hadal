import 'dart:async';
import 'dart:io';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import '../server/local_battle.dart';
import '../server/seat_tickets.dart';

void check(bool value, String message) {
  if (!value) throw StateError(message);
}

Future<void> until(bool Function() done) async {
  final time = Stopwatch()..start();
  while (!done()) {
    if (time.elapsed.inSeconds > 8) throw TimeoutException('Room timed out');
    await Future<void>.delayed(const Duration(milliseconds: 4));
  }
}

Future<void> trial(int n, {bool disconnect = false}) async {
  final host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
  await host.start(manual: true);
  final clients = List.generate(n, (_) => BattleSession(port: host.port));
  try {
    await Future.wait([for (var i = 0; i < n; i++) clients[i].join('user-$i')]);
    await until(
      () => clients.every((c) => c.stage == BattleStage.queued && c.count == n),
    );
    for (var i = 0; i <= 1500; i++) {
      host.step();
    }
    await until(() => clients.every((c) => c.stage == BattleStage.loading));
    check(clients.map((c) => c.seat).toSet().length == n, 'Seats');
    final worlds = [
      for (final c in clients)
        RaceSim(
          seed: c.seed,
          setups: c.roster,
          authoritative: true,
          fairCombat: c.fairCombat,
          viewerSeat: c.seat,
          laps: 1,
        ),
    ];
    for (final c in clients.skip(1)) {
      c.loaded();
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
    for (var i = 0; i < 120; i++) {
      host.step();
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
    check(clients.every((c) => c.received == 0), 'Countdown started early');
    clients.first.loaded();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (disconnect) {
      clients.first.dispose();
      await until(() => clients.last.stage == BattleStage.queued);
      check(clients.last.order.isEmpty, 'False result');
      stdout.writeln('The pilot left alone on the grid searches on.');
      return;
    }
    final events = List.generate(n, (_) => <String>[]);
    void paintClient(int i) {
      final sim = worlds[i];
      clients[i].advance(.05, sim, () {
        for (var x = 0; x < sim.events.count; x++) {
          final e = sim.events[x];
          events[i].add('${sim.ticks}:${e.type}:${e.racer}');
        }
      });
    }

    for (var j = 0; j < 1800; j++) {
      for (var k = 0; k < 6; k++) {
        host.step();
      }
      await Future<void>.delayed(const Duration(milliseconds: 4));
      for (var i = 0; i < n; i++) {
        final c = clients[i], sim = worlds[i];
        check(c.stage != BattleStage.failed, c.error);
        check(
          sim.viewPilot?.index == c.seat && sim.human == null,
          'Camera or authority',
        );
        c.steer = (i.isEven ? 1 : -1) * (j % 40 < 20 ? 0.22 : -0.22);
        if (j == 42) c.move = FlightMove.rise;
        if (j % 20 == 3) c.taps = 15;
        for (var paint = 0; paint < 4; paint++) {
          paintClient(i);
        }
      }
      if (clients.every((c) => c.stage == BattleStage.finished)) break;
    }
    check(
      clients.every(
        (c) => c.stage == BattleStage.finished && c.times.length == n,
      ),
      'Finish',
    );
    check(
      clients.map((c) => c.order.join(',')).toSet().length == 1,
      'Placements',
    );
    check(clients.map((c) => c.times.join(',')).toSet().length == 1, 'Times');
    check(events.first.any((s) => s.contains('flightMove')), 'Missing combo');
    check(
      events.map((l) => l.join(',')).toSet().length == 1,
      'Divergent events',
    );
    stdout.writeln(
      '$n pilot views agreed on ${events.first.length} events, order and finish times.',
    );
  } finally {
    for (final c in clients) {
      c.dispose();
    }
    await host.stop();
  }
}

Future<void> queueTrial() async {
  final host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
  await host.start(manual: true);
  final clients = List.generate(4, (_) => BattleSession(port: host.port));
  final early = clients[0], first = clients[1], rival = clients[2];
  final returning = clients[3];
  try {
    await early.join('first');
    await until(() => early.count == 1);
    // The same pilot again. The newest connection takes the place.
    await first.join('first');
    await until(() => early.stage == BattleStage.failed && first.count == 1);
    for (var i = 0; i < 2700; i++) {
      host.step();
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
    check(first.stage == BattleStage.queued && first.count == 1, 'Solo start');
    await rival.join('rival');
    await until(() => first.count == 2 && rival.count == 2);
    first.dispose();
    await until(() => rival.count == 1);
    await returning.join('first');
    await until(() => rival.count == 2 && returning.count == 2);
    for (var i = 0; i < 1499; i++) {
      host.step();
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
    check(rival.stage == BattleStage.queued, 'Cancelled wait leaked');
    host.step();
    await until(
      () =>
          rival.stage == BattleStage.loading &&
          returning.stage == BattleStage.loading,
    );
    check(rival.seat != returning.seat, 'Reused seat');
    rival.loaded();
    for (var i = 0; i < 3600; i++) {
      host.step();
    }
    await until(
      () =>
          rival.stage == BattleStage.failed &&
          returning.stage == BattleStage.failed,
    );
    check(rival.received == 0 && returning.received == 0, 'Premature race');
    stdout.writeln(
      'Solo wait, second phone, cancel, rejoin, 25s start and loading timeout passed.',
    );
  } finally {
    for (final client in clients) {
      client.dispose();
    }
    await host.stop();
  }
}

class _Uncompressed extends BattleTransport {
  _Uncompressed(super.port);

  @override
  Future<WebSocket> open(String ticket) => WebSocket.connect(
    'ws://127.0.0.1:$port/battle',
    headers: {
      'x-hadal-build': BattleTransport.build,
      HttpHeaders.authorizationHeader: 'Bearer $ticket',
    },
    compression: CompressionOptions.compressionOff,
  );
}

Future<void> cadenceTrial() async {
  final host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
  final trace = <String>[];
  host.recoveryTrace = trace.add;
  await host.start(manual: true);
  final a = BattleSession(transport: _Uncompressed(host.port));
  final b = BattleSession(port: host.port);
  try {
    await a.join('a');
    await b.join('b');
    await until(() => a.count == 2 && b.count == 2);
    check(
      trace.contains('socket deflate=false') &&
          trace.contains('socket deflate=true'),
      'Mixed compression negotiation',
    );
    for (var i = 0; i < 1500; i++) {
      host.step();
    }
    await until(
      () => a.stage == BattleStage.loading && b.stage == BattleStage.loading,
    );
    a.loaded();
    b.loaded();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    Future<void> packet() async {
      final tick = b.received + 3;
      for (var i = 0; i < 3; i++) {
        host.step();
      }
      await until(() => b.received >= tick);
    }

    await packet();
    await until(() => a.stage == BattleStage.racing);
    final sim = RaceSim(
      seed: b.seed,
      setups: b.roster,
      authoritative: true,
      fairCombat: b.fairCombat,
      viewerSeat: b.seat,
      laps: 1,
    );
    // A never paints. B must still see A's steering and release.
    a.steer = .625;
    await Future<void>.delayed(const Duration(milliseconds: 125));
    await packet();
    double seen = 0;
    for (var frame = 0; frame < 24; frame++) {
      if (frame != 0 && frame % 3 == 0) await packet();
      final before = sim.ticks;
      b.advance(RaceSim.dt, sim, () {
        seen = sim.racers[a.seat].steer;
      });
      check(sim.ticks == before + 1, 'Uneven 60 Hz playback at frame $frame');
    }
    check(seen == .625, 'Missed control without paint');
    a.neutral();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await packet();
    await packet();
    b.advance(1 / 15, sim, () {
      seen = sim.racers[a.seat].steer;
    });
    check(seen == 0, 'Held stale steering');
    for (var i = 0; i < 12; i++) {
      b.advance(RaceSim.dt, sim, () {});
    }
    await packet();
    final before = sim.ticks;
    b.advance(RaceSim.dt, sim, () {});
    check(sim.ticks - before <= 2, 'Burst after starvation');
    final target = b.received + 450;
    for (var i = 0; i < 450; i++) {
      host.step();
    }
    await until(() => b.playbackPauses > 0);
    var played = sim.ticks;
    await until(() {
      check(b.stage == BattleStage.racing, b.error);
      check(b.pendingPackets <= 80, 'Unbounded packet queue');
      final start = sim.ticks;
      b.advance(RaceSim.dt, sim, () {
        played++;
        check(sim.ticks == played, 'Skipped or repeated step');
      });
      check(sim.ticks - start <= 12, 'Exceeded playback budget');
      return sim.ticks == target;
    });
    check(b.pendingPackets == 0 && played == target, 'Burst drain');
    await packet();
    check(b.received == target + 3, 'Stream did not resume');
    stdout.writeln(
      'Steering without paint, neutral, 60 Hz pacing and stall recovery passed.',
    );
  } finally {
    a.dispose();
    b.dispose();
    await host.stop();
  }
}

Future<void> lobbyTrial() async {
  final host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
  await host.start(manual: true);
  final all = <BattleSession>[];
  // The host tells a room what changed with its next step.
  Future<void> see(bool Function() done) => until(() {
    host.step();
    return done();
  });
  Future<BattleSession> join(String name, [String code = '']) async {
    final client = BattleSession(
      port: host.port,
      pilotName: name,
      invite: code,
    );
    all.add(client);
    await client.join('user-${all.length}');
    await see(() => client.stage != BattleStage.connecting);
    return client;
  }

  try {
    final first = await join('ሰላም', 'create');
    check(first.host && first.roomCode.length == 6, 'Create');
    final missing = await join('Echo', '111111');
    check(missing.stage == BattleStage.failed, 'Invalid room');
    final a = await join('Robin');
    final taken = await join('robin');
    check(
      taken.nameConflict && taken.stage == BattleStage.failed,
      'Reject duplicate',
    );
    final b = await join('Raven');
    final second = await join('Kai', first.roomCode);
    final third = await join('Ari', first.roomCode);
    await see(() => first.count == 3 && a.count == 2);
    check(a.names.join(',') == 'Robin,Raven', 'Disambiguation');
    check(third.names.first == 'ሰላም', 'Name mismatch');
    second.startNow();
    a.startNow();
    await until(() => b.votes == 1);
    for (var i = 0; i < 30; i++) {
      host.step();
    }
    check(
      a.stage == BattleStage.queued && first.stage == BattleStage.queued,
      'Forced start',
    );
    b.startNow();
    await until(() => a.votes == 2);
    host.step();
    await until(
      () => a.stage == BattleStage.loading && b.stage == BattleStage.loading,
    );
    check(a.names.join() == b.names.join(), 'Public names');
    check(
      a.names[a.seat] == a.pilotName && b.names[b.seat] == b.pilotName,
      'Shuffled pilot names',
    );
    first.dispose();
    await see(() => second.host && third.count == 2);
    second.startNow();
    third.setReady(true);
    await see(() => second.mayStart);
    check(second.stage == BattleStage.queued, 'Started without a friend');
    // A second request within 12 steps is ignored.
    for (var i = 0; i < 12; i++) {
      host.step();
    }
    second.startNow();
    await see(
      () =>
          second.stage == BattleStage.loading &&
          third.stage == BattleStage.loading,
    );
    check(
      second.names[second.seat] == 'Kai' && third.names[third.seat] == 'Ari',
      'Private shuffled roster',
    );
    stdout.writeln(
      'Names, room isolation, host transfer and fast starts passed.',
    );
  } finally {
    for (final c in all) {
      c.dispose();
    }
    await host.stop();
  }
}

Future<void> main() async {
  await lobbyTrial();
  await cadenceTrial();
  await queueTrial();
  await trial(2, disconnect: true);
  await trial(2);
  await trial(6);
}
