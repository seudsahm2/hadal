import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'battle_room.dart';
import 'friend_rooms.dart';
import 'problem_log.dart';
import 'race_record.dart';
import 'race_store.dart';
import 'seat_tickets.dart';
import 'race_timing.dart';
import 'package:hadal/core/new_uuid.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/multiplayer/domain/pilot_name.dart';
import 'package:hadal/features/multiplayer/domain/quick_message.dart';
import 'package:hadal/features/multiplayer/domain/ranked_rules.dart';

/// One pilot's place in one race. The key opens nothing else. It stays the
/// same for the whole race, because a reply that carries a new one can get
/// lost, and the pilot would be locked out.
class _Seat {
  _Seat(this.room, this.key);
  final BattleRoom room;
  final String key;

  /// When the race goes on without this pilot, once the connection is gone.
  int? expires;

  /// Back with a restarted app that still loads the course.
  bool loading = false;
}

/// One pilot's place in a public search. Kept for a while when the connection
/// is gone, but nobody is matched with a pilot who is not there. The key works
/// like that of a [_Seat], and the race that comes out of the search keeps it.
class _Place {
  _Place(this.key, this.search, this.ms);
  final String key;
  final _Search search;

  /// Since when the pilot searches.
  final int ms;

  /// When the place is given up. Null while the pilot is connected.
  int? expires;
}

/// What a connection may still send.
class _Allowance {
  _Allowance(this._at, this._perSecond, this._most) : _left = _most;

  /// A phone needs at most one message per picture, and may send a long
  /// backlog at once after its network was gone.
  _Allowance.messages(int at) : this(at, 200, 3000);

  /// Enough for a talk, too little to bother anybody.
  _Allowance.talk(int at) : this(at, .5, 4);
  final double _perSecond, _most;
  double _left;
  int _at;
  bool spend(int ticks) {
    _left = math.min(_most, _left + (ticks - _at) * _perSecond / 60);
    _at = ticks;
    // What is refused costs nothing, so a pause always helps.
    if (_left < 1) return false;
    _left--;
    return true;
  }
}

/// Pilots of a finished race who are still connected and may race again.
class _Rematch {
  _Rematch(this.until);
  final int until;

  /// Pilot and seat in the finished race, which is how the others know them.
  final here = <String, int>{};
  final votes = <String>{};
}

/// Pilots who look for the same kind of public race.
class _Search {
  _Search(this.mode, this.queue);
  final String mode;
  final BattleQueue queue;

  /// How long the latest races took to come together, and when.
  final _waits = <({int tick, int ms})>[];

  /// A typical wait, for the pilots who are searching. Null without enough
  /// recent races, because a guess would be worse than nothing.
  int? usualWait(int ticks) {
    _waits.removeWhere((w) => ticks - w.tick > 30 * 60 * 60);
    if (_waits.length < 3) return null;
    final sorted = [for (final w in _waits) w.ms]..sort();
    return sorted[sorted.length ~/ 2];
  }

  /// The pilots of the next race, if there is one now.
  List<String> take(int ticks) {
    final now = ticks * 1000 ~/ 60, seats = queue.next(now);
    if (seats.isNotEmpty) {
      _waits.add((
        tick: ticks,
        ms: seats.map((id) => queue.waited(id, now)).reduce(math.max),
      ));
      seats.forEach(queue.cancel);
      if (_waits.length > 9) _waits.removeAt(0);
    }
    return seats;
  }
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
       records = null,
       previewAccess = '' {
    for (final peer in peers) {
      _listen('socket-${++_serial}', peer);
    }
  }
  LocalRaceHost.authenticated(
    SeatTickets tickets, {
    String access = '',
    this.outbox,
    this.records,
    this.course,
  }) : _tickets = tickets,
       previewAccess = access;

  /// Where results go. Without one, races are played but not saved.
  final RaceOutbox? outbox;
  final _matches = <BattleRoom, ({String id, String mode})>{};

  /// What the saved races say about a pilot. Without it there are no ranked
  /// races.
  final PilotRecords? records;

