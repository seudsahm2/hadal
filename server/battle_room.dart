import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_rows.dart';
import 'package:hadal/features/descent/sim/race_rules.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

import 'race_tally.dart';

part 'battle_replay.dart';

/// Human seats only. The caller binds identities and supplies a monotonic
/// clock. No wall time, reported rating or client-supplied wait is trusted.
class BattleQueue {
  final _joined = <String, int>{};
  final votes = <String>{};
  int wait(int ms) => length == 0 ? 0 : ms - _joined.values.first;
  void vote(String id) {
    if (length < 2 || !_joined.containsKey(id)) return;
    if (!votes.add(id)) votes.remove(id);
  }

  int get length => _joined.length;
  Iterable<String> get waiting => _joined.keys;
  bool join(String id, int ms) {
    if (id.isEmpty || _joined.containsKey(id)) return false;
    _joined[id] = ms;
    return true;
  }

  void cancel(String id) {
    _joined.remove(id);
    votes.remove(id);
    if (length < 2) votes.clear();
  }

  List<String> take(int ms) {
    if (length < 2) return const [];
    final waited = ms - _joined.values.first;
    if (length < 6 &&
        votes.length != length &&
        waited < (length >= 4 ? 4500 : 25000)) {
      return const [];
    }
    final seats = _joined.keys.take(6).toList();
    seats.forEach(cancel);
    return seats;
  }
}

/// Protocol v1 controls. Coordinates, health, results, and seat IDs are
/// intentionally absent. One sequence denotes one input sample.
class _Controls {
  _Controls(this.seq, this.steer, this.climb, this.buttons, this.move);
  final int? move;
  final int seq, buttons;
  final double steer, climb;
  static _Controls? parse(Map packet) {
    if (packet.length != (packet.containsKey('move') ? 6 : 5) ||
        packet['type'] != 'input') {
      return null;
    }
    final move = packet['move'];
    if (packet.containsKey('move') &&
        (move is! int || move < 0 || move >= FlightMove.values.length)) {
      return null;
    }
    final seq = packet['seq'],
        steer = packet['steer'],
        climb = packet['climb'],
        buttons = packet['buttons'];
    if (seq is! int ||
        seq < 0 ||
        seq > 0x7fffffff ||
        buttons is! int ||
        buttons < 0 ||
        buttons > 31 ||
        steer is! num ||
        !steer.isFinite ||
        steer.abs() > 1 ||
        climb is! num ||
        !climb.isFinite ||
        climb.abs() > 1) {
      return null;
    }
    return _Controls(
      seq,
      steer.toDouble(),
      climb.toDouble(),
      buttons,
      move as int?,
    );
  }
}

class BattleRoom {
  BattleRoom._(this.members, this.sim)
    : tally = RaceTally(members.length),
      _seen = List.filled(members.length, -1),
      _applied = List.filled(members.length, -1),
      _appliedAt = List.filled(members.length, -1),
      _last = List.filled(members.length, -100);
  factory BattleRoom(
    List<String> players, {
    required int seed,
    int laps = 1,
    bool fairCombat = true,
    Map<String, ShipId> ships = const {},
  }) {
    if (players.length < 2 ||
        players.length > 6 ||
        players.toSet().length != players.length ||
        players.any((id) => id.isEmpty) ||
        laps < 1 ||
        laps > 3) {
      throw ArgumentError('Invalid roster or laps');
    }
    final seats = List.of(players)..shuffle(math.Random(seed));
    return BattleRoom._seated(seats, seed, laps, fairCombat, [
      for (final id in seats) ships[id] ?? ShipId.rov7,
    ]);
  }

