// Explicit development opponent for one Android integration test. Never
// invoked by the matchmaking service or by the phone. Requires a live guest.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';
import '../server/seat_tickets.dart';
import 'guest_battle_smoke.dart' show guest;

class _DropOnce extends BattleTransport {
  _DropOnce() : super(8787);
  late WebSocket socket;
  bool dropped = false;
  @override
  Future<WebSocket> open(String ticket) async =>
      socket = await super.open(ticket);

  @override
  Future<WebSocket> resume(String key) async {
    final watch = Stopwatch()..start();
    try {
      final next = await super.resume(key);
      socket = next;
      stdout.writeln('Resume opened after ${watch.elapsedMilliseconds} ms');
      return next;
    } catch (error) {
      stdout.writeln(
        'Resume ${error.runtimeType} after ${watch.elapsedMilliseconds} ms',
      );
      rethrow;
    }
  }
}

final _slow = Platform.environment['PEER_SLOW'] == '1';

/// Laps of the private rooms this tool opens.
final _laps = int.tryParse(Platform.environment['PEER_LAPS'] ?? '') ?? 1;

Future<void> main(List<String> args) async {
  if (BattleTransport.internet) {
    if (args.length == 1 && args.single == '--private-phone') {
      final code = stdin.readLineSync()?.trim() ?? '';
      if (!RegExp(r'^[A-HJ-NP-Z2-9]{6}$').hasMatch(code)) {
        throw ArgumentError('A private test invite is required on stdin.');
      }
      await _runPeer(invite: code);
      return;
    }
    if (args.length == 1 &&
        const {'--friends', '--friends-recovery'}.contains(args.single)) {
      final drop = args.single == '--friends-recovery' ? _DropOnce() : null;
      final suffix = DateTime.now().microsecondsSinceEpoch
          .toRadixString(36)
          .substring(5);
      final first = BattleSession(
        pilotName: 'MK$suffix',
        invite: 'create',
        transport: drop,
      );
      BattleSession? second;
      final created = Completer<String>();
      await Future.wait([
        _runPeer(session: first, created: created, drop: drop).whenComplete(() {
          if (!created.isCompleted) created.complete('');
        }),
        created.future.then((code) async {
          if (code.isEmpty) throw StateError('No room created');
          second = BattleSession(pilotName: 'OR$suffix', invite: code);
          await _runPeer(session: second);
        }),
      ]);
      if (drop != null &&
          (!drop.dropped ||
              first.recoveries == 0 ||
              first.order.join(',') != second!.order.join(',') ||
              first.times.join(',') != second!.times.join(','))) {
        throw StateError('Recovery or finish agreement missing');
      }
      return;
    }
    if (args.length == 1 && args.single == '--internet-phone') {
      await _runPeer();
      return;
    }
    // Agrees to one rematch, then plays it.
    if (args.length == 1 && args.single == '--internet-rematch') {
      await _runPeer(rematches: 1);
      return;
    }
    if (args.length == 1 && args.single == '--internet-pair-rematch') {
      await Future.wait([_runPeer(rematches: 1), _runPeer(rematches: 1)]);
      return;
    }
    // Two new guests earn Ranked with Quick Battles, then race for points.
    // With -phone they then wait for a real pilot to press RANKED.
    if (args.length == 1 &&
        const {
          '--internet-ranked',
          '--internet-ranked-phone',
        }.contains(args.single)) {
      await _runRanked(phone: args.single.endsWith('-phone'));
      return;
    }
    if (args.length != 1 || args.single != '--internet-pair') {
      throw StateError('Explicit --internet-pair required.');
    }
    await Future.wait([_runPeer(), _runPeer()]);
    return;
  }
  if (args.length != 1 || args.single != '--usb-test') {
    stderr.writeln(
      'Use --usb-test on a private test host with a consenting test pilot.',
    );
    exitCode = 2;
    return;
  }
  await _runPeer();
}

