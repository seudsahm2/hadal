import 'dart:async';
import 'dart:convert';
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

class _Handoff extends BattleTransport {
  _Handoff(super.port);
  late WebSocket socket;
  late Completer<void> link;
  String? previous;
  @override
  Future<WebSocket> open(String ticket) async =>
      socket = await super.open(ticket);
  Future<void> drop() async {
    link = Completer<void>();
    await socket.close(WebSocketStatus.goingAway);
  }

  @override
  Future<WebSocket> resume(String key, int tick) async {
    await link.future;
    if (previous == key) throw StateError('Recovery key not rotated');
    previous = key;
    return socket = await super.resume(key, tick);
  }

  Future<void> rejectUsedKey(int tick) async {
    try {
      final invalid = await super.resume(previous!, tick);
      await invalid.close();
      throw StateError('Used recovery key accepted');
    } on WebSocketException {
      // Expected. A consumed capability must not replace the current socket.
    }
  }
}

Future<void> trial(
  int n, {
  bool disconnect = false,
  bool recover = false,
  bool expire = false,
}) async {
  final host = LocalRaceHost.authenticated(SeatTickets((id) async => id));
  var detached = false;
  final departures = <String>[];
  if (expire || recover) {
    host.recoveryTrace = (event) {
      if (event.contains(' detached seat=')) detached = true;
      if (event.contains(' departed seat=')) departures.add(event);
    };
  }
  await host.start(manual: true);
  final handoff = _Handoff(host.port);
  final observer = _Handoff(host.port);
  final requeued = BattleSession(port: host.port);
  final clients = List.generate(
    n,
    (i) => BattleSession(
      port: host.port,
      transport: i == 0 && (recover || expire)
          ? handoff
          : expire && i == 2
          ? observer
          : null,
    ),
  );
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
      await until(() => clients.last.stage == BattleStage.failed);
      check(clients.last.order.isEmpty, 'False result');
      stdout.writeln('Disconnected pilot voided the room without a result.');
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

    var lostAtFinish = false;
    Future<void> synchronize(int tick) async {
      await until(() {
        for (var i = 0; i < n; i++) {
          final c = clients[i];
          check(
            c.stage == BattleStage.racing,
            'At $tick received ${c.received}: ${c.error}',
          );
          paintClient(i);
        }
        return clients.every((c) => !c.reconnecting && c.received == tick);
      });
    }

    for (var j = 0; j < 1800; j++) {
      if (expire && j == 50) {
        await synchronize(j * 6);
        check(clients.every((c) => c.individualDnf), 'DNF not negotiated');
        await handoff.drop();
        // The host starts its 300-tick clock on detach. The two socket
        // callbacks can run in either order on a busy machine.
        await until(() => detached && clients.first.reconnecting);
        for (int t = 0; t < 299; t++) {
          host.step();
        }
        check(departures.isEmpty, 'Seat expired early');
        host.step();
        check(
          departures.single.endsWith('forfeit=false'),
          'Expiry at tick 300',
        );
        clients.first.dispose();
        handoff.link.complete();
        // Also exercise a voluntary exit inside a three-step packet.
        final firstActive = n == 2 ? 1 : 2;
        final active = clients.skip(firstActive);
        var observingFrom = 1;
        Future<void> catchUp(int target) => until(() {
          for (var i = observingFrom; i < n; i++) {
            check(clients[i].stage != BattleStage.failed, clients[i].error);
            paintClient(i);
          }
          return clients
              .skip(observingFrom)
              .every(
                (c) =>
                    c.stage == BattleStage.finished ||
                    (c.received == target && c.pendingPackets <= 2),
              );
        });
        await catchUp(600);
        if (n > 2) {
          detached = false;
          await observer.drop();
          await until(() => detached && clients[2].reconnecting);
          host.step();
          clients[1].forfeit();
          observingFrom = firstActive;
          await until(() => departures.length == 2);
          check(departures.last.endsWith('forfeit=true'), 'Leave took grace');
          host.step();
          host.step();
          observer.link.complete();
          await catchUp(603);
          check(clients[2].recoveries == 1, 'Missed retirement replay');
        }
        await requeued.join('user-0');
        await until(() => requeued.stage == BattleStage.queued);
        check(active.every((c) => c.order.isEmpty), 'Automatic victory');
        for (var t = n == 2 ? 600 : 603; t < 10800; t += 30) {
          for (var k = 0; k < 30; k++) {
            host.step();
          }
          await catchUp(t + 30);
          if (active.every((c) => c.stage == BattleStage.finished)) break;
        }
        for (final c in active) {
          check(c.stage == BattleStage.finished, 'Race did not finish');
          check(c.times[c.seat] != null, 'Finisher missing');
          check(c.times[clients.first.seat] == null, 'DNF earned a time');
          check(c.forfeits.length == firstActive - 1, 'Incorrect forfeits');
          if (n > 2) {
            check(c.forfeits.contains(clients[1].seat), 'Forfeit missing');
          }
          check(
            c.order.take(active.length).every((i) => c.times[i] != null),
            'DNF placed',
          );
          check(
            c.times.join(',') == clients.last.times.join(',') &&
                c.order.join(',') == clients.last.order.join(','),
            'Results differ',
          );
        }
        check(
          requeued.stage == BattleStage.queued && requeued.received == 0,
          'Old race affected new queue',
        );
        stdout.writeln(
          '$n seats: expiry, forfeits=${firstActive - 1}, finishers=${active.length} and safe requeue passed.',
        );
        return;
      }
      if (recover &&
          !lostAtFinish &&
          worlds.last.racers.every(
            (r) => r.finished || r.y > worlds.last.track.finishY - 450,
          )) {
        detached = false;
        await handoff.drop();
        await until(() => detached && clients.first.reconnecting);
        lostAtFinish = true;
      }
      if (lostAtFinish &&
          clients.last.stage == BattleStage.finished &&
          !handoff.link.isCompleted) {
        handoff.link.complete();
        await until(() {
          paintClient(0);
          return !clients.first.reconnecting;
        });
      }
      if (recover && (j == 70 || j == 215)) {
        // The manual clock runs faster than real time. Do not include an
        // arbitrary pre-existing socket backlog in the fixed outage length.
        await synchronize(j * 6);
        final pilot = clients.first;
        pilot.steer = 1;
        pilot.knife = true;
        await handoff.drop();
        await until(() => pilot.reconnecting);
        check(pilot.steer == 0 && !pilot.knife, 'Controls not neutral');
      }
      if (recover && (j == 90 || j == 250)) {
        handoff.link.complete();
        // Keep painting while sockets drain independently, as on device.
        await synchronize(j * 6);
        await handoff.rejectUsedKey(clients.first.received);
      }
      for (var k = 0; k < 6; k++) {
        host.step();
      }
      // Never let the accelerated host finish before the observer can
      // trigger the last disconnect. A real race advances at 60 Hz.
      if (recover && j >= 250 && !lostAtFinish) {
        await synchronize((j + 1) * 6);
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
    if (recover) {
      check(lostAtFinish && clients.first.recoveries == 3, 'Missing handoff');
      stdout.writeln(
        'Three socket drops including the finish recovered with matching events and results.',
      );
    }
    stdout.writeln(
      '$n pilot views agreed on ${events.first.length} events, order and finish times.',
    );
  } finally {
    requeued.dispose();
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
  final first = clients[0], duplicate = clients[1], rival = clients[2];
  final returning = clients[3];
  try {
    await first.join('first');
    await until(() => first.count == 1);
    await duplicate.join('first');
    await until(() => duplicate.stage == BattleStage.failed);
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
      'Solo wait, duplicate, cancel, rejoin, 25s start and loading timeout passed.',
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
  Future<BattleSession> join(String name, [String code = '']) async {
    final client = BattleSession(
      port: host.port,
      pilotName: name,
      invite: code,
    );
    all.add(client);
    await client.join('user-${all.length}');
    await until(() => client.stage != BattleStage.connecting);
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
    await until(() => first.count == 3 && a.count == 2);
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
    await until(() => second.host && third.count == 2);
    second.startNow();
    await until(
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

// A real loopback upgrade slower than the old two-second timeout, followed
// by a delayed replay header. Both must share the one five-second deadline.
Future<void> delayedResumeTrial() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final client = BattleSession(port: server.port);
  var attempts = 0;
  final sockets = <WebSocket>[];
  server.listen((request) async {
    if (request.uri.path == '/ticket') {
      request.response.write(jsonEncode({'ticket': 'local', 'v': 1}));
      await request.response.close();
      return;
    }
    final resume = request.uri.path == '/resume';
    if (resume) {
      attempts++;
      await Future<void>.delayed(const Duration(milliseconds: 2200));
    }
    final socket = await WebSocketTransformer.upgrade(request);
    sockets.add(socket);
    void send(Map message) => socket.add(jsonEncode({'v': 1, ...message}));
    void frame(int tick) => send({
      'type': 'frame',
      'tick': tick,
      'steps': List.filled(3, List.filled(8, 0)),
      'time': 0,
      'order': [0, 1],
      'hulls': [List.filled(17, null), List.filled(17, null)],
      'ack': [-1, -1],
    });
    socket.listen((raw) {
      final type = jsonDecode(raw as String)['type'];
      if (type == 'ready') {
        send({'type': 'queued', 'count': 2});
        send({
          'type': 'start',
          'seat': 0,
          'size': 2,
          'hz': 60,
          'seed': 123,
          'resume': 'local-first',
        });
      } else if (type == 'loaded') {
        frame(3);
        socket.close(WebSocketStatus.goingAway);
      }
    });
    if (resume) {
      await Future<void>.delayed(const Duration(milliseconds: 1700));
      if (socket.readyState != WebSocket.open) return;
      send({
        'type': 'resumed',
        'after': 3,
        'through': 6,
        'seat': 0,
        'seed': 123,
        'resume': 'local-next',
      });
      frame(6);
    } else {
      send({'type': 'hello', 'lobby': 1});
    }
  });
  try {
    await client.join('local');
    await until(() => client.stage == BattleStage.loading);
    client.loaded();
    await until(
      () => client.recoveries == 1 || client.stage == BattleStage.failed,
    );
    check(
      attempts == 1 && client.received == 6 && !client.reconnecting,
      'Slow upgrade or delayed replay was interrupted',
    );
    stdout.writeln('Slow upgrade and replay completed on one attempt.');
  } finally {
    client.dispose();
    for (final socket in sockets) {
      await socket.close();
    }
    await server.close(force: true);
  }
}

Future<void> main() async {
  await delayedResumeTrial();
  await lobbyTrial();
  await cadenceTrial();
  await queueTrial();
  await trial(2, disconnect: true);
  await trial(2, expire: true);
  await trial(6, expire: true);
  await trial(2);
  await trial(6);
  await trial(2, recover: true);
  await trial(6, recover: true);
}
