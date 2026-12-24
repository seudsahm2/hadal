import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// What each pilot did in one race, counted by the host. Everything follows
/// from the simulation, so a replay of the saved inputs counts the same.
class RaceTally {
  RaceTally(int seats)
    : _passes = List.filled(seats, 0),
      _ahead = List.filled(seats * seats, 0);

  /// Clear of the rival's hull. Two ships side by side trade the lead many
  /// times a second, which is not overtaking.
  static const clear = DescentTuning.podHalfSpan * 2;

  final List<int> _passes;

  /// Who was last clear ahead in a pair: 1 the lower seat, -1 the higher,
  /// 0 while the starting grid has not spread out yet.
  final List<int> _ahead;

  void observe(RaceSim sim) {
    final racers = sim.racers;
    for (var i = 0; i < racers.length; i++) {
      final a = racers[i];
      if (a.finished || a.eliminated) continue;
      for (var j = i + 1; j < racers.length; j++) {
        final b = racers[j];
        if (b.finished || b.eliminated) continue;
        final gap = a.y - b.y;
        if (gap.abs() <= clear) continue;
        final leader = gap > 0 ? 1 : -1;
        final pair = i * racers.length + j;
        if (_ahead[pair] == -leader) _passes[gap > 0 ? i : j]++;
        _ahead[pair] = leader;
      }
    }
  }

  /// Saved with the seat and shown on the results screen.
  Map<String, int> of(RaceSim sim, int seat) {
    final r = sim.racers[seat];
    return {
      'passes': _passes[seat],
      'hits': r.hitsLanded,
      'taken': r.hitsTaken,
      'breaches': r.breaches,
      'escapes': r.escapes,
    };
  }
}
