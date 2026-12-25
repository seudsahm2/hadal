import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import 'package:hadal/features/multiplayer/domain/quick_message.dart';
import 'package:hadal/features/multiplayer/domain/race_awards.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';
import 'finish_ledger.dart';
import 'race_agreement.dart';
import 'race_metrics.dart';
import 'rival_motion.dart';
import 'steering_preview.dart';

enum BattleStage { connecting, queued, loading, racing, finished, failed }

/// Native prototype, one active transport per seat. The renderer consumes confirmed
/// steps in order. It never runs AI or awards ranked progress.
class BattleSession {
  // Only the private profiling entry point can arm this one-shot check.
  static void Function(WebSocket)? profilePrivateSocket;
  BattleSession({
    this.port = 8787,
    this.pilotName = '',
    this.returnOnly = false,
    this.invite = '',
    this.wantsRanked = false,
    this.ship = ShipId.rov7,
    BattleTransport? transport,
  }) : _transport = transport ?? BattleTransport(port);
  final String pilotName, invite;

  /// Asks for a race that changes the rating. [ranked] is what the host gave.
  final bool wantsRanked;
  bool ranked = false;

  /// What the pilot wants to fly. The host confirms it with the race.
  final ShipId ship;
  List<ShipId> ships = const [];

  /// Only back to the race that was running, never into a new one.
  final bool returnOnly;
  final metrics = RaceMetrics();
  final agreement = RaceAgreement();
  final preview = SteeringPreview();
  final rivals = RivalMotion();
  double _sentSteer = 0, _sentClimb = 0;
  List<String> names = const [];
  String roomCode = '';
  int votes = 0, waitingMs = 0;
  bool voted = false, lobbyEnabled = false;

  /// A private room, as the host sees it. All seats are places in [names].
  int laps = 1;
  bool duel = false, mayStart = false;
  int _place = -1, _hostPlace = -1;
  Set<int> readySeats = const {}, awaySeats = const {};
  bool get host => _place >= 0 && _place == _hostPlace;
  bool get ready => readySeats.contains(_place);
  bool isHost(int place) => place == _hostPlace;
  bool isMine(int place) => place == _place;
  String get hostName => nameAt(_hostPlace);
  int get roomSize => duel ? 2 : 6;
  String get lapText => laps == 1 ? '1 lap' : '$laps laps';

  /// Was ready, and is again as soon as the pilot looks at the game.
  bool _readyOnReturn = false;
  void setReady(bool value) => _setRoom({'ready': value});
  void chooseLaps(int value) => _setRoom({'laps': value});
  void chooseDuel(bool value) => _setRoom({'duel': value});
  void _setRoom(Map<String, Object> change) {
    if (stage == BattleStage.queued && roomCode.isNotEmpty) {
      _send({'type': 'room', ...change});
    }
  }

  /// Nobody races in an app that is not on screen, and the course would not
  /// even load there. The others would wait for it.
  void _syncReady() {
    if (reconnecting || stage != BattleStage.queued) return;
    if (_hidden) {
      if (!ready) return;
      _readyOnReturn = true;
      setReady(false);
    } else if (_readyOnReturn) {
      _readyOnReturn = false;
      setReady(true);
    }
  }

  final _sinceQueueUpdate = Stopwatch();
  int get waitSeconds =>
      (waitingMs + _sinceQueueUpdate.elapsedMilliseconds) ~/ 1000;

  /// Seconds until a public race starts by itself, or null while it still
  /// needs a second pilot. The host decides, with the same limits.
  int? get startsIn => count < 2 || roomCode.isNotEmpty
      ? null
      : switch (_startsMs) {
          final ms? => math.max(
            0,
            ((ms - _sinceQueueUpdate.elapsedMilliseconds) / 1000).ceil(),
          ),
          // A host from before Ranked looked at ratings.
          null => ((count >= 4 ? 5 : 25) - waitSeconds).clamp(0, 25),
        };
  int? _startsMs;

  /// What quick races took lately to come together, if the host knows.
  Duration? usualWait;

  /// The way to the host and back, measured while waiting.
  int? get lobbyPing => _pings.isEmpty ? null : _pings.reduce(math.min);
  final _pings = <int>[];
  final _pinged = Stopwatch();
  Timer? _pinging;
  void _ping() {
    // One at a time, so an answer always belongs to the last question.
    if (_pinged.isRunning && _pinged.elapsed.inSeconds < 8) return;
    _pinged
      ..reset()
      ..start();
    _send({'type': 'ping'});
  }

  String nameAt(int i) => i < names.length ? names[i] : 'P${i + 1}';
  void startNow() {
    if (stage == BattleStage.queued && count >= 2 && lobbyEnabled) {
      _send({'type': 'startNow'});
    }
  }

  /// True while a sleeping race host is starting.
  bool waking = false;
  static Duration joinRetryDelay = const Duration(milliseconds: 600);
  final int port;
  final BattleTransport _transport;
  String? _resumeKey;
  Timer? _grace;

  /// The host keeps the place in this race, room or search if the connection is
  /// lost.
  bool get _held =>
      _resumeKey != null &&
      !_final &&
      (stage == BattleStage.racing ||
          stage == BattleStage.loading ||
          stage == BattleStage.queued);

