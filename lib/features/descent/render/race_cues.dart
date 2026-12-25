import 'package:hadal/features/descent/sim/predator.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

/// What the guardians ahead mean for [pilot]. [near] is true while one of them
/// can still strike. A stunned guardian never hides one that is awake.
({String text, bool near}) guardianCueFor(RaceSim sim, Racer? pilot) {
  if (pilot == null || pilot.finished || sim.phase != RacePhase.racing) {
    return (text: '', near: false);
  }
  Predator? awake, stunned;
  for (final jaw in sim.predators) {
    final distance = jaw.y - pilot.y;
    if (!jaw.active || distance < 0 || distance > jaw.warningRange(pilot.vy)) {
      continue;
    }
    if (jaw.stunnedUntil > sim.time) {
      if (stunned == null || jaw.y < stunned.y) stunned = jaw;
    } else if (awake == null || jaw.y < awake.y) {
      awake = jaw;
    }
  }
  if (awake != null) {
    final fire =
        pilot.item == PowerUp.apexTrident &&
        awake.canAim(pilot, sim.time) &&
        sim.lockTarget(pilot, PowerUp.apexTrident) == null;
    return (
      text: fire
          ? '${awake.name}    /    FIRE TRIDENT'
          : '${awake.name}    /    DODGE ${awake.side > 0 ? "LEFT" : "RIGHT"}',
      near: true,
    );
  }
  return (text: stunned == null ? '' : '${stunned.name} STUNNED', near: false);
}

/// The guided shot that reaches [me] first, if one is less than .82 s away.
Shot? incomingShot(RaceSim sim, Racer me) {
  if (me.cloakTimer > 0 || me.aegisShatter > 0) return null;
  Shot? nearest;
  var eta = .82;
  for (final s in sim.shots) {
    if (!s.active || !s.homing || s.target != me.index || s.owner == me.index) {
      continue;
    }
    final gap = me.y - s.y, closing = s.vy - me.vy;
    if (gap <= 0 || closing <= 0) continue;
    final seconds = gap / closing;
    if (seconds < eta && seconds < s.life - s.age) {
      eta = seconds;
      nearest = s;
    }
  }
  return nearest;
}