Future<void> _runRanked({bool phone = false}) async {
  final project = ProjectAuth.local();
  final pilots = [
    for (var i = 0; i < 2; i++)
      (
        name: 'Test${math.Random.secure().nextInt(9999999)}',
        token: (await guest(project))!,
      ),
  ];

  // As the host counts them, each pilot alone.
  final finished = [0, 0];

  /// Both sessions, or null when the connection of this computer broke.
  Future<List<BattleSession>?> race({
    required bool ranked,
    bool phone = false,
  }) async {
    final sessions = [
      for (final p in pilots)
        BattleSession(
          pilotName: p.name,
          wantsRanked: ranked,
          transport: _DropOnce(),
        ),
    ];
    try {
      await Future.wait([
        _runPeer(
          session: sessions[0],
          account: pilots[0].token,
          patience: phone ? 900 : 40,
        ),
        () async {
          // Two guests alone would start without the phone.
          while (phone && sessions[0].count < 2) {
            if (sessions[0].stage == BattleStage.failed) return;
            await Future<void>.delayed(const Duration(milliseconds: 200));
          }
          await _runPeer(session: sessions[1], account: pilots[1].token);
        }(),
      ]);
      // The host saves the race just after the finish.
      await Future<void>.delayed(const Duration(seconds: 4));
      return sessions;
    } catch (error) {
      stdout.writeln('Race did not finish: $error');
      return null;
    } finally {
      for (final (i, s) in sessions.indexed) {
        if (s.stage == BattleStage.finished && s.times[s.seat] != null) {
          finished[i]++;
        }
      }
    }
  }

  try {
    final early = BattleSession(pilotName: pilots[0].name, wantsRanked: true);
    await early.join(pilots[0].token);
    for (var i = 0; i < 60 && early.stage != BattleStage.failed; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    stdout.writeln('Ranked before any race: ${early.error}');
    early.dispose();
    for (
      var tries = 0;
      finished.any((n) => n < rankedAfter) && tries < 20;
      tries++
    ) {
      await race(ranked: false);
      stdout.writeln('Quick Battles finished: $finished');
    }
    if (finished.any((n) => n < rankedAfter)) return;
    for (var tries = 0; tries < 4; tries++) {
      if (phone) stdout.writeln('READY FOR THE PHONE');
      final last = await race(ranked: true, phone: phone);
      if (last == null) continue;
      for (final (i, s) in last.indexed) {
        stdout.writeln(
          'Ranked race: ${s.ranked}, place ${s.placeOf(s.seat)}, '
          'saved ${await _summary(project, pilots[i].token, s.raceId)}',
        );
      }
      return;
    }
  } finally {
    for (final p in pilots) {
      await guest(project, logout: p.token);
    }
  }
}

/// What the results page of this guest shows, straight from the database.
Future<String> _summary(ProjectAuth project, String token, String race) async {
  final http = HttpClient();
  try {
    for (var i = 0; i < 10; i++) {
      final req = await http.postUrl(
        project.origin.resolve('/rest/v1/rpc/race_summary'),
      );
      req.headers.set('apikey', project.publishableKey);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'p_race': race}));
      final res = await req.close();
      final body = await utf8.decoder.bind(res).join();
      if (body != 'null') return body;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return 'not saved';
  } finally {
    http.close(force: true);
  }
}

/// Keeps a test pilot off the leaderboards, from before the first race on.
Future<void> _hide(ProjectAuth project, String token, String name) async {
  final id = await project.verify(token);
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await http.postUrl(
      project.origin.resolve('/rest/v1/battle_names?on_conflict=pilot_id'),
    );
    req.headers.set('apikey', project.publishableKey);
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    req.headers.set('Prefer', 'resolution=merge-duplicates,return=minimal');
    req.headers.contentType = ContentType.json;
    req.write(
      jsonEncode({'pilot_id': id, 'display_name': name, 'listed': false}),
    );
    final res = await req.close().timeout(const Duration(seconds: 12));
    await res.drain<void>();
    if (res.statusCode >= 300) {
      throw HttpException('Hiding the test pilot returned ${res.statusCode}');
    }
  } finally {
    http.close(force: true);
  }
}