  /// How long the host keeps the seat of a pilot who is gone.
  Duration _hold = const Duration(seconds: 15);
  bool get reconnecting => _grace != null;
  bool _rejoining = false;

  /// The seat of a race the pilot left. The host hears it again with the next
  /// search. If the first message got lost, it would put the pilot back into
  /// that race.
  static String? _abandoned;

  /// Back in a race that ran on while the app was closed.
  bool returning = false;

  /// The others left before the start, and the host looks for new rivals.
  bool regrouped = false;
  bool _draining = false;
  int recoveries = 0;
  BattleStage stage = BattleStage.connecting;
  void Function()? changed;
  int count = 0, seat = -1, seed = 0;
  int _received = 0, _seq = 0;
  int get received => _received;
  int get pendingPackets => _frames.length;
  String error = '';
  bool nameConflict = false;

  /// The saved race, once the host has announced one.
  String raceId = '';

  /// What each pilot did, or null when the host does not count it.
  List<RaceCounts>? counts;

  /// Set by a host that keeps the connection open for another race.
  bool _staysOpen = false;
  ({List<int> here, List<int> votes, int left})? _rematch;
  final _sinceRematch = Stopwatch();
  Map? _nextRace;

  /// Seats of the finished race that can still race again, and who wants to.
  List<int> get rematchHere => _rematch?.here ?? const [];
  List<int> get rematchVotes => _rematch?.votes ?? const [];
  bool get rematchOpen =>
      stage == BattleStage.finished &&
      rematchHere.length >= 2 &&
      rematchHere.contains(seat);
  bool get wantsRematch => rematchVotes.contains(seat);

  /// The host has started the race the pilots voted for. See [enterRematch].
  bool get rematchStarted => _nextRace != null;
  int get rematchSeconds => math.max(
    0,
    ((_rematch?.left ?? 0) - _sinceRematch.elapsedMilliseconds + 999) ~/ 1000,
  );
  void voteRematch(bool want) {
    if (rematchOpen) _tell({'type': 'rematch', 'want': want});
  }

  /// The host passes on quick messages.
  bool _talks = false;
  final _said = <String, ({QuickMessage message, int at})>{};
  final _talking = Stopwatch()..start();

  /// How long a message stays beside its pilot.
  static const messageTime = Duration(seconds: 4);

  /// While pilots wait together and after their race, never during it.
  bool get maySay =>
      _talks &&
      (rematchOpen ||
          stage == BattleStage.queued && count >= 2 && !reconnecting);
  void say(QuickMessage message) {
    if (!maySay) return;
    final packet = {'type': 'say', 'm': message.name};
    _final ? _tell(packet) : _send(packet);
  }

  /// What this pilot said a moment ago.
  QuickMessage? saidBy(int i) {
    final said = _said[nameAt(i)];
    return said != null &&
            _talking.elapsedMilliseconds - said.at < messageTime.inMilliseconds
        ? said.message
        : null;
  }

  void _hear(Map m) {
    final by = m['by'], message = QuickMessage.of(m['m']);
    if (by is! String || message == null || !names.contains(by)) return;
    _said[by] = (message: message, at: _talking.elapsedMilliseconds);
  }

  /// Waiting for the host to answer on a connection kept from the last race.
  Completer<bool>? _kept;
  void _nameTaken() {
    nameConflict = true;
    fail('Choose another name to continue. Your room choice is saved.');
  }

  WebSocket? _socket;
  StreamSubscription<dynamic>? _incoming;
  int playbackPauses = 0;
  bool _disposed = false, _loaded = false, _final = false;
  Timer? _watchdog;
  final _frames = Queue<Map>();
  int _offset = 0;
  final _clock = ConfirmedClock();
  Timer? _controls;
  Timer? _away;
  bool _pilotFinished = false;
  bool _focused = true;
  bool _hidden = false;

  void setActivity({required bool focused, required bool hidden}) {
    if (_disposed) return;
    if (_focused && !focused) neutral();
    _focused = focused;
    _hidden = hidden;
    if (!focused || hidden) {
      rivals.reset();
      metrics.breakWindow();
    }
    _syncReady();
    _syncActivity();
    if (reconnecting) unawaited(_rejoin());
  }

  void _syncActivity() {
    if (reconnecting ||
        !_focused ||
        _pilotFinished ||
        _final ||
        stage != BattleStage.racing) {
      _controls?.cancel();
      _controls = null;
      preview.reset();
    } else {
      _controls ??= Timer.periodic(
        const Duration(microseconds: 33333),
        (_) => _sendControls(),
      );
    }
    if (!_hidden ||
        (_final && stage != BattleStage.finished) ||
        (stage == BattleStage.finished && _socket == null) ||
        stage == BattleStage.failed) {
      _away?.cancel();
      _away = null;
      return;
    }
    if (reconnecting) return;
    final seconds = stage != BattleStage.queued
        ? (_held ? 3 : 5)
        // Stay connected for a while when the pilot sends the room code. A
        // public search would find rivals for somebody who is not there.
        : roomCode.isNotEmpty
        ? 90
        : 5;
    _away ??= Timer(Duration(seconds: seconds), () {
      _away = null;
      if (!_hidden || _disposed) return;
      if (_held) {
        // Nobody watches, so do not stream. The seat waits like after a lost
        // connection, and a race is caught up on return.
        if (_socket case final socket?) _lost(socket);
      } else if (stage == BattleStage.finished) {
        // A pilot who is away must not hold up a rematch.
        _hangUp();
      } else if (!_final) {
        fail('Disconnected while away. Search again to find a race.');
      }
    });
  }

