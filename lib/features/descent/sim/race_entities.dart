import 'dart:math' as math;
import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/exact_math.dart' as exact;
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Internal projectile / effect kinds the sim flies. Players never pick
/// these directly: power-ups ([PowerUp]) and ship specials fire them.
enum WeaponType {
  cavitationTorpedo,
  hydroShockNova,
  trenchBouncerFlak,
  vortexTowHarpoon,
  bioluminescentSwarm,
  tridentBolt,
}

extension WeaponTypeInfo on WeaponType {
  /// Projectile sprite (render fallback).
  String get asset => switch (this) {
    WeaponType.cavitationTorpedo => 'proj_cavitation_torpedo.png',
    WeaponType.hydroShockNova => 'proj_hydro_shock_nova.png',
    WeaponType.trenchBouncerFlak => 'proj_trench_bouncer_flak.png',
    WeaponType.vortexTowHarpoon => 'proj_vortex_tow_harpoon.png',
    WeaponType.bioluminescentSwarm => 'wpn_bioluminescent_swarm.png',
    WeaponType.tridentBolt => 'proj_abyssal_rail_lance.png',
  };
}

/// The 8 v3 track power-ups (Balance doc §3), collected from track orbs.
/// Each fires through the sim's proven projectile kinds ([WeaponType]) or a
/// dedicated effect (shield, trap, blink, disruptor).
enum PowerUp {
  apexTrident,
  stingerSwarm,
  helixNova,
  forceAegis,
  anchorVortex,
  slipwarpSurge,
  sonarDisruptor,
  pulsenetHook,
}

enum PowerUpRole { attack, defense, trap, speed, disruption, control }

extension PowerUpInfo on PowerUp {
  String get label => switch (this) {
    PowerUp.apexTrident => 'APEX TRIDENT',
    PowerUp.stingerSwarm => 'STINGER SWARM',
    PowerUp.helixNova => 'HELIX NOVA',
    PowerUp.forceAegis => 'FORCE AEGIS',
    PowerUp.anchorVortex => 'ANCHOR VORTEX',
    PowerUp.slipwarpSurge => 'SLIPWARP SURGE',
    PowerUp.sonarDisruptor => 'SONAR DISRUPTOR',
    PowerUp.pulsenetHook => 'PULSE-NET HOOK',
  };

  /// One-line "how to use it" shown when picked up.
  String get hint => switch (this) {
    PowerUp.apexTrident => '3 piercing bolts straight ahead',
    PowerUp.stingerSwarm => '6 homing micro-missiles',
    PowerUp.helixNova => 'Blast everyone close to you',
    PowerUp.forceAegis => 'Shield: blocks the next big hit',
    PowerUp.anchorVortex => 'Drop a gravity snare behind you',
    PowerUp.slipwarpSurge => 'Blink forward, then surge',
    PowerUp.sonarDisruptor => 'Scramble the rival ahead',
    PowerUp.pulsenetHook => 'Hook a rival, stall their thrusters',
  };

  PowerUpRole get role => switch (this) {
    PowerUp.apexTrident || PowerUp.stingerSwarm || PowerUp.helixNova => PowerUpRole.attack,
    PowerUp.forceAegis => PowerUpRole.defense,
    PowerUp.anchorVortex => PowerUpRole.trap,
    PowerUp.slipwarpSurge => PowerUpRole.speed,
    PowerUp.sonarDisruptor => PowerUpRole.disruption,
    PowerUp.pulsenetHook => PowerUpRole.control,
  };

  /// Canonical v3 asset id (assets/models/powerups, Cat 5 audio).
  String get assetId => switch (this) {
    PowerUp.apexTrident => 'pwr_apex_trident',
    PowerUp.stingerSwarm => 'pwr_stinger_swarm',
    PowerUp.helixNova => 'pwr_helix_nova',
    PowerUp.forceAegis => 'pwr_force_aegis',
    PowerUp.anchorVortex => 'pwr_anchor_vortex',
    PowerUp.slipwarpSurge => 'pwr_slipwarp_surge',
    PowerUp.sonarDisruptor => 'pwr_sonar_disruptor',
    PowerUp.pulsenetHook => 'pwr_pulsenet_hook',
  };
}