  /// Pilots who may race ranked, which nobody loses again, and the rating last
  /// heard of.
  final _ratings = <String, double>{};

  /// Races out of a public search and when their pilots were put together.
  final _grids = <BattleRoom, ({_Search search, int met})>{};

  /// When a race could not start as planned because of this pilot.
  final _broken = <String, List<int>>{};

  /// This many within ten minutes, and the pilot waits before the next search.
  static const brokenGrids = 3, gridWaitSeconds = 180;
  int _verifying = 0;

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
  final _searchCapable = <String>{};
  final _rematches = <BattleRoom, _Rematch>{};

  /// Long enough to read the results, short enough to free the connection.
  static const rematchSeconds = 30;

  /// How long a pilot can be gone. Outages of six seconds were measured on a
  /// phone hotspot. The ship drifts on without controls meanwhile.
  static const holdSeconds = 15;

  /// Longer than in a race, because nobody waits for this pilot.
  static const searchHoldSeconds = 60;
  final _seats = <String, _Seat>{};
  final _places = <String, _Place>{};

  /// The newest frame of each race. Older ones follow from the controls.
  final _newest = <BattleRoom, String>{};
  // Opt-in diagnostics for the private preview. No identities or keys.
  void Function(String)? recoveryTrace;

  /// Errors that must not happen. The host goes on without what caused them.
  ProblemLog? problems;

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
  final _quick = _Search('quick', BattleQueue());
  final _ranked = _Search('ranked', BattleQueue(patience: rankedPatience));
  late final _searches = [_quick, _ranked];
  late final _friends = FriendRooms(_key);
  final _names = <String, String>{};
  final _ships = <String, ShipId>{};
  final _random = math.Random.secure();
  final _lastVote = <String, int>{};
  int _serial = 0, _ticks = 0;
  HttpServer? _server;
  Future<void>? _shutdown;
  bool _stopping = false;
  Timer? _timer;
  int get port => _server!.port;

