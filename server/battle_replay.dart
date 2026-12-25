part of 'battle_room.dart';

/// Optional in-memory host journal. Input values are immutable parsed copies,
/// never references to a caller's packet or the rolling reconnect buffer.
class BattleReplay {
  BattleReplay._(BattleRoom room)
    : seed = room.sim.seed,
      seats = room.members,
      laps = room.sim.track.laps,
      fairCombat = room.sim.fairCombat,
      ships = room.ships,
      rules = raceRules;

  final int seed, laps, rules;
  final bool fairCombat;
  final List<String> seats, ships;
  final _events = <({int tick, int seat, _Controls? input, bool? forfeit})>[];

  void _add(int tick, int seat, _Controls? input, bool? forfeit) {
    _events.add((tick: tick, seat: seat, input: input, forfeit: forfeit));
  }

  /// The saved form. Pilots are left out, because the race already lists them.
  String encode() => base64Encode(
    zlib.encode(
      utf8.encode(
        jsonEncode({
          'rules': rules,
          'combat': fairCombat,
          'ships': ships,
          // Kind 0 input, 1 neutral controls, 2 lost connection, 3 forfeit.
          'events': [
            for (final e in _events)
              if (e.input case final i?)
                [e.tick, e.seat, 0, i.seq, i.steer, i.climb, i.buttons, i.move]
              else
                [e.tick, e.seat, e.forfeit == null ? 1 : (e.forfeit! ? 3 : 2)],
          ],
        }),
      ),
    ),
  );

  /// Runs saved inputs through the current simulation. Costs a tenth of a
  /// second or more, so never call it on a host with live races. Throws
  /// [FormatException] when the inputs do not lead to a finished race.
  static BattleRoom replay(
    String encoded, {
    required List<String> seats,
    required int seed,
    required int laps,
  }) {
    final saved = jsonDecode(utf8.decode(zlib.decode(base64Decode(encoded))));
    if (saved['rules'] != raceRules) {
      throw FormatException('Saved under rules ${saved['rules']}');
    }
    final room = BattleRoom._seated(
      seats,
      seed,
      laps,
      saved['combat'] as bool,
      [for (final s in saved['ships'] as List) ShipId.values.byName(s)],
    );
    final events = saved['events'] as List;
    var cursor = 0;
    // The host ends every race within a step of the limit.
    while (!room.finished && room.sim.time < BattleRoom.timeLimit + 1) {
      while (cursor < events.length && events[cursor][0] == room.sim.ticks) {
        final e = events[cursor++] as List;
        final pilot = seats[e[1] as int];
        switch (e[2]) {
          case 0:
            final accepted = room.accept(pilot, {
              'type': 'input',
              'seq': e[3],
              'steer': e[4],
              'climb': e[5],
              'buttons': e[6],
              if (e[7] != null) 'move': e[7],
            });
            if (!accepted) throw const FormatException('Refused input');
          case 1:
            room.neutralize(pilot);
          default:
            room.depart(pilot, forfeit: e[2] == 3);
        }
      }
      room.step();
      // Frames are not needed here, but an unread one keeps growing.
      if (room.sim.ticks % 60 == 0) room.takeFrame();
    }
    if (!room.finished || cursor != events.length) {
      throw const FormatException('Inputs do not finish the race');
    }
    return room;
  }
}