/// Gravity snare left by Anchor Vortex.
class AnchorTrap {
  double x = 0, y = 0, h = DescentTuning.cruiseAltitude, age = 0;
  int owner = -1;
  bool active = false;
}

enum RacePhase { countdown, racing, finished }

/// Event formats (career & quick play).
enum RaceMode { race, duel, timeTrial, elimination, echoTrail, targetRange }

extension RaceModeInfo on RaceMode {
  String get label => switch (this) {
    RaceMode.race => 'RACE',
    RaceMode.duel => 'BOSS DUEL',
    RaceMode.timeTrial => 'TIME TRIAL',
    RaceMode.elimination => 'PRESSURE COLLAPSE',
    RaceMode.echoTrail => 'ECHO TRAIL',
    RaceMode.targetRange => 'TARGET RANGE',
  };

  String get howTo => switch (this) {
    RaceMode.race => 'Be first to touch the Lantern.',
    RaceMode.duel => 'One rival. One Lantern. Beat the boss to win their ship.',
    RaceMode.timeTrial => 'No rivals. Beat the clock to the Lantern.',
    RaceMode.elimination =>
      'Every 12 seconds the trench collapses on whoever is LAST.',
    RaceMode.echoTrail =>
      'Chase the Echo ahead and collect the Lumen it drops.',
    RaceMode.targetRange =>
      'Shoot the drifting drone-mines before time runs out.',
  };
}

enum FlightMove {
  port('SLIP LEFT'), starboard('SLIP RIGHT'), rise('VAULT'), dive('DIVE'), brake('BRAKE TURN');
  const FlightMove(this.title);
  final String title;
}

class Racer {
  Racer({
    required this.index,
    required this.pilot,
    required this.isHuman,
    required this.callsign,
    required this.loadout,
    this.botTier = 2,
  });

  final int index;
  final PilotSpec pilot;
  final ShipLoadout loadout;
  final bool isHuman;
  final String callsign;
  final int botTier;

  /// Hull integrity (Phase V3-3, "breach & reboot"): hits chip it; at 0 the
  /// hull breaches, the ship limps through an emergency reboot and comes back
  /// with part of its hull. Nobody is knocked out of a race.
  late double hull = loadout.maxHull;
  double get maxHull => loadout.maxHull;
  double breachTimer = 0;
  double hullGrace = 0;
  int breaches = 0;
  bool get breached => breachTimer > 0;
  bool get hullCritical => hull < maxHull * HullTuning.criticalFraction;

  double x = 0;
  double y = 0;
  double vx = 0;
  double vy = 0;
  double prevX = 0;
  double prevY = 0;

  /// Altitude above the course floor and its rate (3D flight).
  double h = DescentTuning.cruiseAltitude;
  double vh = 0;
  double prevH = DescentTuning.cruiseAltitude;

  // Inputs (edge-triggered buttons are consumed by the sim).
  double steer = 0;

  /// Climb input −1 (dive) … +1 (climb).
  double climb = 0;

  /// Skill moves: tap = barrel roll, hold = knife-edge.
  bool rollPressed = false;
  bool knifeHeld = false;
  bool boostPressed = false;
  bool itemPressed = false;

  double boostMeter = 0;
  double boostTimer = 0;
  double stunTimer = 0;
  double steerLock = 0;
  double draftTime = 0;
  double sporeTimer = 0;
  double viewInk = 0;
  double scrapeCooldown = 0;
  double jellyCooldown = 0;
  double creatureCooldown = 0;
  double bumpCooldown = 0;
  double ventCooldown = 0;
  double hitFlash = 0;
  double bank = 0;
  bool inKelp = false;
  bool inCurrent = false;

  /// Nose pitch (radians, + = up): climbs follow the nose.
  double pitch = 0;

  // Last surface contact (for spark trails).
  double contactX = 0, contactY = 0, contactH = 0, contactTimer = 0;

  // Anti-trap: time spent crawling against rock, and the rescue lift.
  double stuckTime = 0;
  double rescueTimer = 0;