  factory BattleRoom._seated(
    List<String> seats,
    int seed,
    int laps,
    bool fairCombat,
    List<ShipId> ships,
  ) {
    // A pilot chooses the ship and nothing else. Upgrades and passive perks
    // are only claims of the phone and never count online.
    final sim = RaceSim(
      seed: seed,
      laps: laps,
      authoritative: true,
      fairCombat: fairCombat,
      setups: [
        for (var i = 0; i < seats.length; i++)
          RacerSetup(
            pilot: PilotSpec.nami,
            callsign: 'P${i + 1}',
            isHuman: true,
            loadout: ShipLoadout.fair(ShipSpec.of(ships[i])),
          ),
      ],
    );
    return BattleRoom._(List.unmodifiable(seats), sim);
  }

  /// Race seconds before the host stops waiting. Ships always move forward.
  /// The slowest of 28 three-lap test races took 160 s, one lap 56 s.
  static const timeLimit = 180.0;
  final List<String> members;
  List<String> get ships => [
    for (final r in sim.racers) r.loadout.ship.id.name,
  ];
  final RaceSim sim;
  final RaceTally tally;
  BattleReplay? _recording;
  BattleReplay recordReplay() {
    if (_recording != null) return _recording!;
    if (sim.ticks != 0 || _pending.isNotEmpty || _departed.isNotEmpty) {
      throw StateError('Register before the first input');
    }
    return _recording = BattleReplay._(this);
  }

  final List<int> _seen, _applied, _appliedAt, _last;
  final _pending = <int, _Controls>{};
  final _events = <List<Object>>[];
  final _steps = <List<num>>[];
  // Every step and departure of the race, so a pilot can return at any time.
  final _played = <List<num>>[];
  final _allRetirements = <List<Object>>[];

  /// First and last tick of the newest frame. Pilots have seen no later one.
  int frameFrom = 0, frameTo = 0;
  // Whether each pilot who left chose to.
  final _departed = <String, bool>{};
  final _retirements = <List<Object>>[];
  bool individualDnf = false;
  bool participating(String id) =>
      members.contains(id) && !_departed.containsKey(id);
  bool forfeited(int seat) => _departed[members[seat]] ?? false;
  bool get empty => _departed.length == members.length;
  int get staying => members.length - _departed.length;

  void depart(String id, {required bool forfeit}) {
    if (!participating(id) || finished) return;
    _departed[id] = forfeit;
    final seat = members.indexOf(id);
    _recording?._add(sim.ticks, seat, null, forfeit);
    _neutralize(seat);
    if (sim.racers[seat].finished) return;
    sim.retirePilot(seat);
    // Zero-based offset within the next packet, including partial batches.
    _retirements.add([_steps.length, seat, forfeit]);
    _allRetirements.add([sim.ticks, seat, forfeit]);
  }

  bool get finished => sim.phase == RacePhase.finished;
  // Keep sequence history so a resume cannot replay a previously accepted tap.
  void neutralize(String sender) {
    final i = members.indexOf(sender);
    if (i < 0) return;
    if (!finished) _recording?._add(sim.ticks, i, null, null);
    _neutralize(i);
  }

  void _neutralize(int i) {
    _pending.remove(i);
    _last[i] = sim.ticks - 15;
    sim.racers[i]
      ..steer = 0
      ..climb = 0
      ..knifeHeld = false
      ..boostPressed = false
      ..rollPressed = false
      ..itemPressed = false
      ..specialPressed = false
      ..requestedMove = null;
  }

  bool accept(String sender, Map packet) {
    final seat = members.indexOf(sender);
    if (!participating(sender) || finished || sim.racers[seat].finished) {
      return false;
    }
    final sample = _Controls.parse(packet);
    if (sample == null || sample.seq <= _seen[seat]) return false;
    final earlier = (_pending[seat]?.buttons ?? 0) & 15;
    _pending[seat] = _Controls(
      sample.seq,
      sample.steer,
      sample.climb,
      sample.buttons | earlier,
      sample.move ?? _pending[seat]?.move,
    );
    _seen[seat] = sample.seq;
    return true;
  }

