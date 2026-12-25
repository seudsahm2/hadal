// Real-time loopback race with known delays added on purpose.
// Seat A's uploads and seat B's downloads stall for 400 ms every two seconds.
// Checks that the stage timing blames the right direction for each pilot.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import '../server/local_battle.dart';
import '../server/seat_tickets.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

/// Ordered TCP relay. A stall delays everything behind it, like a lost packet.
Future<ServerSocket> relay(int target, {bool up = false}) async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final clock = Stopwatch()..start();
  void pipe(Socket from, Socket to, bool stalls) {
    var tail = Future<void>.value();
    from.listen(
      (data) {
        final phase = clock.elapsedMilliseconds % 2000;
        final due = clock.elapsedMilliseconds +
            20 +
            (stalls && phase < 400 ? 400 - phase : 0);
        tail = tail.then((_) async {
          final wait = due - clock.elapsedMilliseconds;
          if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
          try {
            to.add(data);
          } catch (_) {}
        });
      },
      onDone: () => tail.then((_) async {
        // Deliver the last bytes before closing, as a real proxy would.
        try {
          await to.flush();
          await to.close();
        } catch (_) {}
      }),
      onError: (Object _) => to.destroy(),
    );
  }

  server.listen((client) async {
    final host = await Socket.connect(InternetAddress.loopbackIPv4, target);
    client.setOption(SocketOption.tcpNoDelay, true);
    host.setOption(SocketOption.tcpNoDelay, true);
    unawaited(client.done.catchError((Object _) {}));
    unawaited(host.done.catchError((Object _) {}));
    pipe(client, host, up);
    pipe(host, client, !up);
  });
  return server;
}

Future<void> main() async {
  final lines = <String>[];
  final host = LocalRaceHost.authenticated(SeatTickets((id) async => id))
    ..timingTrace = lines.add;
  await host.start();
  final relays = [await relay(host.port, up: true), await relay(host.port)];
  BattleSession client(int i, String invite) => BattleSession(
    invite: invite,
    transport: BattleTransport(relays[i].port),
  );
  Future<void> until(bool Function() done, [int seconds = 10]) async {
    final time = Stopwatch()..start();
    while (!done()) {
      check(time.elapsed.inSeconds < seconds, 'Timed out');
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  final a = client(0, 'create');
  await a.join('a');
  await until(() => a.roomCode.isNotEmpty);
  final b = client(1, a.roomCode);
  await b.join('b');
  await until(() => a.count == 2 && b.count == 2);
  b.setReady(true);
  await until(() => a.mayStart);
  a.startNow();
  final clients = [a, b];
  await until(() => clients.every((c) => c.stage == BattleStage.loading));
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
  for (final c in clients) {
    c.loaded();
  }
  final clock = Stopwatch()..start();
  var last = 0;
  while (clients.any((c) => c.stage != BattleStage.finished)) {
    check(clock.elapsed.inSeconds < 150, 'Race timed out');
    await Future<void>.delayed(const Duration(milliseconds: 8));
    final now = clock.elapsedMicroseconds;
    for (var i = 0; i < 2; i++) {
      check(clients[i].stage != BattleStage.failed, clients[i].error);
      clients[i].advance((now - last) / 1e6, worlds[i], () {});
    }
    last = now;
  }
  try {
    await until(() => lines.length == 3, 3);
  } catch (_) {
    stdout.writeln(
      'Reports received: $lines\nReconnects ${a.recoveries} ${b.recoveries}',
    );
    rethrow;
  }
  lines.forEach(stdout.writeln);
  Map<String, dynamic> seat(int i) => jsonDecode(
    lines
        .firstWhere((l) => l.contains('seat=${clients[i].seat} '))
        .split(RegExp(r'seat=\d ')).last,
  );
  final sa = seat(0), sb = seat(1);
  stdout.writeln('Reconnects ${a.recoveries} ${b.recoveries}');
  check(a.order.join() == b.order.join(), 'Different results');
  check(sa['slowUp'] > 200 && sa['slowDown'] < 80, 'Upload stall misplaced');
  check(sb['slowDown'] > 200 && sb['slowUp'] < 80, 'Download stall misplaced');
  check(sb['stalls'] > 0, 'Download stalls must show as freezes');
  stdout.writeln('Both injected delays were charged to the correct stage.');
  stdout.writeln(b.metrics.report(b.seed));
  for (final r in relays) {
    await r.close();
  }
  await host.stop();
  exit(0);
}