  // Skill moves.
  FlightMove? requestedMove, move;
  double moveTime = 0;
  int cleanPasses = 0, missedPasses = 0;
  int lastContact = -1, lastPass = -1;
  double rollTimer = 0;
  double rollCooldown = 0;
  double rollDir = 1;
  double knife = 0; // 0 level … 1 fully on edge (smoothed)
  int stunts = 0;

  // Physical tumble from impacts (damped springs, radians).
  double tumbleRoll = 0;
  double tumbleRollV = 0;
  double tumbleYaw = 0;
  double tumbleYawV = 0;
  double tumblePitch = 0;
  double tumblePitchV = 0;

  /// Total visual roll of the hull right now (bank + knife + roll + tumble).
  double get rollAngle {
    final barrel = rollTimer > 0
        ? rollDir * (1 - rollTimer / DescentTuning.rollSeconds) * 6.283185307179586
        : 0.0;
    final k = knife * (bank >= 0 ? 1.5708 : -1.5708);
    final tilt = switch (move) {
      FlightMove.port => -1.0,
      FlightMove.starboard => 1.0,
      _ => 0.0,
    };
    final flick = tilt * exact.sin(moveTime * math.pi / .36) * .89;
    return bank * (1 - knife) + k + barrel + tumbleRoll + flick;
  }

  bool get rolling => rollTimer > 0;

  // Ship special (the hull's signature active; charges over its cooldown).
  double special = 0;
  double specialTimer = 0;

  /// Shkval Salvo: torpedoes still to launch, and time to the next one.
  int salvoLeft = 0;
  double salvoTimer = 0;

  /// Flak Curtain: time to the next rear flak burst.
  double flakTimer = 0;
  double cloakTimer = 0;
  bool specialPressed = false;
  bool eliminated = false;
  int orbs = 0;
  int score = 0;
  int specialsUsed = 0;
  int creatureGrazes = 0;

  /// Times the guardian snapped at this ship and missed.
  int escapes = 0;
  double weaponCooldown = 0;

  ShipSpecial get shipSpecial => loadout.ship.special;
  bool get specialActive => specialTimer > 0;
  bool isUsing(ShipSpecial s) => specialTimer > 0 && loadout.ship.special == s;
  bool get specialReady => special >= 1;
  bool get active => !eliminated;

  /// Held power-up (fire with the POWER-UP button).
  PowerUp? item;

  /// Force Aegis dome (blocks the next hit) and speed surges (Slipwarp,
  /// aegis deflect): target speed x [surgeMul] while [surgeTimer] runs.
  double aegisTimer = 0;

  /// After the dome blocks a hit it shatters over 0.3 s, soaking up the rest
  /// of that volley (all 3 trident bolts, the whole stinger swarm).
  double aegisShatter = 0;
  double surgeTimer = 0;
  double surgeMul = 1;

  /// Who last landed an attack on this racer, and when (sim time): credits
  /// a hull breach to the attacker.
  int lastHitBy = -1;
  double lastHitAt = -9;
  double lastDamageAt = -99;

  /// Sonar Disruptor scramble (HUD + muffled audio / bot steering wobble).
  double disruptTimer = 0;

  /// Inside an Anchor Vortex snare (refreshed every tick while inside).
  double anchoredTimer = 0;

  bool get shielded => aegisTimer > 0;
  bool get disrupted => disruptTimer > 0;
  bool launchQueued = false;
  bool launchFouled = false;

  double? finishTime;
  final lapSplits=<double>[];
  int place = 0;
  int grazes = 0;
  int lumen = 0;
  int hitsLanded = 0;
  int hitsTaken = 0;
  int bumps = 0;

  bool get finished => finishTime != null;
  bool get stunned => stunTimer > 0;
  bool get boosting => boostTimer > 0;
  bool get drafting => draftTime >= DescentTuning.draftDelay;

  /// Unit vector of the hull's nose (pods dive nose-down, banking into turns).
  double get noseX {
    final t = (vx / (vy > 400 ? vy : 400)).clamp(-0.45, 0.45);
    return t / _sqrt1p(t * t);
  }

  double get noseY {
    final x = noseX;
    return _sqrt1p(-x * x);
  }

