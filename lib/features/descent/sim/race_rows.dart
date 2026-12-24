import 'package:hadal/features/descent/sim/race_sim.dart';

/// The shared world as the race host sends it. The phone builds the same rows
/// from its own simulation to check that both see the same race.
Map<String, List<Object>> raceRows(RaceSim sim) => {
  'order': List.of(sim.order),
  'hulls': [
    for (final r in sim.racers)
      [
        r.x,
        r.y,
        r.h,
        r.vx,
        r.vy,
        r.vh,
        r.hull,
        r.boostMeter,
        r.boostTimer,
        r.item?.name,
        r.special,
        r.specialTimer,
        r.aegisTimer,
        r.rollAngle,
        r.stunTimer,
        r.finishTime,
        r.lapSplits.toList(),
      ],
  ],
  'predators': [
    for (final p in sim.predators)
      if (p.active)
        [
          p.eyeX,
          p.y,
          p.height,
          p.age,
          p.stunnedUntil,
          p.strikeAt,
          p.hits,
          p.passed,
        ],
  ],
  'shots': [
    for (final s in sim.shots)
      if (s.active)
        [s.type.name, s.owner, s.target, s.x, s.y, s.h, s.vx, s.vy, s.vh],
  ],
  'caches': [
    for (var i = 0; i < sim.track.caches.length; i++)
      if (sim.track.caches[i].cooldown > 0) [i, sim.track.caches[i].cooldown],
  ],
  'tethers': [
    for (final t in sim.tethers)
      if (t.active) [t.owner, t.target, t.timer, t.net],
  ],
  'anchors': [
    for (final a in sim.anchors)
      if (a.active) [a.owner, a.x, a.y, a.h, a.age],
  ],
};