  double steer = 0, climb = 0;
  bool knife = false;
  int taps = 0;
  FlightMove? move;
  List<int> order = const [];
  List<double?> times = const [];
  final _finishes = FinishLedger();

  int? placeOf(int i) {
    final t = times[i];
    if (t == null) return null;
    return 1 + times.where((other) => other != null && other < t).length;
  }

  String get resultTitle {
    if (placeOf(seat) != 1) return 'Race complete';
    return times.where((t) => t == times[seat]).length > 1
        ? 'Joint victory'
        : 'Victory';
  }

  String resultTime(int i) {
    final t = times[i];
    if (t == null) return forfeits.contains(i) ? 'FORFEIT' : 'DNF';
    return '${t.toStringAsFixed(_digits(t))} s';
  }

  /// Extra precision only for distinct crossings that look identical.
  int _digits(double t) {
    for (var digits = 3; digits < 6; digits++) {
      final label = t.toStringAsFixed(digits);
      if (!times.any(
        (v) => v != null && v != t && v.toStringAsFixed(digits) == label,
      )) {
        return digits;
      }
    }
    return 6;
  }

  double get _winning => times.whereType<double>().reduce(math.min);

  /// Seconds behind the winner, for everyone who finished and did not win.
  String? resultGap(int i) {
    final t = times[i];
    if (t == null || placeOf(i) == 1) return null;
    return '+${(t - _winning).toStringAsFixed(_digits(t))} s';
  }

  /// A second place less than one ship behind.
  static const photoSeconds =
      2 * DescentTuning.podHalfSpan / DescentTuning.cruiseSpeed;

  /// How narrowly the race was won, if it was that close. A tie is none.
  String? get photoFinish {
    final sorted = times.whereType<double>().toList()..sort();
    if (sorted.length < 2) return null;
    final margin = sorted[1] - sorted[0];
    if (margin <= 0 || margin >= photoSeconds) return null;
    return margin.toStringAsFixed(_digits(sorted[1]));
  }

  bool individualDnf = false;
  bool fairCombat = false;
  final forfeits = <int>{};
  final _retired = <int>{};
  bool get pilotFinished => _pilotFinished;
  List<RacerSetup> get roster => [
    for (int i = 0; i < count; i++)
      RacerSetup(
        pilot: PilotSpec.nami,
        callsign: nameAt(i),
        isHuman: true,
        loadout: ShipLoadout.fair(
          ShipSpec.of(i < ships.length ? ships[i] : ShipId.rov7),
        ),
      ),
  ];

  void _stage(BattleStage next) {
    if (_disposed) return;
    if (stage != next) {
      _away?.cancel();
      _away = null;
    }
    stage = next;
    if (next != BattleStage.queued) {
      _pinging?.cancel();
      _pinging = null;
    } else if (_pinging == null) {
      _pinging = Timer.periodic(const Duration(seconds: 3), (_) => _ping());
      _ping();
    }
    _syncActivity();
    changed?.call();
  }

  void _timeout(int seconds) {
    _watchdog?.cancel();
    _watchdog = Timer(
      Duration(seconds: seconds),
      () => fail('Race host timed out.'),
    );
  }

  Future<void> join(String token) async {
    if (_disposed || stage != BattleStage.connecting || _socket != null) return;
    final slow = Timer(const Duration(seconds: 4), () {
      if (_disposed) return;
      waking = true;
      changed?.call();
    });
    await _transport.wake();
    slow.cancel();
    if (_disposed || stage != BattleStage.connecting) return;
    if (waking) {
      waking = false;
      changed?.call();
    }
    // Mobile links often drop one handshake. Try again with a fresh ticket
    // before telling the pilot that the host is unavailable.
    final clock = Stopwatch()..start();
    for (var attempt = 1; ; attempt++) {
      if (await _tryJoin(token)) return;
      if (_disposed || stage != BattleStage.connecting) return;
      if (attempt >= 3 || clock.elapsed > const Duration(seconds: 15)) break;
      await Future<void>.delayed(joinRetryDelay * attempt);
      if (_disposed || stage != BattleStage.connecting) return;
    }
    fail('Race host unavailable. Check your connection and try again.');
  }