  /// sqrt(1 + a) for small |a| (deterministic, no dart:math).
  static double _sqrt1p(double a) {
    var g = 1.0 + a / 2;
    for (var i = 0; i < 4; i++) {
      g = 0.5 * (g + (1 + a) / g);
    }
    return g;
  }

}

/// Lumen orb dropped by the Echo Trail leader.
class Orb {
  double x = 0, y = 0, h = DescentTuning.cruiseAltitude, age = 0;
  bool active = false;
}

/// Drifting drone-mine in Target Range.
class Drone {
  Drone(this.baseX, this.y, this.amp, this.freq, this.phase, [this.h = DescentTuning.cruiseAltitude]);
  final double baseX;
  final double y;
  final double h;
  final double amp;
  final double freq;
  final double phase;
  bool alive = true;
  double xAt(double t) => baseX + amp * _s(t * freq + phase);
  static double _s(double a) {
    // Cheap deterministic sine (range-reduced Bhaskara approximation).
    const twoPi = 6.283185307179586;
    var x = a % twoPi;
    if (x < 0) x += twoPi;
    final neg = x > 3.141592653589793;
    if (neg) x -= 3.141592653589793;
    final v =
        16 *
        x *
        (3.141592653589793 - x) /
        (49.34802200544679 - 4 * x * (3.141592653589793 - x));
    return neg ? -v : v;
  }
}

/// Bioluminescent spore / ink cloud (from burst urchins): blocks vision.
class InkCloud {
  double x = 0, y = 0, h = DescentTuning.cruiseAltitude, age = 0;
  bool active = false;
  int owner = -1;
  int hitMask = 0;
  double get radius {
    final grow = (0.3 + age / 0.4 * 0.7).clamp(0.0, 1.0);
    final fade = age > DescentTuning.sporeLifetime - 1.0
        ? (DescentTuning.sporeLifetime - age).clamp(0.0, 1.0)
        : 1.0;
    return DescentTuning.sporeRadius * grow * (0.6 + 0.4 * fade);
  }
}

/// One shared inbound swim per lap. The race clock drives every transform.
/// Station is the furthest upstream reveal point, y is the moving bite plane.
class ReefDragon {
  ReefDragon(this.station, this.side, this.midX, this.baseH,
      {required this.swimSpeed, required this.lane, required this.phase,
       required this.runLength})
      : y = station, prevY = station;
  final double station, side, midX, baseH, swimSpeed, lane, phase, runLength;
  double y, prevY;
  double age = 0, previousAge = 0;
  bool departed = false;
  int hits = 0, warned = 0, passed = 0;
  double stunnedUntil = 0, strikeAt = -10, wokeAt = double.infinity;
  static const strikeTime = .14;
  static const reach = 69.0;
  double warningRange(double speed) => math.max(1150, (speed+swimSpeed)*1.04);
  double xAt(double elapsed) => midX + side * (lane + 24 * exact.sin(phase+elapsed*3.1));
  double hAt(double elapsed) => baseH + 13*exact.cos(phase+elapsed*3.8);
  double get eyeX => xAt(age);
  double get height => hAt(age);
  double get escapeX => midX - side*109;
  double get travel => station-y;
  double get fade => math.min((runLength-travel)/105,age/.18).clamp(0.0,1.0);
  bool get active => wokeAt.isFinite && !departed;

  void advance(double now, double dt, Iterable<Racer> racers) {
    prevY = y;
    previousAge = age;
    if (departed) return;
    if (!wokeAt.isFinite) {
      for (final r in racers) {
        if (!r.finished && !r.eliminated && r.y <= y && y-r.y <= warningRange(r.vy)) {
          wokeAt = now;
          break;
        }
      }
      if (!wokeAt.isFinite) return;
    }
    age += dt;
    y -= swimSpeed * dt;
    if (travel >= runLength) departed = true;
  }

  double extension(double time) {
    if (!active) return 0;
    final u = ((time-wokeAt)/.46).clamp(0.0,1.0);
    final clear = stunnedUntil - time;
    final retreat = math.min((4-clear)*4, clear*2).clamp(0.0, 1.0);
    return (1-(1-u)*(1-u)*(1-u))*(1-retreat);
  }

