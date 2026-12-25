import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';

import '../../server/local_battle.dart';
import '../../server/race_store.dart';
import '../../server/seat_tickets.dart';

Future<void> until(
  bool Function() done, [
  String what = '',
  Duration limit = const Duration(seconds: 12),
]) async {
  final caller = StackTrace.current;
  final time = Stopwatch()..start();
  while (!done()) {
    if (time.elapsed > limit) {
      fail('Timed out: $what\n${_trial?.state}\n$caller');
    }
    await Future<void>.delayed(const Duration(milliseconds: 4));
  }
}

Trial? _trial;

/// A real connection to the host on this computer that can break in the ways
/// a phone's connection does.
class Line extends BattleTransport {
  Line(super.port);

  /// No network at all.
  bool down = false;

  /// The next attempts reach the host, but the answer never gets back.
  int lostReplies = 0;
  int attempts = 0;
  final keys = <String>{};
  WebSocket? socket;
  final _opened = <WebSocket>[];

  /// The network is gone. The host hears of it at once. See [Relay] for the
  /// other case.
  Future<void> drop() async {
    down = true;
    // Several attempts may have opened, and the phone picked any of them.
    await Future.wait([
      for (final s in _opened) s.close(WebSocketStatus.goingAway),
    ]);
  }

  @override
  Future<WebSocket> open(String ticket) async =>
      _keep(await super.open(ticket));

  WebSocket _keep(WebSocket next) {
    _opened.add(next);
    return socket = next;
  }

  @override
  Future<WebSocket> resume(String key) async {
    attempts++;
    keys.add(key);
    if (down) throw const SocketException('no network');
    final next = await super.resume(key);
    if (lostReplies > 0) {
      lostReplies--;
      return Completer<WebSocket>().future;
    }
    return _keep(next);
  }
}

/// Stands between a phone and the host. Can cut the phone off while the host
/// still believes in the connection, as when a phone changes its network.
class Relay {
  Relay._(this._server, int host) {
    _server.listen((phone) async {
      final far = await Socket.connect(InternetAddress.loopbackIPv4, host);
      _phones.add(phone);
      _hosts.add(far);
      phone.listen(
        far.add,
        onDone: () => _cut.contains(phone) ? null : far.destroy(),
        onError: (_) {},
      );
      far.listen(
        (data) => _cut.contains(phone) ? null : phone.add(data),
        onDone: phone.destroy,
        onError: (_) {},
      );
    });
  }
  static Future<Relay> to(int host) async {
    final relay = Relay._(
      await ServerSocket.bind(InternetAddress.loopbackIPv4, 0),
      host,
    );
    addTearDown(() async {
      for (final s in [...relay._phones, ...relay._hosts]) {
        s.destroy();
      }
      await relay._server.close();
    });
    return relay;
  }

  final ServerSocket _server;
  final _phones = <Socket>[], _hosts = <Socket>[];
  final _cut = <Socket>{};
  int get port => _server.port;

  void cut() {
    _cut.addAll(_phones);
    for (final phone in _phones) {
      phone.destroy();
    }
  }
}

/// One phone: its connection, its session and its own copy of the race.
class Phone {
  Phone(
    int port,
    this.pilot, {
    this.ship = ShipId.rov7,
    String invite = '',
    bool ranked = false,
  }) : line = Line(port) {
    session = BattleSession(
      transport: line,
      ship: ship,
      invite: invite,
      wantsRanked: ranked,
    );
  }
  final ShipId ship;
  final String pilot;
  final Line line;
  late BattleSession session;
  RaceSim? sim;
  final events = <String>[];

  /// How often the phone was asked to play sounds and effects.
  int effects = 0;

  Future<void> join() => session.join(pilot);

  /// Android closed the app, which cannot say anything any more. The pilot
  /// opens it again.
  Future<void> killed({String invite = ''}) async {
    final old = session..setActivity(focused: false, hidden: true);
    addTearDown(old.dispose);
    await line.drop();
    session = BattleSession(
      transport: line..down = false,
      ship: ship,
      invite: invite,
    );
    sim = null;
  }

  void load() {
    sim = RaceSim(
      seed: session.seed,
      setups: session.roster,
      authoritative: true,
      fairCombat: session.fairCombat,
      viewerSeat: session.seat,
      laps: session.laps,
    );
    session.loaded();
  }