  /// False only for a network failure that is worth another attempt.
  Future<bool> _tryJoin(String token) async {
    try {
      final ticket = await _transport.ticket(token, pilotName: pilotName);
      if (_disposed || stage != BattleStage.connecting) return true;
      final socket = await _transport.open(ticket);
      if (_disposed || stage != BattleStage.connecting) {
        await socket.close();
        return true;
      }
      _timeout(12);
      _listen(socket);
      return true;
    } on TicketDenied catch (e) {
      // Busy or just restarting.
      if (e.status >= 500) return false;
      // The host answered. Repeating the same request cannot help.
      if (e.status == 409) {
        _nameTaken();
        return true;
      }
      fail(
        e.status == 412
            ? 'Update HADAL to join this race.'
            : 'Seat unavailable. Check your session or close the other game.',
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  void _listen(WebSocket socket) {
    socket.pingInterval = const Duration(seconds: 8);
    _attach(socket, socket.listen(null, cancelOnError: true));
  }

  void _attach(WebSocket socket, StreamSubscription<dynamic> incoming) {
    _socket = socket;
    _incoming = incoming
      ..onData((raw) {
        if (!identical(_socket, socket) ||
            _disposed ||
            stage == BattleStage.failed) {
          return;
        }
        try {
          final packet = jsonDecode(raw as String) as Map;
          // What the last race still sends is no answer.
          if (_kept?.isCompleted == false &&
              packet['type'] != 'rematch' &&
              packet['type'] != 'said') {
            // The rematch began before the host read this pilot's request.
            if (packet['type'] == 'start') stage = BattleStage.queued;
            _kept!.complete(true);
          }
          _final ? _afterRace(packet) : receivePacket(packet);
        } catch (_) {
          _final ? _hangUp() : fail('The race stream was interrupted.');
        }
      })
      ..onError((Object _) => _lost(socket))
      ..onDone(() => _lost(socket));
  }

  /// Hands an open connection to the next race.
  (WebSocket, StreamSubscription<dynamic>)? _release() {
    final socket = _socket, incoming = _incoming;
    if (socket == null ||
        incoming == null ||
        stage != BattleStage.finished ||
        socket.readyState != WebSocket.open) {
      return null;
    }
    _socket = null;
    _incoming = null;
    _rematch = null;
    return (socket, incoming);
  }

  /// Looks for another race on the connection of the last one. Saves a new
  /// ticket and handshake, which a mobile link often drops. False when that
  /// connection is gone, and [join] has to open a new one.
  Future<bool> continueFrom(BattleSession last) async {
    if (_disposed || stage != BattleStage.connecting) return false;
    final link = last._release();
    if (link == null) return false;
    final kept = _kept = Completer<bool>();
    lobbyEnabled = true;
    _talks = last._talks;
    _attach(link.$1, link.$2);
    _sendReady();
    final answered = await kept.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => false,
    );
    _kept = null;
    if (!answered && !_disposed) _hangUp();
    return answered;
  }

  /// Enters the race the host started for the pilots who voted for it.
  void enterRematch(BattleSession last) {
    final start = last._nextRace, link = last._release();
    if (start == null || link == null) {
      return fail('Disconnected from the race host.');
    }
    roomCode = last.roomCode;
    _talks = last._talks;
    _focused = last._focused;
    _hidden = last._hidden;
    stage = BattleStage.queued;
    _attach(link.$1, link.$2);
    receivePacket(start);
  }

  /// The race is over, so losing this connection costs nothing.
  void _hangUp() {
    final socket = _socket;
    _socket = null;
    _rematch = null;
    _releaseStream();
    socket?.close(4001);
    if (stage == BattleStage.finished) changed?.call();
  }

  void _afterRace(Map m) {
    switch (m['type']) {
      case 'rematch':
        List<int> seats(Object? list) => [
          for (final i in list as List)
            if (i is int && i >= 0 && i < count) i,
        ];
        _rematch = (
          here: seats(m['here']),
          votes: seats(m['votes']),
          left: m['left'] as int,
        );
        _sinceRematch
          ..reset()
          ..start();
      case 'said':
        _hear(m);
      case 'start':
        _nextRace = m;
      default:
        return;
    }
    if (stage == BattleStage.finished) changed?.call();
  }

  void _watchStream() {
    if (_resumeKey == null) return _timeout(8);
    _watchdog?.cancel();
    final socket = _socket!;
    _watchdog = Timer(const Duration(milliseconds: 1500), () => _lost(socket));
  }

  void _lost(WebSocket socket) {
    if (!identical(_socket, socket) ||
        _disposed ||
        stage == BattleStage.failed) {
      return;
    }
    if (_final) return _hangUp();
    if (_kept case final kept? when !kept.isCompleted) {
      kept.complete(false);
      return;
    }
    if (!_held) return fail('Disconnected from the race host.');
    _socket = null;
    rivals.reset();
    socket.close();
    _releaseStream();
    _watchdog?.cancel();
    _grace ??= Timer(
      _hold,
      () => fail(switch (stage) {
        BattleStage.queued when roomCode.isEmpty =>
          'You were away too long. Search again to find a race.',
        BattleStage.queued =>
          'You were away too long. Your place in the room is gone.',
        _ => 'You were away too long. The race went on without you.',
      }),
    );
    _syncActivity();
    neutral();
    metrics.breakWindow();
    changed?.call();
    unawaited(_rejoin());
  }

  /// Tries again every second without giving up the tries before it. On a bad
  /// link one of them may hang for long while the next gets through at once.
  Future<void> _rejoin() async {
    bool wanted() =>
        !_disposed &&
        !_hidden &&
        reconnecting &&
        _socket == null &&
        stage != BattleStage.failed;
    if (_rejoining) return;
    _rejoining = true;
    while (wanted()) {
      final refused = Completer<void>();
      _transport
          .resume(_resumeKey!)
          .then(
            (socket) {
              if (!wanted()) {
                socket.close();
                return;
              }
              _listen(socket);
              // The first one through takes the seat.
              _send({
                'type': 'back',
                'after': _received,
                if (stage == BattleStage.queued) 'lobby': 1,
              });
              // Long, because a slow link delivers the reply in one piece.
              _watchdog = Timer(
                const Duration(seconds: 5),
                () => _lost(socket),
              );
            },
            onError: (Object e) {
              if (wanted() && e is WebSocketException) {
                final status = e.httpStatusCode;
                if (status == 410) {
                  fail(switch (stage) {
                    BattleStage.queued when roomCode.isEmpty =>
                      'Your search ended while you were away. Search again.',
                    BattleStage.queued =>
                      'The room is closed, or your friends started without '
                          'you.',
                    _ => 'This race is over for you. No result recorded.',
                  });
                }
                if (status == 412) fail('Update HADAL to join this race.');
              }
              refused.complete();
            },
          );
      await Future.any([
        Future<void>.delayed(const Duration(seconds: 1)),
        refused.future.then(
          (_) => Future<void>.delayed(const Duration(milliseconds: 300)),
        ),
      ]);
    }
    _rejoining = false;
  }

  void _caughtUp() {
    if (!reconnecting) return;
    _grace?.cancel();
    _grace = null;
    recoveries++;
    _draining = true;
    if (!_final) _watchStream();
    neutral();
    _syncActivity();
    changed?.call();
  }

  /// Back in the room or search, or in the race that began there meanwhile.
  void _backInRoom() {
    _watchdog?.cancel();
    if (!reconnecting) return;
    _grace?.cancel();
    _grace = null;
    recoveries++;
  }

  void _send(Map<String, Object> packet) {
    if (!_disposed && !_final && stage != BattleStage.failed) {
      final socket = _socket;
      if (socket == null) return;
      if (socket.readyState != WebSocket.open) return _lost(socket);
      try {
        socket.add(jsonEncode(packet));
      } on StateError {
        // The control timer can fire between sink closure and stream onDone.
        _lost(socket);
      }
    }
  }

  void _sendReady() => _send({
    'type': 'ready',
    'resume': 1,
    'dnf': 1,
    'combat': 1,
    'rematch': 1,
    'search': 1,
    'say': 1,
    'v': 1,
    if (pilotName.isNotEmpty) 'name': pilotName,
    if (invite.isNotEmpty) 'invite': invite,
    if (wantsRanked) 'ranked': 1,
    'ship': ship.name,
    'left': ?_abandoned,
    if (returnOnly) 'back': 1,
  });

  /// Consume one ordered host packet from the transport or a local replay.
  void receivePacket(Map m) {
    if (_disposed || _final || stage == BattleStage.failed) return;
    switch (m['type']) {
      case 'hello':
        if (m['v'] != 1) return fail('Incompatible host.');
        lobbyEnabled = m['lobby'] == 1;
        _talks = m['say'] == 1;
        if (!lobbyEnabled && invite.isNotEmpty) {
          return fail('Friend rooms require an updated host.');
        }
        _sendReady();
      case 'pong':
        if (!_pinged.isRunning) return;
        _pinged.stop();
        _pings.add(_pinged.elapsedMilliseconds);
        if (_pings.length > 5) _pings.removeAt(0);
        if (stage == BattleStage.queued) changed?.call();
      case 'said':
        _hear(m);
        if (stage == BattleStage.queued) changed?.call();
      case 'nameTaken':
        return _nameTaken();
      case 'denied':
        fail(switch (m['why']) {
          'full' => 'This room is full.',
          'rankedLater' => rankedLater(m['left'] as int),
          'rankedClosed' =>
            'Ranked is not available right now. Quick Battle is open.',
          _ => 'Room not found. Check the code or ask for a new room.',
        });
      case 'wait':
        final minutes = ((m['seconds'] as int) / 60).ceil();
        fail(
          'You left several races before the start. '
          'Search again in $minutes ${minutes == 1 ? 'minute' : 'minutes'}.',
        );
      case 'queued':
        _backInRoom();
        if (stage == BattleStage.loading) {
          // Everyone else left before the start, so that race is forgotten.
          regrouped = true;
          _loaded = false;
          raceId = '';
        }
        _resumeKey = m['resume'] as String?;
        _hold = Duration(seconds: m['hold'] as int? ?? _hold.inSeconds);
        count = m['count'] as int;
        names = (m['names'] as List?)?.cast<String>() ?? const [];
        _abandoned = null;
        roomCode = m['room'] as String? ?? '';
        ranked = m['ranked'] == 1;
        final lapsNow = m['laps'] as int? ?? 1, duelNow = m['duel'] == true;
        if (lapsNow != laps || duelNow != duel) _readyOnReturn = false;
        laps = lapsNow;
        duel = duelNow;
        _place = m['you'] as int? ?? -1;
        _hostPlace = m['host'] as int? ?? -1;
        readySeats = {...?(m['ready'] as List?)?.cast<int>()};
        awaySeats = {...?(m['away'] as List?)?.cast<int>()};
        mayStart = m['go'] == true;
        voted = m['voted'] == true;
        votes = m['votes'] as int? ?? 0;
        waitingMs = m['wait'] as int? ?? 0;
        _startsMs = m['starts'] as int?;
        usualWait = switch (m['usual']) {
          final int ms => Duration(milliseconds: ms),
          _ => null,
        };
        _sinceQueueUpdate
          ..reset()
          ..start();
        _stage(BattleStage.queued);
        _syncReady();
      case 'over':
        fail('Your race ended while you were away.');
      case 'replaced':
        fail('Your pilot joined from another phone.');
      case 'start':
        if (m['back'] == 1 && stage == BattleStage.connecting) {
          returning = true;
          _seq = (m['seq'] as int) + 1;
          stage = BattleStage.queued;
        }
        count = m['size'] as int;
        names = (m['names'] as List?)?.cast<String>() ?? names;
        seat = m['seat'] as int;
        seed = m['seed'] as int;
        ranked = m['ranked'] == 1;
        laps = m['laps'] as int? ?? 1;
        final known = ShipId.values.asNameMap();
        ships = [for (final s in m['ships'] as List? ?? const []) ?known[s]];
        if (stage != BattleStage.queued ||
            m['v'] != 1 ||
            m['hz'] != 60 ||
            count < 2 ||
            count > 6 ||
            laps < 1 ||
            laps > 3 ||
            ships.length != count ||
            seat < 0 ||
            seat >= count) {
          return fail('Invalid race assignment.');
        }
        _resumeKey = m['resume'] as String?;
        _hold = Duration(seconds: m['hold'] as int? ?? _hold.inSeconds);
        individualDnf = m['dnf'] == 1;
        fairCombat = m['combat'] == 1;
        _staysOpen = m['rematch'] == 1;
        raceId = m['race'] as String? ?? '';
        _backInRoom();
        _timeout(65);
        _stage(BattleStage.loading);
      case 'resumed':
        final missed = [
          for (final step in m['steps'] as List)
            for (var n = step[0] as int; n > 0; n--) (step as List).sublist(1),
        ];
        if ((!reconnecting && !returning) ||
            m['v'] != 1 ||
            m['seed'] != seed ||
            m['seat'] != seat ||
            m['after'] != _received ||
            m['through'] != _received + missed.length ||
            missed.any((s) => s.length != 4 * count)) {
          return fail('Invalid recovery snapshot.');
        }
        if (!_retire(m['retired'], missed.length)) return;
        _received = m['through'] as int;
        if (missed.isNotEmpty) {
          _frames.add({
            'steps': missed,
            'retired': m['retired'],
            'tick': _received,
          });
        }
        if (stage == BattleStage.loading) {
          // The host may have missed that this phone is ready.
          if (_loaded) _send({'type': 'loaded'});
          _timeout(65);
        }
        _draining = true;
        _caughtUp();
      case 'frame':
      case 'finish':
        final steps = m['steps'] as List;
        if (!_loaded ||
            m['v'] != 1 ||
            steps.isEmpty ||
            steps.length > 3 ||
            m['tick'] != _received + steps.length ||
            reconnecting ||
            _frames.length >= 108 ||
            (m['hulls'] as List).length != count ||
            steps.any((s) => s is! List || s.length != 4 * count)) {
          return fail('Race out of sync. Return to the dock and rejoin.');
        }
        if (!_retire(m['retired'], steps.length)) return;
        if (!_finishes.accept(m, count, _retired)) {
          return fail('Invalid race results.');
        }
        _received = m['tick'] as int;
        final timing = m['ackTick'];
        final applied = timing is List && timing.length == count
            ? timing[seat]
            : null;
        metrics.received(
          (m['ack'] as List)[seat] as int,
          tick: _received,
          host: m['srv'],
          seat: seat,
          applied:
              applied is int &&
                  _focused &&
                  !_hidden &&
                  !_draining &&
                  _incoming?.isPaused != true
              ? applied
              : null,
        );
        _frames.add(m);
        _final = m['type'] == 'finish';
        if (_final) {
          _watchdog?.cancel();
        } else {
          _watchStream();
        }
        if (stage == BattleStage.loading) {
          returning = false;
          _stage(BattleStage.racing);
        }
        if (invite == 'create' &&
            !_final &&
            _received >= 720 &&
            profilePrivateSocket != null &&
            _socket != null) {
          final probe = profilePrivateSocket!;
          profilePrivateSocket = null;
          probe(_socket!);
        }
        // A single socket burst can span multiple paints. Apply backpressure
        // before the hard limit, preserving every authoritative step.
        if (!_final && _frames.length >= 80 && !_disposed) {
          _incoming!.pause();
          playbackPauses++;
          _timeout(5);
        }
        if (_final) _syncActivity();
      case 'void':
        fail(switch (m['reason']) {
          'restart' => 'Host restarting. Race cancelled without penalty.',
          'disconnected' => 'A pilot disconnected. Race cancelled.',
          'timeout' ||
          'loading timeout' => 'Race timed out. No result recorded.',
          _ => 'Race cancelled. No result recorded.',
        });
    }
  }

  /// Checks and remembers who left within the next [steps] steps.
  bool _retire(Object? departures, int steps) {
    for (final out in (departures as List? ?? const [])) {
      if (!individualDnf ||
          out is! List ||
          out.length != 3 ||
          out[0] is! int ||
          out[0] < 0 ||
          out[0] >= steps ||
          out[1] is! int ||
          out[1] < 0 ||
          out[1] >= count ||
          out[1] == seat ||
          out[2] is! bool ||
          !_retired.add(out[1])) {
        fail('Invalid race departure.');
        return false;
      }
    }
    return true;
  }

  bool get courseReady => _loaded;
  void loaded() {
    if (_loaded || stage != BattleStage.loading || _disposed) return;
    _loaded = true;
    scheduleMicrotask(() {
      if (!_disposed && stage == BattleStage.loading) changed?.call();
    });
    _send({'type': 'loaded'});
  }

  void neutral() {
    preview.reset();
    steer = climb = 0;
    knife = false;
    taps = 0;
    move = null;
    _sendControls();
  }

  // Sample held controls even while the raster thread misses a vsync.
  void _sendControls() {
    if (!_final &&
        !_disposed &&
        stage == BattleStage.racing &&
        _controls?.isActive == true) {
      metrics.sent(++_seq);
      _sentSteer = steer;
      _sentClimb = climb;
      _send({
        'type': 'input',
        'seq': _seq,
        'steer': _wire(steer),
        'climb': _wire(climb),
        'buttons': taps | (knife ? 16 : 0),
        if (move != null) 'move': move!.index,
      });
      taps = 0;
      move = null;
    }
  }

  /// Finer than a thumb can steer. The host sends each control to everyone,
  /// and all digits of a double would be most of that traffic.
  static double _wire(double control) => (control * 1000).round() / 1000;

  /// Apply one host-confirmed tick, also used by offline rendering replays.
  static void stepConfirmed(RaceSim sim, List input) {
    for (final r in sim.racers) {
      final i = 4 * r.index;
      r.steer = (input[i] as num).toDouble();
      r.climb = (input[i + 1] as num).toDouble();
      final flags = input[i + 2] as int;
      r.boostPressed = flags & 1 != 0;
      r.rollPressed = flags & 2 != 0;
      r.itemPressed = flags & 4 != 0;
      r.specialPressed = flags & 8 != 0;
      r.knifeHeld = flags & 16 != 0;
      final skill = input[i + 3] as int;
      r.requestedMove = skill < 0 ? null : FlightMove.values[skill];
    }
    sim.step();
  }

  double advance(double seconds, RaceSim sim, void Function() effects) {
    if (stage != BattleStage.racing || _disposed) return 0;
    // The timer repeats held controls. A new stick direction leaves at once.
    if (taps != 0 ||
        move != null ||
        (steer - _sentSteer).abs() > .06 ||
        (climb - _sentClimb).abs() > .06) {
      _sendControls();
    }
    // The host sends three ticks at once. Prime one extra packet, then
    // play at the display cadence instead of repaying every network stall
    // as a single jump on the next packet.
    final available = _received - sim.ticks;
    if (available <= 12) _draining = false;
    metrics.maxBuffered = math.max(metrics.maxBuffered, available);
    if (_clock.playing && available == 0 && !_final) metrics.starvedFrames++;
    final view = 1 + _clock.remainder(false, gliding: true) / RaceSim.dt;
    var budget = _clock.budget(
      seconds,
      available,
      _final,
      glide:
          _focused &&
          !_hidden &&
          !reconnecting &&
          available <= 0 &&
          _mayGlide(sim) &&
          !_blocked(sim, view),
      target: reconnecting || _draining ? null : metrics.playbackTarget,
      playedTick: sim.ticks,
    );
    if (!_clock.playing) return 0;
    if (_frames.isNotEmpty && budget > 0) metrics.stepped();
    // A long absence is caught up as fast as the phone can, frame by frame.
    final rush = Stopwatch();
    if (_draining && available > 60) rush.start();
    while (_frames.isNotEmpty &&
        (budget-- > 0 ||
            (rush.isRunning &&
                rush.elapsedMilliseconds < 8 &&
                _received - sim.ticks > 12))) {
      final packet = _frames.first;
      final steps = packet['steps'] as List;
      for (final out in (packet['retired'] as List? ?? const [])) {
        if (out[0] != _offset) continue;
        sim.retirePilot(out[1]);
        if (out[2]) forfeits.add(out[1]);
      }
      final input = steps[_offset++] as List;
      stepConfirmed(sim, input);
      rivals.observeStep(sim);
      // Nobody needs to hear what happened while they were away.
      if (!_draining || _received - sim.ticks <= 60) effects();
      _clock.played();
      if (_offset == steps.length) {
        _offset = 0;
        _frames.removeFirst();
        metrics.played(packet['tick'] as int);
        if (packet['hulls'] != null) _correct(sim, packet);
      }
    }
    if (_frames.length <= 20 && _incoming?.isPaused == true) {
      _incoming!.resume();
      _watchStream();
    }
    final remainder = _clock.remainder(
      _frames.isEmpty && !_final,
      gliding: !_final && _mayGlide(sim),
    );
    if (_focused && !_hidden && !_final && sim.phase == RacePhase.racing) {
      metrics.shown(sim.ticks + remainder / RaceSim.dt);
    }
    if (_focused && !_hidden && !reconnecting && !_final && !_draining) {
      rivals.update(sim, seconds, remainder / RaceSim.dt);
    } else {
      rivals.reset();
    }
    if (_controls?.isActive == true && !_draining && available <= 12) {
      final sent = steer == _sentSteer && climb == _sentClimb;
      preview.update(sim, seconds, sent ? _seq : _seq + 1, steer, climb);
    } else {
      preview.reset();
    }
    return remainder;
  }

  /// A stunned or broken hull still drifts, so it may glide like any other.
  static bool _mayGlide(RaceSim sim) {
    final me = sim.viewPilot;
    if (me == null ||
        sim.phase != RacePhase.racing ||
        me.finished ||
        me.eliminated ||
        me.rescueTimer > 0) {
      return false;
    }
    // A blink or rescue is not a direction of travel.
    return !sim.racers.any(
      (r) => (r.y - r.prevY).abs() > 45 || (r.x - r.prevX).abs() > 45,
    );
  }

  /// Stop short of a wall. Only the host decides whether it was hit.
  static bool _blocked(RaceSim sim, double view) {
    final r = sim.viewPilot!;
    double at(double from, double to) => from + (to - from) * view;
    return sim.track.solidAt(
      at(r.prevX, r.x),
      at(r.prevY, r.y),
      at(r.prevH, r.h),
    );
  }

  void _correct(RaceSim sim, Map frame) {
    agreement.check(sim, frame);
    preview.acknowledge((frame['ack'] as List)[seat] as int);
    final hulls = frame['hulls'] as List;
    for (final r in sim.racers) {
      final row = hulls[r.index] as List;
      double value(int i) => (row[i] as num).toDouble();
      r.x = value(0);
      r.y = value(1);
      r.h = value(2);
      r.vx = value(3);
      r.vy = value(4);
      r.vh = value(5);
      r.hull = value(6);
      r.boostMeter = value(7);
      r.boostTimer = value(8);
      r.item = row[9] == null ? null : PowerUp.values.byName(row[9] as String);
      r.special = value(10);
      r.specialTimer = value(11);
      r.aegisTimer = value(12);
      r.stunTimer = value(14);
      r.finishTime = (row[15] as num?)?.toDouble();
    }
    final standings = (frame['order'] as List).cast<int>();
    if (!_pilotFinished && sim.racers[seat].finished) {
      _pilotFinished = true;
      _syncActivity();
    }
    for (var i = 0; i < count; i++) {
      sim.order[i] = standings[i];
    }
    sim.applyPlaces();
    if (frame['type'] == 'finish') {
      order = standings;
      times = [for (final r in sim.racers) r.finishTime];
      counts = RaceCounts.parse(frame['stats'], count);
      // One small diagnostic per finished race. Hosts may ignore it.
      _tell({
        'type': 'timing',
        'ms': {...metrics.timing.summary(), ...agreement.summary()},
      });
      if (!_staysOpen) _hangUp();
      _stage(BattleStage.finished);
    }
  }

  /// Talks to the host after the race, when a lost message costs nothing.
  void _tell(Map<String, Object> packet) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) return;
    try {
      socket.add(jsonEncode(packet));
    } on StateError {
      // The result is already confirmed.
    }
  }

