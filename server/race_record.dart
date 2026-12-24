import 'dart:math';

import 'package:hadal/features/descent/sim/race_payout.dart';

import 'battle_room.dart';

/// One race as the database saves it. Built once when the race ends, so every
/// retry sends the same contents under the same ID.
class RaceRecord {
  RaceRecord._(this.id, this.race, this.inputs);

  /// Results come only from the host's own simulation.
  factory RaceRecord.finished(
    String id,
    BattleRoom room, {
    required String mode,
  }) {
    if (!room.finished) throw StateError('Race still active');
    return RaceRecord._(
      id,
      _race(room, mode, 'finished', [
        for (var i = 0; i < room.members.length; i++) _seat(room, i),
      ]),
      room.recordReplay().encode(),
    );
  }

  /// Nobody gains or loses anything from a race that could not finish.
  factory RaceRecord.cancelled(
    String id,
    BattleRoom room, {
    required String mode,
    required String reason,
  }) => RaceRecord._(id, {
    ..._race(room, mode, 'void', [
      for (var i = 0; i < room.members.length; i++)
        {..._pilot(room, i), 'status': 'void'},
    ]),
    'reason': reason,
  }, null);

  final String id;
  final Map<String, Object> race;
  final String? inputs;

  /// Whether the saved inputs lead to the saved result. For audits, not for
  /// a host with live races. See [BattleReplay.replay].
  static bool reproduces(Map race, String inputs) {
    final room = BattleReplay.replay(
      inputs,
      seats: [for (final s in race['seats'] as List) s['pilot'] as String],
      seed: race['seed'] as int,
      laps: race['laps'] as int,
    );
    final again = _race(room, race['mode'] as String, 'finished', [
      for (var i = 0; i < room.members.length; i++) _seat(room, i),
    ]);
    return _same(again, race);
  }

  // The database does not keep the order of keys.
  static bool _same(Object? a, Object? b) => switch ((a, b)) {
    (final Map a, final Map b) =>
      a.length == b.length && a.keys.every((k) => _same(a[k], b[k])),
    (final List a, final List b) =>
      a.length == b.length &&
          Iterable<int>.generate(a.length).every((i) => _same(a[i], b[i])),
    _ => a == b,
  };

  static Map<String, Object> _race(
    BattleRoom room,
    String mode,
    String outcome,
    List<Map<String, Object>> seats,
  ) => {
    'mode': mode,
    'outcome': outcome,
    'rules': BattleReplay.currentRules,
    'seed': room.sim.seed,
    'laps': room.sim.track.laps,
    'seats': seats,
  };

  static Map<String, Object> _pilot(BattleRoom room, int seat) => {
    'seat': seat,
    'pilot': room.members[seat],
    'ship': room.sim.racers[seat].loadout.ship.id.name,
  };

  static Map<String, Object> _seat(BattleRoom room, int seat) {
    final racer = room.sim.racers[seat];
    final time = racer.finishTime;
    return {
      ..._pilot(room, seat),
      if (time == null)
        'status': room.forfeited(seat) ? 'forfeit' : 'dnf'
      else ...{
        'status': 'finished',
        'place': racer.place,
        'time': time,
        'lumen': racePayout(racer.place) + racer.lumen,
      },
    };
  }

  /// Random version 4 UUID. Never derived from a seed or roster, which repeat.
  static String newId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = bytes[6] & 0x0f | 0x40;
    bytes[8] = bytes[8] & 0x3f | 0x80;
    final hex = [
      for (final b in bytes) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    return [
      hex.substring(0, 8),
      hex.substring(8, 12),
      hex.substring(12, 16),
      hex.substring(16, 20),
      hex.substring(20),
    ].join('-');
  }
}