  void step() {
    if (finished) return;
    for (final r in sim.racers) {
      final i = r.index, c = _pending.remove(i);
      if (c != null) {
        // One control per step at most, however many arrive. A flood must not
        // make the record too big to save.
        _recording?._add(sim.ticks, i, c, null);
        _applied[i] = c.seq;
        _appliedAt[i] = sim.ticks + 1;
        _last[i] = sim.ticks;
        r.steer = c.steer;
        r.climb = c.climb;
        r.boostPressed = c.buttons & 1 != 0;
        r.rollPressed = c.buttons & 2 != 0;
        r.itemPressed = c.buttons & 4 != 0;
        r.specialPressed = c.buttons & 8 != 0;
        r.knifeHeld = c.buttons & 16 != 0;
        if (c.move != null) r.requestedMove = FlightMove.values[c.move!];
      } else if (sim.ticks - _last[i] >= 15) {
        r.steer = 0;
        r.climb = 0;
        r.knifeHeld = false;
      }
    }
    // Send actual controls immediately before each step. Reliable ordered
    // delivery lets a client reproduce cooldowns, ambushes and projectiles.
    final controls = [
      for (final r in sim.racers) ...[
        r.steer,
        r.climb,
        (r.boostPressed ? 1 : 0) |
            (r.rollPressed ? 2 : 0) |
            (r.itemPressed ? 4 : 0) |
            (r.specialPressed ? 8 : 0) |
            (r.knifeHeld ? 16 : 0),
        r.requestedMove?.index ?? -1,
      ],
    ];
    _steps.add(controls);
    _played.add(controls);
    sim.step();
    tally.observe(sim);
    for (var i = 0; i < sim.events.count; i++) {
      final e = sim.events[i];
      _events.add([
        sim.ticks,
        e.type.name,
        e.racer,
        e.other,
        e.kind,
        e.x,
        e.y,
        e.h,
      ]);
    }
  }

  /// The newest accepted control of a pilot. A restarted app continues here.
  int lastInput(String id) => _seen[members.indexOf(id)];

  /// What a pilot who saw the race up to [after] needs to play it on to
  /// [through]. The same controls lead to the same race, so nothing else is
  /// sent. Equal steps in a row are written once, after their number.
  Map<String, Object> catchUp(int after, int through) {
    final steps = <List<num>>[];
    for (var tick = after; tick < through; tick++) {
      final step = _played[tick];
      if (steps.isNotEmpty && _sameStep(steps.last, step)) {
        steps.last[0]++;
      } else {
        steps.add([1, ...step]);
      }
    }
    return {
      'after': after,
      'through': through,
      'steps': steps,
      'retired': [
        for (final [tick as int, seat, forfeit] in _allRetirements)
          if (tick >= after && tick < through) [tick - after, seat, forfeit],
      ],
    };
  }

  static bool _sameStep(List<num> counted, List<num> step) {
    for (var i = 0; i < step.length; i++) {
      if (counted[i + 1] != step[i]) return false;
    }
    return true;
  }

  /// Serialize once for the whole room every third tick. No private account
  /// identifiers leave the server. Only the seat index appears on the wire.
  Map<String, Object> takeFrame({bool includeTiming = false}) {
    final events = List.of(_events);
    _events.clear();
    final steps = List.of(_steps);
    _steps.clear();
    final retirements = List.of(_retirements);
    _retirements.clear();
    frameFrom = frameTo;
    frameTo = sim.ticks;
    return {
      if (retirements.isNotEmpty) 'retired': retirements,
      'steps': steps,
      'v': 1,
      'type': finished ? 'finish' : 'frame',
      if (finished)
        'stats': [for (var i = 0; i < members.length; i++) tally.of(sim, i)],
      'tick': sim.ticks,
      'phase': sim.phase.name,
      'time': sim.time,
      'countdown': sim.countdown,
      'ack': List.of(_applied),
      if (includeTiming) 'ackTick': List.of(_appliedAt),
      'events': events,
      ...raceRows(sim),
    };
  }
}