  double throatX(double time) => xAt(age);
  bool canAim(Racer r, double time) {
    final gap = y-r.y;
    return active && gap > 115 && gap < 780 && time >= stunnedUntil &&
        extension(time) > .78 && (r.x-eyeX).abs() < math.min(140,gap*.64) &&
        (r.h-height).abs() < 86;
  }

  bool threatens(double x, double h, [double f=1]) {
    final t=previousAge+(age-previousAge)*f;
    final dx=(x-xAt(t))/reach, dz=(h-hAt(t))/68;
    return dx*dx + dz*dz <= 1;
  }
}

/// A travelling projectile (torpedo, fusion shell, flak, harpoon, swarm bolt).
class Shot {
  WeaponType type = WeaponType.cavitationTorpedo;
  double x = 0, y = 0, vx = 0, vy = 0, age = 0, life = 1;
  double h = DescentTuning.cruiseAltitude, vh = 0;
  bool active = false;
  int owner = -1;
  int bounces = 0;

  /// Steers toward the nearest visible rival ahead (swarm bolts, Shkval).
  bool homing = false;

  /// Racers already hit (piercing Apex Trident bolts hit each hull once).
  int hitMask = 0;

  /// A harpoon fired as the Pulse-Net Hook (stall instead of a tow).
  bool net = false;

  /// Auto-locked target (racer index) a homing shot steers for; -1 = seek
  /// the nearest rival ahead.
  int target = -1;

  /// Shots fired together (one Trident volley) share an id: one hit per hull.
  int volley = 0;
}

/// Hydro-Shock Nova ring, centred on its owner.
class Pulse {
  double x = 0, y = 0, h = DescentTuning.cruiseAltitude, age = 0;
  bool active = false;
  int owner = -1;
  int hitMask = 0;
  double get radius =>
      PowerUpTuning.novaRadius * (age / DescentTuning.novaGrow).clamp(0.0, 1.0);
}

/// Visual + mechanical tow line after a harpoon hit.
class Tether {
  bool active = false;
  int owner = -1;
  int target = -1;
  double timer = 0;

  /// Pulse-Net Hook (vs. a plain harpoon tow).
  bool net = false;
}

enum RaceEventType {
  countdownTick,
  dive,
  launchBoost,
  launchFoul,
  boost,
  graze,
  nearMiss,
  scrape,
  headOn,
  bump,
  pickup,
  weaponFire,
  itemUse,
  aegisBlock,
  anchored,
  disrupted,
  shotHit,
  shotImpact,
  novaHit,
  flakBounce,
  towHit,
  swarmHit,
  jellyCleared,
  jellyShock,
  creatureShock,
  creatureGraze,
  urchinBurst,
  sporeHit,
  kelpEnter,
  currentEnter,
  ventBlast,
  draftStart,
  finish,
  specialFire,
  specialReady,
  eliminated,
  eliminationWarn,
  orbCollect,
  droneHit,
  droneCrash,
  barrelRoll,
  flightMove,
  knifeThread,
  wingClip,
  ringPass,
  lap,
  hullCritical,
  hullBreach,
  hullRebooted,
  dragonWarning,
  dragonBite,
  dragonStagger,
}

class RaceEvent {
  RaceEventType type = RaceEventType.dive;
  int racer = -1;
  int other = -1;
  int kind = -1;
  double x = 0;
  double y = 0;

  /// Altitude of the event (−1 = use the racer's altitude).
  double h = -1;
}

/// Fixed-capacity event buffer: zero allocations per step.
class RaceEventBuffer {
  RaceEventBuffer([int capacity = 128])
    : _items = List<RaceEvent>.generate(capacity, (_) => RaceEvent());

  final List<RaceEvent> _items;
  int count = 0;

  RaceEvent operator [](int i) => _items[i];

  void clear() => count = 0;

  void add(
    RaceEventType type,
    int racer,
    double x,
    double y, [
    int other = -1,
    int kind = -1,
    double h = -1,
  ]) {
    if (count >= _items.length) return;
    final e = _items[count++];
    e
      ..h = h
      ..type = type
      ..racer = racer
      ..other = other
      ..kind = kind
      ..x = x
      ..y = y;
  }
}