  /// The running races and how far each is, for tests.
  Iterable<BattleRoom> get races => _rooms;
  Iterable<int> get raceTicks => _rooms.map((room) => room.sim.ticks);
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
      }
      // Each one asks the project who the pilot is. Many at once must not take
      // the running races down with them.
      if (_verifying >= 32) return _reply(req, 503);
      _verifying++;
      String? ticket;
      try {
        ticket = await gate.issue(bearer, name: name);
      } on NameTaken {
        return _reply(req, 409);
      } finally {
        _verifying--;
      }
      return _reply(req, ticket == null ? 401 : 200, ticket);
    }
    if (req.uri.path != '/battle' ||
        !WebSocketTransformer.isUpgradeRequest(req)) {
      return _reply(req, 404);
    }
    final pass = gate == null
        ? (pilot: 'socket-${++_serial}', name: null)
        : gate.claim(bearer);
    if (pass == null) return _reply(req, 401);
    final ws = await _upgrade(req);
    _replace(pass.pilot);
    _listen(pass.pilot, ws, name: pass.name);
  }

  Future<WebSocket> _upgrade(HttpRequest req) async {
    final ws = await WebSocketTransformer.upgrade(
      req,
      compression: _compression,
      maxPayloadLength: 4096,
    );
    if (recoveryTrace != null) {
      final extensions = req.response.headers['sec-websocket-extensions'];
      recoveryTrace?.call(
        'socket deflate=${extensions?.join(',').contains('permessage-deflate') == true}',
      );
    }
    return ws;
  }

  /// One connection per pilot, and the newest wins. A phone that lost its
  /// network cannot say so, and must not wait until the host notices.
  void _replace(String id) {
    _ready.remove(id);
    if (_clients[id] case final old?) {
      _leave(id, old);
      _supersede(old);
    }
    // This app knows nothing of a race that still runs, so nothing of it may
    // be sent before the app has loaded the course.
    _seats[id]?.loading = true;
  }

  /// Tells an app that another connection has its place. A phone that opened
  /// the other one itself no longer listens here.
  void _supersede(WebSocket old) {
    try {
      old.add(jsonEncode({'type': 'replaced'}));
    } on StateError {
      // Already gone.
    }
    old.close(4003);
  }

  /// A lost connection comes back. The phone may try several at once, so none
  /// of them takes the seat before the phone picks one and says so.
  Future<void> _resume(HttpRequest req, String key) async {
    final racer = _seats.keys.where((id) => _seats[id]!.key == key).firstOrNull;
    if (racer != null) {
      final seat = _seats[racer]!;
      return _listen(
        racer,
        await _upgrade(req),
        back: (ws, message) => message['lobby'] == 1
            ? _returnToGrid(racer, ws, seat)
            : _return(racer, ws, seat, message['after']),
      );
    }
    for (final MapEntry(key: id, value: place) in _places.entries) {
      if (place.key != key) continue;
      return _listen(
        id,
        await _upgrade(req),
        back: (ws, _) => _returnToSearch(id, ws, place),
      );
    }
    final friend = _friends.holder(key);
    if (friend == null) return _reply(req, 410);
    _listen(
      friend,
      await _upgrade(req),
      back: (ws, _) => _returnToRoom(friend, ws, key),
    );
  }

  /// This connection is the pilot's from now on.
  void _take(String id, WebSocket ws) {
    final old = _clients[id];
    _clients[id] = ws;
    if (old != null && !identical(old, ws)) _supersede(old);
  }

  /// Searches on as if nothing had happened.
  bool _returnToSearch(String id, WebSocket ws, _Place place) {
    // A race may have begun while this connection was opened. The phone tries
    // again and finds its seat.
    if (!identical(_places[id], place)) return false;
    _take(id, ws);
    _ready.add(id);
    place.expires = null;
    final search = place.search;
    search.queue.join(id, place.ms, rating: _rating(search, id));
    _notifySearch(search);
    return true;
  }

  bool _returnToRoom(String id, WebSocket ws, String key) {
    // The race may have begun while this connection was opened. The phone
    // tries again and finds its seat.
    if (_friends.holder(key) != id) return false;
    _take(id, ws);
    _ready.add(id);
    _friends.back(id);
    return true;
  }

  /// The race began while the pilot still waited in the room, and the news of
  /// it never arrived. Nobody has moved yet, because the race waits for them.
  bool _returnToGrid(String id, WebSocket ws, _Seat seat) {
    if (!identical(_seats[id], seat) || !_loading.containsKey(seat.room)) {
      return false;
    }
    _take(id, ws);
    seat.expires = null;
    _announce(seat.room, id);
    return true;
  }

  /// Gives the seat to this connection and sends what the pilot missed.
  bool _return(String id, WebSocket ws, _Seat seat, Object? after) {
    final room = seat.room;
    if (!identical(_seats[id], seat) ||
        after is! int ||
        after < 0 ||
        // Frames are never split, so no pilot has seen half of one.
        (after != room.frameTo && after > room.frameFrom)) {
      return false;
    }
    final replaced = _clients[id] != null && !identical(_clients[id], ws);
    _take(id, ws);
    room.neutralize(id);
    seat.expires = room.finished ? _ticks + holdSeconds * 60 : null;
    // A phone that has seen part of the race has its course.
    if (after > 0) seat.loading = false;
    // Still loading the course: everything follows once it says "loaded".
    final missed = !seat.loading && after < room.frameTo;
    ws.add(
      jsonEncode({
        'type': 'resumed',
        'v': 1,
        'seat': room.members.indexOf(id),
        'seed': room.sim.seed,
        ...room.catchUp(after, missed ? room.frameFrom : after),
      }),
    );
    if (missed) ws.add(_newest[room]!);
    _trace(
      room,
      'resumed seat=${room.members.indexOf(id)} after=$after through=${room.frameTo} replaced=$replaced',
    );
    if (room.finished) _offerRematch(room, id);
    return true;
  }

  /// A pilot whose app was closed looks for a race while the old one still
  /// runs. The seat is known by the pilot's identity, so the race goes on.
  bool _backToRace(String id) {
    final seat = _seats[id];
    if (seat == null || !seat.room.participating(id)) return false;
    if (seat.room.finished) {
      _forgetSeat(id);
      return false;
    }
    seat
      ..expires = null
      ..loading = true;
    _loaded.remove(id);
    _announce(seat.room, id, back: true);
    return true;
  }

  void _listen(
    String id,
    WebSocket ws, {
    String? name,
    bool Function(WebSocket ws, Map message)? back,
  }) {
    if (_stopping) {
      ws.close(WebSocketStatus.goingAway);
      return;
    }
    if (back == null) _clients[id] = ws;
    ws.pingInterval = const Duration(seconds: 10);
    final deadline = Timer(const Duration(seconds: 10), () {
      if (!identical(ws, _clients[id])) {
        ws.close(WebSocketStatus.policyViolation);
      } else if (!_ready.contains(id)) {
        _leave(id, ws);
        ws.close(WebSocketStatus.policyViolation, 'Ready timeout');
      }
    });
    if (back == null) {
      ws.add(jsonEncode({'type': 'hello', 'v': 1, 'lobby': 1, 'say': 1}));
    }
    final allowance = _Allowance.messages(_ticks);
    var refused = false;
    void read(dynamic data) {
      if (refused) return;
      if (!allowance.spend(_ticks)) {
        refused = true;
        _leave(id, ws, explicit: true);
        ws.close(WebSocketStatus.policyViolation, 'Too many messages');
        return;
      }
      if (_stopping || data is! String || data.length > 512) return;
      Object? message;
      try {
        message = jsonDecode(data);
      } on FormatException {
        return;
      }
      if (message is! Map) return;
      if (!identical(ws, _clients[id])) {
        if (back != null && message['type'] == 'back') {
          deadline.cancel();
          if (!back!(ws, message)) ws.close(4004);
          back = null;
        }
        return;
      }
      if (message['type'] == 'ready' &&
          message['v'] == 1 &&
          !_ready.contains(id)) {
        _abandon(id, ws, message['left']);
        _ready.add(id);
        if (_tickets != null && message['resume'] == 1) _capable.add(id);
        if (message['dnf'] == 1) _dnfCapable.add(id);
        if (message['combat'] == 1) _combatCapable.add(id);
        if (message['rematch'] == 1) _rematchCapable.add(id);
        if (message['search'] == 1) _searchCapable.add(id);
        if (message['say'] == 1) _talks[id] ??= _Allowance.talk(_ticks);
        deadline.cancel();
        // Looking for another race on the same connection.
        _leaveRematch(id);
        if (_backToRace(id)) return;
        if (message['back'] == 1) {
          // The app was closed during a race and only wants that one.
          ws.add(jsonEncode({'type': 'over'}));
          _leave(id, ws);
          ws.close(WebSocketStatus.normalClosure);
          return;
        }
        final wait = message['invite'] == null ? _gridWait(id) : 0;
        if (wait > 0) {
          ws.add(jsonEncode({'type': 'wait', 'seconds': wait}));
          _leave(id, ws);
          ws.close(WebSocketStatus.normalClosure);
          return;
        }
        _join(id, message, name);
      } else if (message['type'] == 'startNow' &&
          _ready.contains(id) &&
          _ticks - (_lastVote[id] ?? -60) >= 12) {
        _lastVote[id] = _ticks;
        if (_friends.of(id) != null) {
          if (_friends.start(id, _ticks) case final race?) {
            race.without.forEach(_forgetPilot);
            _start(
              race.keys.keys.toList(),
              mode: 'private',
              laps: race.laps,
              keys: race.keys,
            );
          }
        } else if (_searches
                .where((s) => s.queue.waiting.contains(id))
                .firstOrNull
            case final search?) {
          search.queue.vote(id);
          _notifySearch(search);
        }
      } else if (message['type'] == 'loaded' && _seats[id]?.loading == true) {
        _loaded.add(id);
        _return(id, ws, _seats[id]!..loading = false, 0);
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
      } else if (message['type'] == 'room') {
        _friends.change(id, message);
      } else if (message['type'] == 'say') {
        if (QuickMessage.of(message['m']) case final m?) _say(id, m);
      } else if (message['type'] == 'ping') {
        ws.add('{"type":"pong"}');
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
    }

    ws.listen(
      (data) {
        try {
          read(data);
        } catch (error, stack) {
          problems?.call('message', error, stack);
          // Like a lost connection. A pilot in a race can come back.
          _leave(id, ws);
          ws.close(WebSocketStatus.internalServerError);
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

  void _join(String id, Map message, String? reserved) {
    // From an earlier connection. The pilot chooses anew.
    _places.remove(id);
    final requested = reserved ?? message['name'];
    if (requested is String &&
        requested.isNotEmpty &&
        (!validPilotName(requested) ||
            // A pilot who races again still holds the name.
            _names.entries.any(
              (n) =>
                  n.key != id &&
                  n.value.toUpperCase() == requested.toUpperCase(),
            ))) {
      return _refuse(id, {'type': 'nameTaken'});
    }
    _names[id] = requested is String && validPilotName(requested)
        ? requested
        : '';
    _ships[id] = ShipId.values.asNameMap()[message['ship']] ?? ShipId.rov7;
    final invite = message['invite'];
    if (invite == null) {
      _friends.leave(id);
      if (message['ranked'] == 1) {
        unawaited(_searchRanked(id));
      } else {
        _search(id, _quick);
      }
      return;
    }
    if (invite == 'create') {
      _friends.create(id);
      return;
    }
    final refused = _friends.enter(id, invite is String ? invite : '');
    if (refused != null) _refuse(id, {'type': 'denied', 'why': refused});
  }

  void _refuse(String id, Map<String, Object> answer) {
    final socket = _clients[id];
    if (socket == null) return;
    socket.add(jsonEncode(answer));
    // Leave first, as everywhere. Nothing may be sent to a pilot whose
    // connection the host has closed, and their last messages still arrive.
    _leave(id, socket, explicit: true);
    socket.close(WebSocketStatus.normalClosure);
  }

  void _search(String id, _Search search) {
    _enter(id, search, _ticks * 1000 ~/ 60);
    _notifySearch(search);
  }

  void _enter(String id, _Search search, int ms) {
    // An older app would not know what to do with the key.
    if (_capable.contains(id) && _searchCapable.contains(id)) {
      _places[id] = _Place(_key(), search, ms);
    }
    search.queue.join(id, ms, rating: _rating(search, id));
  }

  void _withdraw(String id) {
    for (final search in _searches) {
      final before = search.queue.length;
      search.queue.cancel(id);
      if (search.queue.length != before) _notifySearch(search);
    }
  }

  /// The phone only says what the pilot wants. Whether Ranked is open for them,
  /// and their rating, come from the saved races.
  Future<void> _searchRanked(String id) async {
    final socket = _clients[id], from = outbox == null ? null : records;
    // Null when the database does not answer. Quick Battle still works.
    Future<T?> ask<T extends Object>(
      Future<T> Function(String)? question,
    ) async {
      try {
        return await question?.call(id).timeout(const Duration(seconds: 6));
      } catch (_) {
        return null;
      }
    }

    final (done, rating) = await (
      _ratings.containsKey(id)
          ? Future.value(rankedAfter)
          : ask(from?.finishedRaces),
      ask(from?.rating),
    ).wait;
    // Gone, or back on another connection, which asked for itself.
    if (_stopping || !identical(socket, _clients[id]) || !_ready.contains(id)) {
      return;
    }
    if (done != null && done < rankedAfter) {
      return _refuse(id, {
        'type': 'denied',
        'why': 'rankedLater',
        'left': rankedAfter - done,
      });
    }
    final known = rating ?? _ratings[id];
    if (done == null || known == null) {
      return _refuse(id, {'type': 'denied', 'why': 'rankedClosed'});
    }
    _ratings[id] = known;
    _search(id, _ranked);
  }

  double _rating(_Search search, String id) =>
      search == _ranked ? _ratings[id]! : startRating;

  List<String> _roster(List<String> seats) {
    return List.generate(seats.length, (i) {
      var name = _names[seats[i]] ?? '';
      if (name.isEmpty) name = 'P${i + 1}';
      return name;
    });
  }

  void _notifySearch(_Search search) {
    final queue = search.queue, now = _ticks * 1000 ~/ 60;
    for (final id in queue.waiting) {
      final seats = queue.near(id), names = _roster(seats);
      final starts = queue.startsAt(id);
      _clients[id]?.add(
        jsonEncode({
          'type': 'queued',
          'count': seats.length,
          'names': names,
          if (search == _ranked) 'ranked': 1,
          'wait': queue.wait(now),
          if (starts != null) 'starts': math.max(0, starts - now),
          'usual': ?search.usualWait(_ticks),
          'votes': seats.where(queue.votes.contains).length,
          'voted': queue.votes.contains(id),
          if (_places[id] case final place?) ...{
            'resume': place.key,
            'hold': searchHoldSeconds,
          },
        }),
      );
    }
  }

  /// Pilots whose app knows quick messages, and how much they may still say.
  final _talks = <String, _Allowance>{};

  /// The pilots this one waits or stands at the finish with, in the order in
  /// which this pilot sees them. Empty in a race.
  List<String> _company(String id) {
    if (_friends.of(id) case final room?) return room.pilots;
    for (final search in _searches) {
      if (search.queue.waiting.contains(id)) return search.queue.near(id);
    }
    for (final MapEntry(key: room, value: offer) in _rematches.entries) {
      if (offer.here.containsKey(id)) return room.members;
    }
    return const [];
  }

  /// Everybody in the company hears it, also who said it, as the proof that it
  /// arrived. A pilot who says too much is not heard.
  void _say(String id, QuickMessage message) {
    final hearers = [
      for (final other in _company(id))
        // A ranked search may show two pilots different rivals.
        if (_talks.containsKey(other) && _company(other).contains(id)) other,
    ];
    if (hearers.length < 2 || _talks[id]?.spend(_ticks) != true) return;
    for (final other in hearers) {
      final company = _company(other);
      _clients[other]?.add(
        jsonEncode({
          'type': 'said',
          'by': _roster(company)[company.indexOf(id)],
          'm': message.name,
        }),
      );
    }
  }

  void _notifyRoom(FriendRoom room) {
    final pilots = room.pilots;
    List<int> seats(bool Function(FriendPlace) test) => [
      for (final (i, id) in pilots.indexed)
        if (test(room.place(id)!)) i,
    ];
    final state = {
      'type': 'queued',
      'count': pilots.length,
      'names': _roster(pilots),
      'room': room.code,
      'laps': room.laps,
      'duel': room.duel,
      'host': pilots.indexOf(room.host ?? pilots.first),
      'ready': seats((p) => p.ready),
      'away': seats((p) => p.left != null),
      'go': room.startable,
      'hold': FriendRooms.holdSeconds,
    };
    for (final (i, id) in pilots.indexed) {
      _clients[id]?.add(
        jsonEncode({...state, 'you': i, 'resume': room.place(id)!.key}),
      );
    }
  }

  /// Nothing connects this pilot with the host any more.
  void _forgetPilot(String id) {
    _places.remove(id);
    _names.remove(id);
    _ships.remove(id);
    _ready.remove(id);
    _capable.remove(id);
    _dnfCapable.remove(id);
    _combatCapable.remove(id);
    _rematchCapable.remove(id);
    _searchCapable.remove(id);
    _talks.remove(id);
    _lastVote.remove(id);
    _awaiting.remove(id);
  }

  void _forgetSeat(String id) {
    final room = _seats.remove(id)?.room;
    if (room != null &&
        !room.members.any((member) => _seats[member]?.room == room)) {
      _newest.remove(room);
    }
    if (!_clients.containsKey(id)) _forgetPilot(id);
  }

  void _leave(String id, WebSocket socket, {bool explicit = false}) {
    if (_stopping) return;
    if (!identical(socket, _clients[id])) return;
    _clients.remove(id);
    _awaiting.remove(id);
    final seat = _seats[id];
    final lost =
        !explicit && socket.closeCode != 4001 && socket.closeCode != 4002;
    if (seat == null && lost && _friends.of(id) != null) {
      return _friends.lose(id, _ticks);
    }
    if (_places[id] case final place? when lost) {
      place.expires = _ticks + searchHoldSeconds * 60;
      return _withdraw(id);
    }
    if (seat != null && lost) {
      _leaveRematch(id);
      if (seat.room.finished) {
        // The result may not have arrived, so the seat waits a while longer.
        seat.expires ??= _ticks + holdSeconds * 60;
        return;
      }
      seat.room.neutralize(id);
      _timing[seat.room]?.detach(seat.room.members.indexOf(id));
      seat.expires ??= _ticks + holdSeconds * 60;
      _trace(
        seat.room,
        'detached seat=${seat.room.members.indexOf(id)} expires=${seat.expires}',
      );
      return;
    }
    if (seat != null && seat.room.finished) _forgetSeat(id);
    _leaveRematch(id);
    _forgetPilot(id);
    _friends.leave(id);
    _withdraw(id);
    for (final room in _rooms.toList()) {
      if (room.participating(id)) {
        _depart(room, id, forfeit: explicit || socket.closeCode == 4001);
      }
    }
  }

  /// A pilot who left a race while the connection was gone, and now looks for
  /// another. The new connection has no part in how the old race ends.
  void _abandon(String id, WebSocket ws, Object? key) {
    final seat = _seats[id];
    if (seat == null || seat.key != key) return;
    _clients.remove(id);
    if (seat.room.finished) {
      _forgetSeat(id);
    } else {
      _depart(seat.room, id, forfeit: true);
    }
    _clients[id] = ws;
  }

  /// Seconds until this pilot may look for a public race again.
  int _gridWait(String id) {
    final ticks = _broken[id];
    if (ticks == null || ticks.length < brokenGrids) return 0;
    return math.max(0, (ticks.last - _ticks) ~/ 60 + gridWaitSeconds);
  }

  void _brokeGrid(String id) {
    const window = 10 * 60 * 60;
    _broken.removeWhere((_, ticks) => _ticks - ticks.last > window);
    final ticks = _broken[id] ??= [];
    ticks
      ..removeWhere((t) => _ticks - t > window)
      ..add(_ticks);
  }

  void _depart(BattleRoom room, String id, {required bool forfeit}) {
    if (!room.individualDnf) {
      _end(room, 'disconnected');
      return;
    }
    // No frame has left yet, so nobody has seen anything of the race.
    final early = room.sim.ticks < 3;
    if (early && _grids.containsKey(room)) _brokeGrid(id);
    room.depart(id, forfeit: forfeit);
    _loaded.remove(id);
    _forgetSeat(id);
    _trace(room, 'departed seat=${room.members.indexOf(id)} forfeit=$forfeit');
    // A pilot who already finished keeps the result after everyone has left.
    if (early
        ? room.staying < 2
        : room.empty && !room.sim.racers.any((r) => r.finished)) {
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
      try {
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
      } catch (error, stack) {
        // What broke the race can break its record too. The pilots must hear
        // of the end all the same.
        problems?.call('record', error, stack);
      }
    }
    _trace(room, 'end=${reason ?? "finish"} order=${room.sim.order.join(",")}');
    final grid = _grids.remove(room);
    // The same pilots would only meet the same error again.
    final early = room.sim.ticks < 3 && reason != 'error';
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
      _ready.remove(id);
      if (reason != null) {
        _forgetSeat(id);
        if (grid != null && early && !_stopping && _clients.containsKey(id)) {
          // Left alone before the start through no fault of their own. The
          // time already waited still counts.
          _ready.add(id);
          _enter(id, grid.search, grid.met * 1000 ~/ 60);
          continue;
        }
        _cancelFor(id, reason);
        continue;
      }
      // Loading the course again. The result follows once that is done.
      if (_seats[id] case final seat?) {
        if (seat.loading) continue;
        // Nobody knows yet whether the result arrived. A connection can be
        // gone for many seconds before the host hears of it.
        seat.expires ??= _ticks + holdSeconds * 60;
      }
      _offerRematch(room, id);
    }
    if (grid != null && early && !_stopping) _notifySearch(grid.search);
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
          _start(seats, mode: 'private', laps: room.sim.track.laps);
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

  BattleRoom _start(
    List<String> seats, {
    required String mode,
    int laps = 1,
    Map<String, String> keys = const {},
  }) {
    final room = BattleRoom(
      seats,
      seed: course ?? _random.nextInt(1 << 30),
      laps: laps,
      fairCombat: seats.every(_combatCapable.contains),
      ships: _ships,
    )..individualDnf = seats.every(_dnfCapable.contains);
    _rooms.add(room);
    _timing[room] = HostTiming(room.members.length);
    if (outbox != null) {
      room.recordReplay();
      _matches[room] = (id: newUuid(), mode: mode);
    }
    _loading[room] = _ticks;
    _trace(
      room,
      'start seats=${seats.length} capable=${room.members.where(_capable.contains).length}',
    );
    for (var i = 0; i < room.members.length; i++) {
      final id = room.members[i];
      _forgetSeat(id);
      if (_capable.contains(id)) {
        _seats[id] = _Seat(room, keys[id] ?? _key());
      }
      _announce(room, id);
    }
    return room;
  }

  /// Tells a pilot which race and seat they have.
  void _announce(BattleRoom room, String id, {bool back = false}) {
    _clients[id]?.add(
      jsonEncode({
        'type': 'start',
        if (room.individualDnf) 'dnf': 1,
        if (room.sim.fairCombat) 'combat': 1,
        if (_rematchCapable.contains(id)) 'rematch': 1,
        'race': ?_matches[room]?.id,
        if (_matches[room]?.mode == _ranked.mode) 'ranked': 1,
        if (_seats[id] case final seat?) ...{
          'resume': seat.key,
          'hold': holdSeconds,
        },
        if (back) ...{'back': 1, 'seq': room.lastInput(id)},
        'seat': room.members.indexOf(id),
        'size': room.members.length,
        'names': _roster(room.members),
        'ships': room.ships,
        'seed': room.sim.seed,
        'laps': room.sim.track.laps,
        'hz': 60,
        'v': 1,
      }),
    );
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
    for (final id in _places.keys.toList()) {
      final expires = _places[id]!.expires;
      if (expires == null || expires > _ticks) continue;
      _places.remove(id);
      // Unless the pilot is just coming in again on a new connection.
      if (!_clients.containsKey(id)) _forgetPilot(id);
    }
    _friends.tick(_ticks).forEach(_forgetPilot);
    _friends.takeChanged().forEach(_notifyRoom);
    for (final search in _searches) {
      final seats = search.take(_ticks);
      if (seats.isEmpty) continue;
      final room = _start(
        seats,
        mode: search.mode,
        keys: {for (final id in seats) id: ?_places.remove(id)?.key},
      );
      _grids[room] = (search: search, met: _ticks);
      _notifySearch(search);
    }
    for (final room in _rooms.toList()) {
      try {
        _stepRoom(room);
      } catch (error, stack) {
        problems?.call('race', error, stack);
        _end(room, 'error');
      }
    }
    _settleRematches();
  }

  void _stepRoom(BattleRoom room) {
    final pending = _loading[room];
    if (pending != null) {
      final slow = room.members
          .where((id) => room.participating(id) && !_loaded.contains(id))
          .toList();
      if (slow.isNotEmpty) {
        if (_ticks - pending < 60 * 60) return;
        for (final id in slow) {
          _cancelFor(id, 'loading timeout');
          final socket = _clients[id];
          if (socket == null) {
            _depart(room, id, forfeit: false);
          } else {
            _leave(id, socket, explicit: true);
            socket.close(WebSocketStatus.normalClosure);
          }
        }
        if (!_rooms.contains(room)) return;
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
      if (room.members.any(_seats.containsKey)) _newest[room] = frame;
      for (final id in room.members) {
        if (room.participating(id) && _seats[id]?.loading != true) {
          _clients[id]?.add(frame);
        }
      }
    }
    if (room.finished) {
      _end(room, null);
    } else if (room.sim.time > timeLimit) {
      _expire(room);
    }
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