Future<void> _runPeer({
  _DropOnce? drop,
  String invite = '',
  BattleSession? session,
  Completer<String>? created,
  int rematches = 0,
  String? account,
  int patience = 40,
}) async {
  final project = ProjectAuth.local();
  var client =
      session ??
      BattleSession(
        pilotName: 'Test${math.Random.secure().nextInt(9999999)}',
        invite: invite,
        transport: _DropOnce(),
        ship: ShipId.values[math.Random.secure().nextInt(ShipId.values.length)],
      );
  final token = account ?? await guest(project);
  if (token == null) throw StateError('Test sign-in failed.');
  await _hide(project, token, client.pilotName);
  try {
    final clock = Stopwatch()..start();
    RaceSim? sim;
    var next = 0;
    var hits = 0;
    var gestures = 0;
    var seenInput = false;
    var heldActions = 0, presses = 0;
    var lastRecovery = 0;
    void report() {
      if (client.stage == BattleStage.racing) {
        stdout.writeln(
          'Seat ${client.seat} tick ${client.received} reconnecting=${client.reconnecting} recoveries=${client.recoveries}',
        );
      }
      stdout.writeln('Test peer: ${client.stage.name} (${client.count} seats)');
      if (client.stage == BattleStage.queued &&
          created != null &&
          client.host) {
        if (!created.isCompleted) created.complete(client.roomCode);
        if (client.laps != _laps) {
          client.chooseLaps(_laps);
        } else if (client.mayStart) {
          client.startNow();
        }
      }
      if (client.stage == BattleStage.queued &&
          client.roomCode.isNotEmpty &&
          !client.host &&
          !client.ready) {
        client.setReady(true);
      }
    }

    client.changed = report;
    await client.join(token);
    while (clock.elapsed.inSeconds < patience + 200 * (1 + rematches)) {
      await Future<void>.delayed(const Duration(milliseconds: 14));
      if (client.stage == BattleStage.failed) {
        stdout.writeln(
          'Guest recoveries ${client.recoveries}, presses $presses',
        );
        stdout.writeln(
          'Tick ${client.received}, pending ${client.pendingPackets}, played ${sim?.ticks}',
        );
        throw StateError(client.error);
      }
      if (client.stage == BattleStage.queued &&
          clock.elapsed.inSeconds > patience) {
        throw TimeoutException('No peer joined.');
      }
      if (client.stage == BattleStage.loading && sim == null) {
        if (session != null && account == null) {
          final suffix = client.pilotName.substring(2);
          if ((client.names.toList()..sort()).join(',') !=
                  'MK$suffix,OR$suffix' ||
              client.names[client.seat] != client.pilotName) {
            throw StateError('Wrong pilots');
          }
          stdout.writeln(
            'Friend roster verified after ${clock.elapsedMilliseconds} ms',
          );
        }
        sim = RaceSim(
          seed: client.seed,
          authoritative: true,
          fairCombat: client.fairCombat,
          viewerSeat: client.seat,
          setups: client.roster,
          laps: client.laps,
        );
        client.loaded();
      }
      final current = sim;
      if (current == null) continue;
      if (client.stage == BattleStage.finished) {
        stdout.writeln(
          'Guest presses $presses, empty frames ${client.metrics.starvedFrames}',
        );
        stdout.writeln(
          client.metrics
              .report(client.seed)
              .split('\n')
              .where((s) => s.startsWith('Input') || s.startsWith('Packet'))
              .join(', '),
        );
        stdout.writeln(
          'Peak buffered ticks ${client.metrics.maxBuffered}, '
          'playback pauses ${client.playbackPauses}, recoveries ${client.recoveries}',
        );
        stdout.writeln('Ships: ${client.ships.map((s) => s.name).join(', ')}');
        stdout.writeln(
          'Finish order: ${client.order.map((i) => "P${i + 1}").join(", ")}',
        );
        stdout.writeln(
          'Server times: ${client.times.map((v) => v?.toStringAsFixed(3) ?? "DNF").join(", ")}',
        );
        stdout.writeln(
          'Other controls observed: $seenInput. Move events: $gestures. Combat contacts: $hits.',
        );
        stdout.writeln(
          'Race saved: ${client.raceId.isNotEmpty}. Counts by seat: '
          '${client.counts?.map((c) => [c.passes, c.hits, c.taken, c.breaches, c.escapes]).join(' ')}',
        );
        stdout.writeln('Same race as the host: ${client.agreement}');
        if (rematches-- <= 0) return;
        final last = client;
        final limit = clock.elapsed + const Duration(seconds: 33);
        while (!last.rematchStarted && clock.elapsed < limit) {
          if (last.rematchOpen && !last.wantsRematch) last.voteRematch(true);
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        stdout.writeln('Rematch started: ${last.rematchStarted}');
        if (!last.rematchStarted) return;
        client = BattleSession(pilotName: last.pilotName)..changed = report;
        client.enterRematch(last);
        last.dispose();
        sim = null;
        next = heldActions = lastRecovery = 0;
      }
      if (client.stage != BattleStage.racing) continue;
      if (drop != null &&
          !drop.dropped &&
          !client.reconnecting &&
          current.ticks >= 480) {
        drop.dropped = true;
        stdout.writeln('Closing scripted socket at tick ${current.ticks}');
        unawaited(drop.socket.close(WebSocketStatus.goingAway));
      }
      final now = clock.elapsedMicroseconds;
      final delta = next == 0 ? 0.016 : math.min(.1, (now - next) * .000001);
      next = now;
      final racer = current.viewPilot!;
      client.steer = math.sin(current.time * 1.2) * .26;
      // A tap is an edge, not a held control. A delayed confirmation used
      // to repeat it on every 14 ms poll, even when playback was stalled.
      // Finishes well after a pilot who flies normally.
      if (_slow && racer.rollCooldown <= 0) client.move = FlightMove.brake;
      final ready = _slow
          ? 0
          : (racer.item != null ? 4 : 0) |
                (racer.special >= 1 ? 8 : 0) |
                (racer.boostMeter >= 1 ? 1 : 0);
      if (!client.reconnecting) {
        if (lastRecovery != client.recoveries) {
          lastRecovery = client.recoveries;
          heldActions = 0;
        }
        final pressed = ready & ~heldActions;
        if (pressed != 0) presses++;
        client.taps |= pressed;
        heldActions = ready;
      }
      client.advance(delta, current, () {
        seenInput |= current.racers.any(
          (r) =>
              r.index != client.seat &&
              (r.steer.abs() > .05 || r.rolling || r.move != null),
        );
        for (var n = 0; n < current.events.count; n++) {
          final event = current.events[n];
          if (event.type == RaceEventType.flightMove) gestures++;
          if (event.type.name.endsWith('Hit') ||
              event.type == RaceEventType.dragonBite) {
            hits++;
          }
        }
      });
    }
    throw TimeoutException('USB test did not finish.');
  } finally {
    client.dispose();
    if (account == null) await guest(project, logout: token);
    stdout.writeln('Development peer signed out.');
  }
}
