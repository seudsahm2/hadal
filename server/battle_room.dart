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
///
/// Whoever waited longest gathers the pilots closest in rating. Each of them
/// joins once that wait makes up for the difference.
class BattleQueue {
  BattleQueue({this.patience = _anyone});

  /// How long a pilot waits, in ms, before racing somebody this many points
  /// apart. Never shrinks with the difference.
  final int Function(double gap) patience;
  static int _anyone(double _) => 0;

  static const seats = 6;
  final _joined = <String, ({int ms, double rating})>{};
  final votes = <String>{};
  ({int ms, List<String> seats})? _next;
  bool _stale = false;

  int get length => _joined.length;

  /// Longest wait first.
  Iterable<String> get waiting => _joined.keys;
  int wait(int ms) => length == 0 ? 0 : ms - _joined.values.first.ms;
  int waited(String id, int ms) => ms - _joined[id]!.ms;

  void vote(String id) {
    if (length < 2 || !_joined.containsKey(id)) return;
    if (!votes.add(id)) votes.remove(id);
    _stale = true;
  }

  /// [ms] can lie in the past for a pilot who had to search again.
  bool join(String id, int ms, {double rating = 0}) {
    if (id.isEmpty || _joined.containsKey(id)) return false;
    final later = [
      for (final e in _joined.entries)
        if (e.value.ms > ms) e,
    ];
    for (final e in later) {
      _joined.remove(e.key);
    }
    _joined[id] = (ms: ms, rating: rating);
    _joined.addEntries(later);
    _stale = true;
    return true;
  }

  void cancel(String id) {
    if (_joined.remove(id) == null) return;
    votes.remove(id);
    if (length < 2) votes.clear();
    _stale = true;
  }

  double _gap(String a, String b) =>
      (_joined[a]!.rating - _joined[b]!.rating).abs();

  /// This pilot and the closest others, longest wait first. What a pilot sees
  /// while searching, and whose votes count for them.
  List<String> near(String id) {
    if (length <= seats) return waiting.toList();
    final all = waiting.toList(),
        order = {for (final (i, other) in all.indexed) other: i};
    int longest(String a, String b) => order[a]!.compareTo(order[b]!);
    all.sort((a, b) {
      if (a == id || b == id) return a == id ? -1 : 1;
      final closer = _gap(id, a).compareTo(_gap(id, b));
      return closer != 0 ? closer : longest(a, b);
    });
    return all.take(seats).toList()..sort(longest);
  }

  /// When the grid around this pilot starts if nobody else comes, and who is
  /// on it by then.
  ({int ms, List<String> seats}) _grid(String id) {
    final since = _joined[id]!.ms, group = near(id);
    if (group.every(votes.contains)) return (ms: since, seats: group);
    final needs = [for (final other in group) patience(_gap(id, other))]
      ..sort();
    var start = math.max(25000, needs[1]);
    if (group.length >= 4) {
      start = math.min(start, math.max(4500, needs[3]));
    }
    if (group.length == seats) start = math.min(start, needs.last);
    return (
      ms: since + start,
      seats: [
        for (final other in group)
          if (patience(_gap(id, other)) <= start) other,
      ],
    );
  }

  /// When this pilot races if nobody else comes or leaves.
  int? startsAt(String id) {
    if (length < 2 || !_joined.containsKey(id)) return null;
    return [
      for (final other in waiting)
        if (_grid(other) case final g when g.seats.contains(id)) g.ms,
    ].reduce(math.min);
  }

  /// The next grid, once its time has come. Empty until then.
  List<String> next(int ms) {
    if (_stale) {
      _stale = false;
      _next = null;
      if (length >= 2) {
        for (final id in waiting) {
          final grid = _grid(id);
          if (_next == null || grid.ms < _next!.ms) _next = grid;
        }
      }
    }
    final due = _next;
    return due == null || due.ms > ms ? const [] : due.seats;
  }

  List<String> take(int ms) {
    final seats = next(ms);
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
