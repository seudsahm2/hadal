import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'battle_room.dart';
import 'race_record.dart';
import 'race_store.dart';
import 'seat_tickets.dart';
import 'race_timing.dart';
import 'package:hadal/core/new_uuid.dart';
import 'package:hadal/features/multiplayer/domain/pilot_name.dart';

// One capability per verified seat. Never accepted for matchmaking or a
// different race. The rolling history is shared by the whole room.
class _Seat {
  _Seat(this.room, this.key);
  final BattleRoom room;
  String key;
  int? expires;
  bool upgrading = false;
}

typedef _Snapshot = ({int tick, String wire});

/// Pilots of a finished race who are still connected and may race again.
class _Rematch {
  _Rematch(this.until);
  final int until;

  /// Pilot and seat in the finished race, which is how the others know them.
  final here = <String, int>{};
  final votes = <String>{};
}

/// Development-only transport on loopback. The CLI requires tickets by
/// default. The offline constructor is reserved for local protocol tests.
class LocalRaceHost {
  // Independent messages keep handshake data out of later payload contexts.
  static const _compression = CompressionOptions(
    clientNoContextTakeover: true,
    serverNoContextTakeover: true,
  );
  LocalRaceHost.offlineTest({
    this.course,
    Iterable<WebSocket> peers = const [],
    this.outbox,
  }) : _tickets = null,
       previewAccess = '' {
    for (final peer in peers) {
      _listen('socket-${++_serial}', peer);
    }
  }
  LocalRaceHost.authenticated(
    SeatTickets tickets, {
    String access = '',
    this.outbox,
  }) : course = null,
       _tickets = tickets,
       previewAccess = access;

  /// Where results go. Without one, races are played but not saved.
  final RaceOutbox? outbox;
  final _matches = <BattleRoom, ({String id, String mode})>{};

  /// A fixed seed and time limit make tests repeatable. Real courses are
  /// always random.
  final int? course;
  double timeLimit = BattleRoom.timeLimit;
  final String previewAccess;
  final SeatTickets? _tickets;
  final _clock = Stopwatch();
  final _clients = <String, WebSocket>{};
  final _capable = <String>{};
  final _dnfCapable = <String>{};
  final _combatCapable = <String>{};
  final _rematchCapable = <String>{};
  final _rematches = <BattleRoom, _Rematch>{};

  /// Long enough to read the results, short enough to free the connection.
  static const rematchSeconds = 30;
  final _seats = <String, _Seat>{};
  final _history = <BattleRoom, Queue<_Snapshot>>{};
  // Opt-in diagnostics for the private preview. No identities or keys.
  void Function(String)? recoveryTrace;

  // Opt-in stage timing for the private preview. Seats and numbers only.
  void Function(String)? timingTrace;
  final _mono = Stopwatch()..start();
  final _timing = <BattleRoom, HostTiming>{};
  final _awaiting = <String, String>{};
  void _trace(BattleRoom room, String event) {
    recoveryTrace?.call('hostTick=$_ticks raceTick=${room.sim.ticks} $event');
  }

  String _key() =>
      base64UrlEncode(List.generate(32, (_) => _random.nextInt(256)));
  final _rooms = <BattleRoom>[];
  final _loading = <BattleRoom, int>{};
  final _loaded = <String>{};
  final _ready = <String>{};
  final _queue = BattleQueue();
  final _friends = <String, List<String>>{};
  final _names = <String, String>{};
  final _private = <String, String>{};
  final _random = math.Random.secure();
  final _lastVote = <String, int>{};
  int _serial = 0, _ticks = 0;
  HttpServer? _server;
  Future<void>? _shutdown;
  bool _stopping = false;
  Timer? _timer;
  int get port => _server!.port;
  Future<void> start({
    int port = 0,
    bool manual = false,
    InternetAddress? address,
  }) async {
    if (_stopping || _server != null) throw StateError('Use a fresh host');
    final server = await HttpServer.bind(
      address ?? InternetAddress.loopbackIPv4,
      port,
    );
    if (_stopping) {
      await server.close(force: true);
      return;
    }
    _server = server;
    server.listen(_connect);
    if (!manual) {
      _clock.start();
      _timer = Timer.periodic(const Duration(milliseconds: 8), (_) {
        final target = _clock.elapsedMicroseconds * 60 ~/ 1000000;
        final late = _clock.elapsedMicroseconds - (_ticks + 1) * 1000000 ~/ 60;
        if (late >= 0) {
          for (final timing in _timing.values) {
            timing.lateness(late);
          }
        }
        for (var i = 0; _ticks < target && i < 6; i++) {
          step();
        }
      });
    }
  }