  /// Stops listening, but reads on until the connection is closed. Unread
  /// data makes the system reset the connection, and the last message to the
  /// host, that this pilot leaves, would be lost with it.
  void _releaseStream() {
    final incoming = _incoming;
    _incoming = null;
    if (incoming == null) return;
    incoming
      ..onData(null)
      ..onDone(null)
      ..onError((_) {});
    if (incoming.isPaused) incoming.resume();
  }

  void fail(String reason) {
    if (_disposed ||
        stage == BattleStage.failed ||
        stage == BattleStage.finished) {
      return;
    }
    _grace?.cancel();
    _grace = null;
    _watchdog?.cancel();
    _frames.clear();
    forfeits.clear();
    _resumeKey = null;
    _pilotFinished = false;
    error = reason;
    _controls?.cancel();
    _stage(BattleStage.failed);
    rivals.reset();
    _socket?.close(individualDnf ? 4002 : 4001);
    _releaseStream();
  }

  void forfeit() {
    if (_disposed) return;
    if (individualDnf && stage == BattleStage.racing) {
      _send({'type': 'forfeit'});
    }
    dispose();
  }

  void dispose() {
    if (_disposed) return;
    rivals.reset();
    preview.reset();
    if (!_final) _abandoned = _resumeKey ?? _abandoned;
    _disposed = true;
    _grace?.cancel();
    _grace = null;
    _away?.cancel();
    _controls?.cancel();
    _pinging?.cancel();
    changed = null;
    _watchdog?.cancel();
    _socket?.close(4001);
    _releaseStream();
    _frames.clear();
  }
}
