import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// Whom the camera follows once the own race is over. It only reads the race.
class Spectator {
  /// The own finish stays in view for this long.
  static const settle = 1.6;

  /// A watched pilot's finish is seen before the camera moves on.
  static const linger = 1.2;

  Racer? _on;

  static bool _racing(Racer r) => !r.finished && !r.eliminated;

  /// Pilots still on the course, best place first.
  static Iterable<Racer> racing(RaceSim sim) =>
      sim.order.map((i) => sim.racers[i]).where(_racing);

  /// The pilot to watch, or null while the camera belongs to [me].
  Racer? follow(RaceSim sim, Racer? me) {
    final finish = me?.finishTime;
    if (!sim.authoritative || finish == null) return _on = null;
    var on = _on;
    if (on != null && !identical(sim.racers[on.index], on)) on = _on = null;
    if (sim.phase != RacePhase.racing) return on;
    if (sim.time - finish < settle) return on;
    if (on != null) {
      if (_racing(on)) return on;
      final end = on.finishTime;
      if (end != null && sim.time - end < linger) return on;
    }
    return _on = racing(sim).firstOrNull ?? on;
  }

  /// Moves on to the next pilot on the course.
  void next(RaceSim sim) {
    final on = _on;
    if (on == null) return;
    final all = racing(sim).toList();
    if (all.isEmpty) return;
    _on = all[(all.indexOf(on) + 1) % all.length];
  }
}