  Future<void> _reply(HttpRequest req, int status, [String? ticket]) async {
    req.response.statusCode = status;
    req.response.headers.set('cache-control', 'no-store');
    if (ticket != null) {
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode({'ticket': ticket, 'ttlMs': SeatTickets.lifetimeMs, 'v': 1}),
      );
    }
    await req.response.close();
  }

  Future<void> _connect(HttpRequest req) async {
    try {
      await _accept(req);
    } catch (_) {
      // A cancelled handshake must not crash another pilot's room.
      try {
        await _reply(req, 503);
      } catch (_) {}
    }
  }

  Future<void> _accept(HttpRequest req) async {
    if (_stopping) return _reply(req, 503);
    // Wakes a sleeping cloud host and answers its health check.
    if (req.uri.path == '/health' && req.method != 'POST') {
      return _reply(req, 200);
    }
    if (previewAccess.isNotEmpty &&
        (req.headers.value('x-shelf-preview') != previewAccess ||
            req.headers.value('x-forwarded-proto') != 'https' ||
            (_clients.length >= 12 && req.uri.path != '/resume'))) {
      return _reply(req, 403);
    }
    if (req.uri.hasQuery || req.headers['origin'] != null) {
      return _reply(req, 403);
    }
    final gate = _tickets;
    if (gate != null &&
        req.headers.value('x-hadal-build') != SeatTickets.build) {
      return _reply(req, 412);
    }
    final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
    final bearer = auth.startsWith('Bearer ') ? auth.substring(7) : '';
    if (gate != null &&
        req.uri.path == '/resume' &&
        WebSocketTransformer.isUpgradeRequest(req)) {
      return _resume(req, bearer);
    }
    if (gate != null && req.uri.path == '/ticket' && req.method == 'POST') {
      var name = '';
      if (gate.reserve != null) {
        final encoded = req.headers.value('x-hadal-name');
        if (encoded == null) return _reply(req, 412);
        if (encoded.length > 80) return _reply(req, 400);
        try {
          name = utf8.decode(base64Url.decode(encoded));
        } on FormatException {
          return _reply(req, 400);
        }
        if (!validPilotName(name)) return _reply(req, 409);
        if (_names.values.any((n) => n.toUpperCase() == name.toUpperCase())) {
          return _reply(req, 409);
        }
      }
      String? ticket;
      try {
        ticket = await gate.issue(bearer, name: name);
      } on NameTaken {
        return _reply(req, 409);
      }
      return _reply(req, ticket == null ? 401 : 200, ticket);
    }
    if (req.uri.path != '/battle' ||
        !WebSocketTransformer.isUpgradeRequest(req)) {
      return _reply(req, 404);
    }
    final id = gate == null ? 'socket-${++_serial}' : gate.claim(bearer);
    if (id == null) return _reply(req, 401);
    late final WebSocket ws;
    try {
      ws = await WebSocketTransformer.upgrade(
        req,
        compression: _compression,
        maxPayloadLength: 4096,
      );
    } catch (_) {
      gate?.release(id);
      rethrow;
    }
    _traceUpgrade(req);
    _listen(id, ws);
  }

  Future<void> _resume(HttpRequest req, String key) async {
    final after = int.tryParse(req.headers.value('x-hadal-tick') ?? '');
    final id = _seats.keys.where((id) => _seats[id]!.key == key).firstOrNull;
    if (id == null || after == null || after <= 0 || after % 3 != 0) {
      return _reply(req, 401);
    }
    final seat = _seats[id]!;
    final history = _history[seat.room];
    bool valid() =>
        identical(_seats[id], seat) &&
        seat.key == key &&
        (seat.expires == null || _ticks < seat.expires!) &&
        history != null &&
        history.isNotEmpty &&
        after >= history.first.tick - 3 &&
        after <= history.last.tick;
    if (seat.upgrading || !valid()) return _reply(req, 409);
    seat.upgrading = true;
    try {
      final ws = await WebSocketTransformer.upgrade(
        req,
        compression: _compression,
        maxPayloadLength: 4096,
      );
      if (!valid()) {
        await ws.close(WebSocketStatus.policyViolation);
        return;
      }
      final old = _clients[id];
      seat.room.neutralize(id);
      seat.expires = null;
      seat.key = _key();
      _traceUpgrade(req);
      _listen(id, ws, resumed: true);
      old?.close();
      ws.add(
        jsonEncode({
          'type': 'resumed',
          'v': 1,
          'resume': seat.key,
          'seat': seat.room.members.indexOf(id),
          'seed': seat.room.sim.seed,
          'after': after,
          'through': history!.last.tick,
        }),
      );
      for (final snapshot in history) {
        if (snapshot.tick > after) ws.add(snapshot.wire);
      }
      _trace(
        seat.room,
        'resumed seat=${seat.room.members.indexOf(id)} after=$after through=${history.last.tick} replaced=${old != null}',
      );
      if (seat.room.finished) {
        _forgetSeat(id);
        _offerRematch(seat.room, id);
      }
    } finally {
      seat.upgrading = false;
    }
  }

  void _traceUpgrade(HttpRequest req) {
    if (recoveryTrace == null) return;
    final extensions = req.response.headers['sec-websocket-extensions'];
    recoveryTrace?.call(
      'socket deflate=${extensions?.join(',').contains('permessage-deflate') == true}',
    );
  }

  void _listen(String id, WebSocket ws, {bool resumed = false}) {
    if (_stopping) {
      _tickets?.release(id);
      ws.close(WebSocketStatus.goingAway);
      return;
    }
    _clients[id] = ws;
    ws.pingInterval = const Duration(seconds: 10);
    final deadline = Timer(const Duration(seconds: 10), () {
      if (identical(ws, _clients[id]) && !_ready.contains(id)) {
        _leave(id, ws);
        ws.close(WebSocketStatus.policyViolation, 'Ready timeout');
      }
    });
    if (resumed) {
      deadline.cancel();
    } else {
      ws.add(jsonEncode({'type': 'hello', 'v': 1, 'lobby': 1}));
    }
    ws.listen(
      (data) {
        if (_stopping || !identical(ws, _clients[id])) return;
        if (data is! String || data.length > 512) return;
        Object? message;
        try {
          message = jsonDecode(data);
        } on FormatException {
          return;
        }
        if (message is! Map) return;
        if (message['type'] == 'ready' && message['v'] == 1 && _ready.add(id)) {
          if (_tickets != null && message['resume'] == 1) _capable.add(id);
          if (message['dnf'] == 1) _dnfCapable.add(id);
          if (message['combat'] == 1) _combatCapable.add(id);
          if (message['rematch'] == 1) _rematchCapable.add(id);
          deadline.cancel();
          // Looking for another race on the same connection.
          _leaveRematch(id);
          _join(id, message);
        } else if (message['type'] == 'startNow' &&
            _ready.contains(id) &&
            _ticks - (_lastVote[id] ?? -60) >= 12) {
          _lastVote[id] = _ticks;
          final code = _private[id];
          if (code != null) {
            final group = _friends[code];
            if (group != null && group.length >= 2 && group.first == id) {
              _friends.remove(code);
              for (final member in group) {
                _private.remove(member);
              }
              _start(group, mode: 'private');
            }
          } else if (_queue.waiting.contains(id)) {
            _queue.vote(id);
            _notifyQueue();
          }
        } else if (message['type'] == 'loaded' &&
            _loading.keys.any((room) => room.members.contains(id))) {
          _loaded.add(id);
        } else if (message['type'] == 'forfeit') {
          // Only the sender can leave. Never accept a seat from the wire.
          if (_rooms.any(
            (r) => r.individualDnf && r.sim.ticks >= 3 && r.participating(id),
          )) {
            _leave(id, ws, explicit: true);
            ws.close(4001);
          }
        } else if (message['type'] == 'rematch') {
          _voteRematch(id, message['want'] == true);
        } else if (message['type'] == 'timing') {
          // Once per finished race, only when the host asked for it.
          final label = _awaiting.remove(id);
          final report = HostTiming.clientReport(message['ms']);
          if (label != null && report != null) {
            timingTrace?.call('$label $report');
          }
        } else if (message['type'] == 'input') {
          for (final room in _rooms) {
            if (room.participating(id)) {
              if (room.accept(id, message)) {
                _timing[room]?.input(
                  room.members.indexOf(id),
                  _mono.elapsedMicroseconds,
                );
              }
              break;
            }
          }
        }
      },
      onDone: () {
        deadline.cancel();
        _leave(id, ws);
      },
      onError: (Object _) {
        deadline.cancel();
        _leave(id, ws);
      },
      cancelOnError: true,
    );
  }

  void _join(String id, Map message) {
    final requested = _tickets?.nameFor(id) ?? message['name'];
    if (requested is String &&
        requested.isNotEmpty &&
        (!validPilotName(requested) ||
            // A pilot who races again still holds the name.
            _names.entries.any(
              (n) =>
                  n.key != id &&
                  n.value.toUpperCase() == requested.toUpperCase(),
            ))) {
      _clients[id]?.add(jsonEncode({'type': 'nameTaken'}));
      _clients[id]?.close();
      return;
    }
    _names[id] = requested is String && validPilotName(requested)
        ? requested
        : '';
    final invite = message['invite'];
    if (invite == null) {
      _queue.join(id, _ticks * 1000 ~/ 60);
      _notifyQueue();
      return;
    }
    var code = invite is String ? invite : '';
    if (code == 'create') {
      const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
      do {
        code = List.generate(
          6,
          (_) => chars[_random.nextInt(chars.length)],
        ).join();
      } while (_friends.containsKey(code));
      _friends[code] = [];
    }
    final group = _friends[code];
    if (group == null || group.length >= 6) {
      _clients[id]?.add(jsonEncode({'type': 'denied'}));
      _clients[id]?.close();
      return;
    }
    group.add(id);
    _private[id] = code;
    _notifyQueue(code);
  }

  List<String> _roster(List<String> seats) {
    return List.generate(seats.length, (i) {
      var name = _names[seats[i]] ?? '';
      if (name.isEmpty) name = 'P${i + 1}';
      return name;
    });
  }

  void _notifyQueue([String? code]) {
    final seats = code == null
        ? _queue.waiting.take(6).toList()
        : _friends[code]!;
    final names = _roster(seats);
    for (final id in seats) {
      _clients[id]?.add(
        jsonEncode({
          'type': 'queued',
          'count': seats.length,
          'names': names,
          if (code != null) ...{
            'room': code,
            'host': id == seats.first,
          } else ...{
            'wait': _queue.wait(_ticks * 1000 ~/ 60),
            'votes': _queue.votes.length,
            'voted': _queue.votes.contains(id),
          },
        }),
      );
    }
  }

  void _forgetSeat(String id) {
    final room = _seats.remove(id)?.room;
    if (room != null &&
        !room.members.any((member) => _seats[member]?.room == room)) {
      _history.remove(room);
    }
    if (!_clients.containsKey(id)) {
      _names.remove(id);
      _tickets?.release(id);
      _ready.remove(id);
      _capable.remove(id);
      _dnfCapable.remove(id);
      _combatCapable.remove(id);
      _rematchCapable.remove(id);
      _lastVote.remove(id);
      _awaiting.remove(id);
    }
  }

  void _leave(String id, WebSocket socket, {bool explicit = false}) {
    if (_stopping) return;
    if (!identical(socket, _clients[id])) return;
    _clients.remove(id);
    _awaiting.remove(id);
    final seat = _seats[id];
    if (seat != null &&
        !explicit &&
        socket.closeCode != 4001 &&
        socket.closeCode != 4002 &&
        _rooms.contains(seat.room) &&
        seat.room.sim.ticks >= 3) {
      seat.room.neutralize(id);
      _timing[seat.room]?.detach(seat.room.members.indexOf(id));
      seat.expires = _ticks + 300;
      _trace(
        seat.room,
        'detached seat=${seat.room.members.indexOf(id)} expires=${seat.expires}',
      );
      return;
    }
    _capable.remove(id);
    _dnfCapable.remove(id);
    _combatCapable.remove(id);
    _rematchCapable.remove(id);
    _leaveRematch(id);
    _names.remove(id);
    _lastVote.remove(id);
    final code = _private.remove(id);
    if (code != null) {
      final group = _friends[code]!..remove(id);
      if (group.isEmpty) {
        _friends.remove(code);
      } else {
        _notifyQueue(code);
      }
    }
    _tickets?.release(id);
    final before = _queue.length;
    _queue.cancel(id);
    if (_queue.length != before) _notifyQueue();
    _ready.remove(id);
    for (final room in _rooms.toList()) {
      if (room.participating(id)) {
        _depart(room, id, forfeit: explicit || socket.closeCode == 4001);
      }
    }
  }

  void _depart(BattleRoom room, String id, {required bool forfeit}) {
    if (!room.individualDnf || room.sim.ticks < 3) {
      _end(room, 'disconnected');
      return;
    }
    room.depart(id, forfeit: forfeit);
    _loaded.remove(id);
    _forgetSeat(id);
    _trace(room, 'departed seat=${room.members.indexOf(id)} forfeit=$forfeit');
    // A pilot who already finished keeps the result after everyone has left.
    if (room.empty && !room.sim.racers.any((r) => r.finished)) {
      _end(room, 'disconnected');
    }
  }

  /// Pilots who finished in time keep their result. The rest are placed as
  /// lost, and the race ends normally on the next step.
  void _expire(BattleRoom room) {
    if (!room.individualDnf || !room.sim.racers.any((r) => r.finished)) {
      _end(room, 'timeout');
      return;
    }
    for (final (seat, id) in room.members.indexed) {
      if (room.sim.racers[seat].finished || !room.participating(id)) continue;
      _cancelFor(id, 'timeout');
      _depart(room, id, forfeit: false);
      _ready.remove(id);
    }
  }

  void _cancelFor(String id, String reason) {
    try {
      _clients[id]?.add(jsonEncode({'type': 'void', 'reason': reason}));
    } on StateError {
      // A closed peer must not affect the other seats.
    }
  }

  void _end(BattleRoom room, String? reason) {
    if (!_rooms.remove(room)) return;
    final match = _matches.remove(room);
    if (match != null) {
      outbox?.add(
        reason == null
            ? RaceRecord.finished(match.id, room, mode: match.mode)
            : RaceRecord.cancelled(
                match.id,
                room,
                mode: match.mode,
                reason: reason,
              ),
      );
    }
    _trace(room, 'end=${reason ?? "finish"} order=${room.sim.order.join(",")}');
    _loading.remove(room);
    final timing = _timing.remove(room);
    if (timing != null && reason == null && timingTrace != null) {
      final race = 'timing course=${room.sim.seed}';
      timingTrace?.call('$race host ${jsonEncode(timing.summary())}');
      for (var i = 0; i < room.members.length; i++) {
        // Include a pilot who is reconnecting while the race ends.
        final id = room.members[i];
        if (_clients.containsKey(id) || _seats.containsKey(id)) {
          _awaiting[id] = '$race seat=$i';
        }
      }
    }
    for (final id in room.members) {
      if (!room.participating(id)) continue;
      _loaded.remove(id);
      if (reason != null || _clients.containsKey(id)) _forgetSeat(id);
      if (reason != null) _cancelFor(id, reason);
      _ready.remove(id);
      if (reason == null) _offerRematch(room, id);
    }
  }

  /// Also reached by a pilot who reconnects just after the finish.
  void _offerRematch(BattleRoom room, String id) {
    if (!_rematchCapable.contains(id) || !_clients.containsKey(id)) return;
    final offer = _rematches[room] ??= _Rematch(_ticks + rematchSeconds * 60);
    offer.here[id] = room.members.indexOf(id);
    // Once everyone is in, one message is enough.
    _changedRematches.add(room);
  }

  final _changedRematches = <BattleRoom>{};

  void _voteRematch(String id, bool want) {
    for (final MapEntry(key: room, value: offer) in _rematches.entries) {
      if (!offer.here.containsKey(id)) continue;
      if (want ? offer.votes.add(id) : offer.votes.remove(id)) {
        _changedRematches.add(room);
      }
      return;
    }
  }

  void _leaveRematch(String id) {
    for (final MapEntry(key: room, value: offer) in _rematches.entries) {
      if (offer.here.remove(id) == null) continue;
      offer.votes.remove(id);
      _changedRematches.add(room);
      return;
    }
  }

  /// Starts as soon as everyone still here agrees, or with those who agreed
  /// when the time is up. The others get their connection closed.
  void _settleRematches() {
    for (final MapEntry(key: room, value: offer)
        in _rematches.entries.toList()) {
      final over = _ticks >= offer.until;
      final agreed =
          offer.votes.length >= 2 &&
          (over || offer.votes.length == offer.here.length);
      if (agreed || over || offer.here.isEmpty) {
        _rematches.remove(room);
        final seats = agreed ? offer.votes.toList() : const <String>[];
        for (final id in offer.here.keys) {
          if (seats.contains(id)) continue;
          final socket = _clients[id]!;
          _leave(id, socket);
          socket.close(WebSocketStatus.normalClosure);
        }
        if (agreed) {
          _ready.addAll(seats);
          // Rivals who arrange their own race must not climb public records.
          _start(seats, mode: 'private');
        }
      } else if (_changedRematches.contains(room)) {
        final state = jsonEncode({
          'type': 'rematch',
          'here': offer.here.values.toList(),
          'votes': [for (final id in offer.votes) offer.here[id]],
          'left': (offer.until - _ticks) * 1000 ~/ 60,
        });
        for (final id in offer.here.keys) {
          _clients[id]?.add(state);
        }
      }
    }
    _changedRematches.clear();
  }

  void _start(List<String> seats, {String mode = 'quick'}) {
    final room = BattleRoom(
      seats,
      seed: course ?? _random.nextInt(1 << 30),
      fairCombat: seats.every(_combatCapable.contains),
    )..individualDnf = seats.every(_dnfCapable.contains);
    _rooms.add(room);
    _timing[room] = HostTiming(room.members.length);
    if (outbox != null) {
      room.recordReplay();
      _matches[room] = (id: newUuid(), mode: mode);
    }
    _loading[room] = _ticks;
    final names = _roster(room.members);
    _trace(
      room,
      'start seats=${names.length} capable=${room.members.where(_capable.contains).length}',
    );
    for (var i = 0; i < room.members.length; i++) {
      final id = room.members[i];
      if (_capable.contains(id)) {
        _seats[id] = _Seat(room, _key());
        _history.putIfAbsent(room, Queue<_Snapshot>.new);
      }
      _clients[room.members[i]]?.add(
        jsonEncode({
          'type': 'start',
          if (room.individualDnf) 'dnf': 1,
          if (room.sim.fairCombat) 'combat': 1,
          if (_rematchCapable.contains(id)) 'rematch': 1,
          'race': ?_matches[room]?.id,
          if (_seats.containsKey(id)) 'resume': _seats[id]!.key,
          'seat': i,
          'size': room.members.length,
          'names': names,
          'seed': room.sim.seed,
          'hz': 60,
          'v': 1,
        }),
      );
    }
  }

  void step() {
    if (_stopping) return;
    _ticks++;
    for (final id in _seats.keys.toList()) {
      final seat = _seats[id];
      if (seat == null || seat.expires == null || seat.expires! > _ticks) {
        continue;
      }
      if (seat.room.finished) {
        _forgetSeat(id);
      } else {
        _depart(seat.room, id, forfeit: false);
      }
    }
    final seats = _queue.take(_ticks * 1000 ~/ 60);
    if (seats.isNotEmpty) {
      _start(seats);
      _notifyQueue();
    }
    for (final room in _rooms.toList()) {
      final pending = _loading[room];
      if (pending != null) {
        if (!room.members.every(_loaded.contains)) {
          if (_ticks - pending >= 60 * 60) _end(room, 'loading timeout');
          continue;
        }
        _loading.remove(room);
      }
      room.step();
      if (room.sim.ticks % 3 == 0 || room.finished) {
        final timing = _timing[room]!;
        final began = _mono.elapsedMicroseconds;
        final frame = jsonEncode({
          ...room.takeFrame(includeTiming: true),
          'srv': [began, timing.arrived],
        });
        timing.frame(_mono.elapsedMicroseconds - began, frame.length);
        final history = _history[room];
        if (history != null) {
          history.add((tick: room.sim.ticks, wire: frame));
          if (history.length > 100) history.removeFirst();
        }
        for (final id in room.members) {
          if (room.participating(id)) _clients[id]?.add(frame);
        }
      }
      if (room.finished) {
        _end(room, null);
      } else if (room.sim.time > timeLimit) {
        _expire(room);
      }
    }
    _settleRematches();
  }

  void stopOnSignal() {
    for (final signal in [
      ProcessSignal.sigint,
      if (!Platform.isWindows) ProcessSignal.sigterm,
    ]) {
      signal.watch().listen((_) async {
        await stop();
        exit(0);
      });
    }
  }

  Future<void> stop() => _shutdown ??= _stop();

  Future<void> _stop() async {
    _stopping = true;
    _timer?.cancel();
    _clock.stop();
    // Remove unfinished rooms before closing any peer. A shutdown is never
    // an individual departure. Completed races already left the room list.
    for (final room in _rooms.toList()) {
      _end(room, 'restart');
    }
    for (final id in _seats.keys.toList()) {
      _forgetSeat(id);
    }
    final sockets = _clients.values.toList();
    for (final id in _clients.keys) {
      _tickets?.release(id);
    }
    _clients.clear();
    await Future.wait(
      sockets.map((socket) async {
        try {
          await socket
              .close(WebSocketStatus.goingAway)
              .timeout(const Duration(seconds: 2));
        } catch (_) {
          // A stalled peer cannot hold the other rooms open.
        }
      }),
    );
    await _server?.close(force: true);
    await outbox?.close(const Duration(seconds: 8));
  }
}

Future<void> main() async {
  final host = LocalRaceHost.authenticated(
    SeatTickets(
      ProjectAuth.local().verify,
      reserve: ProjectAuth.local().reserve,
    ),
  );
  await host.start(port: 8787);
  host.stopOnSignal();
  stdout.writeln(
    'Local HADAL simulation listening at ws://127.0.0.1:${host.port}/battle',
  );
}