  void paint([double seconds = .05]) {
    final world = sim;
    if (world == null) return;
    session.advance(seconds, world, () {
      effects++;
      for (var i = 0; i < world.events.count; i++) {
        final e = world.events[i];
        events.add('${world.ticks}:${e.type.name}:${e.racer}');
      }
    });
  }
}

/// A real host with real connections on this computer, and a clock that the
/// test moves.
/// Saved races as a test wants them. Everybody may race ranked by default.
class Records implements PilotRecords {
  Records({this.finished, this.ratings = const {}});
  final Future<int> Function(String pilot)? finished;
  Map<String, double> ratings;
  bool down = false;

  @override
  Future<int> finishedRaces(String pilot) async =>
      finished == null ? rankedAfter : await finished!(pilot);
  @override
  Future<double> rating(String pilot) async => down
      ? throw const SocketException('down')
      : ratings[pilot] ?? startRating;
}

class Trial {
  Trial._(this.host);
  final LocalRaceHost host;
  final phones = <Phone>[];
  final log = <String>[];

  static Future<Trial> open(
    int size, {
    int? course,
    List<ShipId> ships = const [],
    RaceStore? store,
    bool ranked = false,
  }) async {
    HttpOverrides.global = null;
    final host = LocalRaceHost.authenticated(
      SeatTickets((id) async => id),
      course: course,
      outbox: store == null ? null : RaceOutbox(store),
      records: ranked ? Records() : null,
    );
    final trial = _trial = Trial._(host);
    host.recoveryTrace = trial.log.add;
    await host.start(manual: true);
    addTearDown(() async {
      for (final p in trial.phones) {
        p.session.dispose();
      }
      await host.stop();
    });
    for (var i = 0; i < size; i++) {
      trial.phones.add(
        Phone(
          host.port,
          'pilot-$i',
          ship: i < ships.length ? ships[i] : ShipId.rov7,
          ranked: ranked,
        ),
      );
    }
    await Future.wait([for (final p in trial.phones) p.join()]);
    await until(
      () => trial.phones.every((p) => p.session.count == size),
      'everyone in the queue',
    );
    // Long enough for a quick race with two pilots to start.
    trial.steps(1501);
    await until(
      () => trial.phones.every((p) => p.session.stage == BattleStage.loading),
      'race assignment',
    );
    return trial;
  }

  /// A race that already runs.
  static Future<Trial> race(int size, {int? course}) async {
    final trial = await open(size, course: course);
    for (final p in trial.phones) {
      p.load();
    }
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await trial.play(30);
    return trial;
  }

  void steps(int count) {
    for (var i = 0; i < count; i++) {
      host.step();
    }
  }

  /// Moves the race on while every phone paints and reads its connection.
  Future<void> play(int ticks) async {
    for (var i = 0; i < ticks; i += 6) {
      steps(6);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      for (final p in phones) {
        p.session.steer = p.session.seat.isEven ? .2 : -.2;
        if (i % 120 == 0) p.session.taps = 15;
        p.paint();
      }
      // A phone may not fall behind only because the clock runs fast here.
      await until(
        () => phones.every((p) {
          if (p.session.stage != BattleStage.racing) return true;
          // The race clock here is many times faster than the phone's, so
          // a short silence must not cost the whole fifteen seconds.
          if (p.session.reconnecting) return p.line.down;
          p.paint();
          final ahead = host.raceTicks.firstOrNull ?? p.session.received;
          return ahead - p.sim!.ticks < 24;
        }),
        'phones keep up',
      );
    }
  }

  /// Plays to the end. The clock stops there, because the host keeps a seat
  /// for fifteen seconds and those would pass here in a moment.
  Future<void> finish() async {
    while (!logged('end=')) {
      await play(12);
    }
    await until(() {
      for (final p in phones) {
        p.paint();
      }
      return phones.every(
        (p) => const {
          BattleStage.finished,
          BattleStage.failed,
        }.contains(p.session.stage),
      );
    }, 'results');
  }

  /// For a failure message.
  String get state => [
    for (final p in phones)
      '${p.pilot} ${p.session.stage.name} received=${p.session.received} '
          'played=${p.sim?.ticks} reconnecting=${p.session.reconnecting} '
          'recoveries=${p.session.recoveries} down=${p.line.down} '
          'attempts=${p.line.attempts} error=${p.session.error}',
    'host at ${host.raceTicks}',
    ...log,
  ].join('\n');

  bool logged(String text) => log.any((line) => line.contains(text));
}
