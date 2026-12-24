part of 'battle_room.dart';

/// Optional in-memory host journal. Input values are immutable parsed copies,
/// never references to a caller's packet or the rolling reconnect buffer.
class BattleReplay {
  BattleReplay._(BattleRoom room)
    : seed = room.sim.seed,
      seats = room.members,
      laps = room.sim.track.laps,
      fairCombat = room.sim.fairCombat,
      rules = currentRules;

  static const currentRules = 1;
  final int seed, laps, rules;
  final bool fairCombat;
  final List<String> seats;
  final _events = <({int tick, int seat, _Controls? input, bool? forfeit})>[];

  void _add(int tick, int seat, _Controls? input, bool? forfeit) {
    _events.add((tick: tick, seat: seat, input: input, forfeit: forfeit));
  }

  bool verifies(BattleRoom room) {
    final original = room.sim;
    if (!identical(room._recording, this) ||
        !room.finished ||
        rules != currentRules ||
        original.seed != seed ||
        original.track.laps != laps ||
        original.fairCombat != fairCombat) {
      return false;
    }
    final copy = BattleRoom._seated(seats, seed, laps, fairCombat);
    var cursor = 0;
    for (var tick = 0; tick < original.ticks; tick++) {
      if (copy.finished) return false;
      while (cursor < _events.length && _events[cursor].tick == tick) {
        final event = _events[cursor++];
        final pilot = seats[event.seat];
        final input = event.input;
        if (input != null) {
          if (!copy.accept(pilot, {
            'type': 'input',
            'seq': input.seq,
            'steer': input.steer,
            'climb': input.climb,
            'buttons': input.buttons,
            if (input.move != null) 'move': input.move,
          }))
            return false;
        } else if (event.forfeit != null) {
          copy.depart(pilot, forfeit: event.forfeit!);
        } else {
          copy.neutralize(pilot);
        }
      }
      copy.step();
      if (tick % 60 == 59) copy.takeFrame();
    }
    if (!copy.finished || cursor != _events.length) return false;
    for (var i = 0; i < seats.length; i++) {
      final a = original.racers[i], b = copy.sim.racers[i];
      if (original.order[i] != copy.sim.order[i] ||
          a.place != b.place ||
          a.finishTime != b.finishTime ||
          a.eliminated != b.eliminated ||
          a.lapSplits.length != b.lapSplits.length)
        return false;
      for (var j = 0; j < a.lapSplits.length; j++) {
        if (a.lapSplits[j] != b.lapSplits[j]) return false;
      }
    }
    return true;
  }
}
