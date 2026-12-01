import 'package:hadal/features/descent/sim/descent_tuning.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// The 8 direct-fire weapons (HADAL combat rulebook, playtest #1).
enum WeaponType {
  cavitationTorpedo,
  hydroShockNova,
  abyssalRailLance,
  depthChargeFusion,
  trenchBouncerFlak,
  vortexTowHarpoon,
  bioluminescentSwarm,
  cryoWakeCutter,
}

extension WeaponTypeInfo on WeaponType {
  String get label => switch (this) {
    WeaponType.cavitationTorpedo => 'CAVITATION TORPEDO',
    WeaponType.hydroShockNova => 'HYDRO-SHOCK NOVA',
    WeaponType.abyssalRailLance => 'ABYSSAL RAIL-LANCE',
    WeaponType.depthChargeFusion => 'FUSION SHELL',
    WeaponType.trenchBouncerFlak => 'BOUNCER FLAK',
    WeaponType.vortexTowHarpoon => 'TOW-HARPOON',
    WeaponType.bioluminescentSwarm => 'SWARM VOLLEY',
    WeaponType.cryoWakeCutter => 'CRYO WAKE CUTTER',
  };

  /// One-line "how to use it" shown when picked up.
  String get hint => switch (this) {
    WeaponType.cavitationTorpedo => 'Straight down your nose — line it up',
    WeaponType.hydroShockNova => 'Blast everyone close to you',
    WeaponType.abyssalRailLance => 'Pierces every rival in a straight line',
    WeaponType.depthChargeFusion => 'Huge splash — don\'t fire point-blank',
    WeaponType.trenchBouncerFlak => 'Bounces off walls and rocks',
    WeaponType.vortexTowHarpoon => 'Yank a rival back, slingshot forward',
    WeaponType.bioluminescentSwarm => '5 seeking bolts — hard to dodge',
    WeaponType.cryoWakeCutter => 'Side beams — hits rivals beside you',
  };

  String get asset => switch (this) {
    WeaponType.cavitationTorpedo => 'proj_cavitation_torpedo.png',
    WeaponType.hydroShockNova => 'proj_hydro_shock_nova.png',
    WeaponType.abyssalRailLance => 'proj_abyssal_rail_lance.png',
    WeaponType.depthChargeFusion => 'proj_depth_charge_fusion.png',
    WeaponType.trenchBouncerFlak => 'proj_trench_bouncer_flak.png',
    WeaponType.vortexTowHarpoon => 'proj_vortex_tow_harpoon.png',
    WeaponType.bioluminescentSwarm => 'wpn_bioluminescent_swarm.png',
    WeaponType.cryoWakeCutter => 'proj_cryo_wake_cutter.png',
  };

  /// Kinetic shots clear glass jellies; the Rail-Lance passes through them.
  bool get kinetic => this != WeaponType.abyssalRailLance && this != WeaponType.cryoWakeCutter;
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
    RaceMode.elimination => 'Every 12 seconds the trench collapses on whoever is LAST.',
    RaceMode.echoTrail => 'Chase the Echo ahead and collect the Lumen it drops.',
    RaceMode.targetRange => 'Shoot the drifting drone-mines before time runs out.',
  };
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

  double x = 0;
  double y = 0;
  double vx = 0;
  double vy = 0;
  double prevX = 0;
  double prevY = 0;

  // Inputs (edge-triggered buttons are consumed by the sim).
  double steer = 0;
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

  // Pilot special.
  double special = 0;
  double specialTimer = 0;
  double cloakTimer = 0;
  bool specialPressed = false;
  bool eliminated = false;
  int orbs = 0;
  int score = 0;
  int specialsUsed = 0;
  int creatureGrazes = 0;
  double weaponCooldown = 0;

  bool get specialActive => specialTimer > 0;
  bool get specialReady => special >= 1;
  bool get active => !eliminated;

  WeaponType? weapon;
  bool launchQueued = false;
  bool launchFouled = false;

  double? finishTime;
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
  double get noseX => _sin(bank);
  double get noseY => _cos(bank);

  static double _sin(double a) => a - a * a * a / 6 + a * a * a * a * a / 120;
  static double _cos(double a) => 1 - a * a / 2 + a * a * a * a / 24;
}

/// Lumen orb dropped by the Echo Trail leader.
class Orb {
  double x = 0, y = 0, age = 0;
  bool active = false;
}

/// Drifting drone-mine in Target Range.
class Drone {
  Drone(this.baseX, this.y, this.amp, this.freq, this.phase);
  final double baseX;
  final double y;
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
    final v = 16 * x * (3.141592653589793 - x) / (49.34802200544679 - 4 * x * (3.141592653589793 - x));
    return neg ? -v : v;
  }
}

/// Bioluminescent spore / ink cloud (from burst urchins): blocks vision.
class InkCloud {
  double x = 0, y = 0, age = 0;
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

/// A travelling projectile (torpedo, fusion shell, flak, harpoon, swarm bolt).
class Shot {
  WeaponType type = WeaponType.cavitationTorpedo;
  double x = 0, y = 0, vx = 0, vy = 0, age = 0, life = 1;
  bool active = false;
  int owner = -1;
  int bounces = 0;
}

/// Hydro-Shock Nova ring, centred on its owner.
class Pulse {
  double x = 0, y = 0, age = 0;
  bool active = false;
  int owner = -1;
  int hitMask = 0;
  double get radius => DescentTuning.novaRadius * (age / DescentTuning.novaGrow).clamp(0.0, 1.0);
}

/// Rail-Lance (vertical) or Cryo cutter (horizontal) beam.
class Beam {
  WeaponType type = WeaponType.abyssalRailLance;
  double x = 0, y0 = 0, y1 = 0, xl = 0, xr = 0, age = 0;
  bool active = false;
  bool fired = false;
  int owner = -1;
  int hitMask = 0;
}

/// Visual + mechanical tow line after a harpoon hit.
class Tether {
  bool active = false;
  int owner = -1;
  int target = -1;
  double timer = 0;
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
  shotHit,
  shotImpact,
  novaHit,
  lanceCharge,
  lanceFire,
  lanceHit,
  fusionBlast,
  flakBounce,
  towHit,
  swarmHit,
  cutterHit,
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
}

class RaceEvent {
  RaceEventType type = RaceEventType.dive;
  int racer = -1;
  int other = -1;
  int kind = -1;
  double x = 0;
  double y = 0;
}

/// Fixed-capacity event buffer: zero allocations per step.
class RaceEventBuffer {
  RaceEventBuffer([int capacity = 128])
    : _items = List<RaceEvent>.generate(capacity, (_) => RaceEvent());

  final List<RaceEvent> _items;
  int count = 0;

  RaceEvent operator [](int i) => _items[i];

  void clear() => count = 0;

  void add(RaceEventType type, int racer, double x, double y, [int other = -1, int kind = -1]) {
    if (count >= _items.length) return;
    final e = _items[count++];
    e
      ..type = type
      ..racer = racer
      ..other = other
      ..kind = kind
      ..x = x
      ..y = y;
  }
}
