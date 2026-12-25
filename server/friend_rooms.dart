import 'dart:math' as math;

/// One pilot's place in a private room. The key opens nothing else. It lets a
/// pilot whose connection was lost return, also into a race that began in that
/// moment.
class FriendPlace {
  FriendPlace(this.key);
  final String key;

  /// This pilot agrees to the race as it is set now.
  bool ready = false;

  /// When the connection was lost, or null while it stands.
  int? left;
}

/// Friends who meet by a code. The first of them who is connected is the host.
class FriendRoom {
  FriendRoom._(this.code);
  final String code;
  final _places = <String, FriendPlace>{};
  int laps = 1;

  /// Two pilots only.
  bool duel = false;

  int get size => duel ? 2 : 6;
  List<String> get pilots => _places.keys.toList();
  List<String> get present => [
    for (final MapEntry(key: id, value: p) in _places.entries)
      if (p.left == null) id,
  ];
  FriendPlace? place(String id) => _places[id];
  String? get host => present.firstOrNull;

  /// Everybody here agrees, and nobody is only just gone. A connection that
  /// was lost for a moment must not cost a friend the race.
  bool get startable {
    final host = this.host;
    return present.length >= 2 &&
        _places.entries.every(
          (e) => switch (e.value.left) {
            null => e.key == host || e.value.ready,
            final left => _now - left >= FriendRooms.blinkSeconds * 60,
          },
        );
  }

  int _now = 0;
}

/// All private rooms. The caller binds identities and supplies the ticks.
class FriendRooms {
  FriendRooms(this._newKey);
  final String Function() _newKey;

  /// Long enough to send the code and wait for an answer in another app,
  /// where Android may stop the game.
  static const holdSeconds = 300;

  /// The others wait this long for a pilot who was here a moment ago.
  static const blinkSeconds = 15;

  final _random = math.Random.secure();
  final _rooms = <String, FriendRoom>{};
  final _of = <String, FriendRoom>{};
  final _changed = <FriendRoom>{};

  FriendRoom? of(String id) => _of[id];

  /// The pilot this key belongs to.
  String? holder(String key) {
    for (final MapEntry(key: id, value: room) in _of.entries) {
      if (room._places[id]!.key == key) return id;
    }
    return null;
  }

  /// Rooms whose pilots have to hear something new.
  List<FriendRoom> takeChanged() {
    final rooms = _changed.where((r) => r._places.isNotEmpty).toList();
    _changed.clear();
    return rooms;
  }

  FriendRoom create(String id) {
    leave(id);
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    String code;
    do {
      code = List.generate(
        6,
        (_) => chars[_random.nextInt(chars.length)],
      ).join();
    } while (_rooms.containsKey(code));
    final room = _rooms[code] = FriendRoom._(code);
    _add(room, id);
    return room;
  }

  /// Null when it worked, otherwise why not. A pilot who enters the code
  /// again, after the app was closed, gets the same place back.
  String? enter(String id, String code) {
    final room = _rooms[code];
    if (room == null) return 'unknown';
    if (identical(_of[id], room)) {
      back(id);
      return null;
    }
    if (room._places.length >= room.size) return 'full';
    leave(id);
    _add(room, id);
    return null;
  }

  void _add(FriendRoom room, String id) {
    room._places[id] = FriendPlace(_newKey());
    _of[id] = room;
    _changed.add(room);
  }

  void leave(String id) {
    final room = _of.remove(id);
    if (room == null) return;
    room._places.remove(id);
    if (room._places.isEmpty) _rooms.remove(room.code);
    _changed.add(room);
  }

  /// The connection is gone. The place stays for a while.
  void lose(String id, int ticks) {
    final room = _of[id]!;
    room
      .._now = ticks
      .._places[id]!.left ??= ticks;
    _changed.add(room);
  }

  void back(String id) {
    final room = _of[id]!;
    room._places[id]!.left = null;
    _changed.add(room);
  }

  /// Applies a message about the room. Anything not allowed is ignored.
  void change(String id, Map message) {
    final room = _of[id];
    if (room == null) return;
    final ready = message['ready'], laps = message['laps'];
    final duel = message['duel'];
    if (ready is bool) room._places[id]!.ready = ready;
    if (id == room.host) {
      final newLaps = laps is int && laps >= 1 && laps <= 3 ? laps : room.laps;
      final newDuel = duel is bool && (!duel || room._places.length <= 2)
          ? duel
          : room.duel;
      if (newLaps != room.laps || newDuel != room.duel) {
        room
          ..laps = newLaps
          ..duel = newDuel;
        // The others agreed to a different race.
        for (final place in room._places.values) {
          place.ready = false;
        }
      }
    }
    // Also after a refusal, so the phone shows what counts.
    _changed.add(room);
  }

  /// Closes the room for the race its host starts now. Null when this pilot
  /// may not start or somebody is not ready.
  ({Map<String, String> keys, List<String> without, int laps})? start(
    String id,
    int ticks,
  ) {
    final room = _of[id];
    if (room == null || id != room.host) return null;
    room._now = ticks;
    if (!room.startable) return null;
    final present = room.present;
    final result = (
      keys: {for (final p in present) p: room._places[p]!.key},
      without: [
        for (final p in room.pilots)
          if (!present.contains(p)) p,
      ],
      laps: room.laps,
    );
    _rooms.remove(room.code);
    room.pilots.forEach(_of.remove);
    _changed.remove(room);
    return result;
  }

  /// Time passes. Returns the pilots whose places are given up.
  List<String> tick(int ticks) {
    final gone = <String>[];
    for (final room in _rooms.values) {
      room._now = ticks;
      for (final MapEntry(key: id, value: place) in room._places.entries) {
        final left = place.left;
        if (left == null) continue;
        if (ticks - left >= holdSeconds * 60) {
          gone.add(id);
        } else if (ticks - left == blinkSeconds * 60) {
          place.ready = false;
          _changed.add(room);
        }
      }
    }
    gone.forEach(leave);
    return gone;
  }
}
