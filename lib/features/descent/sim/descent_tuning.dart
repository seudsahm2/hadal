/// Every gameplay number from `docs/HADAL_V2_DESIGN.md` §2 lives here.
abstract final class DescentTuning {
  // Simulation
  static const double dt = 1.0 / 60.0;
  static const double trackWidth = 600.0;
  static const double finishY = 41070.0;
  static const double startY = 850.0;
  static const double countdownSeconds = 3.0;
  static const double launchWindowSeconds = 0.35;

  /// World px → displayed metres. Start 6,200 m, Lantern at 11,000 m.
  static const double metresStart = 6200.0;
  static const double metresPerPx = 0.116874;

  // Descent
  static const double cruiseSpeed = 950.0;
  static const double boostMultiplier = 1.55;
  static const double boostSeconds = 1.2;
  static const double draftMultiplier = 1.14;
  static const double inkMultiplier = 0.78;
  static const double stunnedMultiplier = 0.35;
  static const double descentAccel = 1150.0;
  static const double boostAccel = 3300.0;
  static const double descentDecel = 1900.0;

  // Vertical flight
  static const double cruiseAltitude = 70.0;
  static const double climbAccel = 2600.0;
  static const double maxBank = 0.62;
  static const double bankRate = 2.3;
  static const double maxPitch = 0.32;
  static const double pitchRate = 1.25;
  static const double climbResponse = 2.6;
  static const double climbMaxSpeed = 360.0;
  static const double climbDamping = 6.5;
  static const double roadCeiling = 300.0;
  static const double minAltitude = 12.0;

  // Skill moves
  static const double rollSeconds = 0.55;
  static const double rollCooldown = 1.1;
  static const double rollDash = 260.0;
  static const double rollBoost = 0.18;
  static const double knifeBoost = 0.6;

  // Physical collisions
  static const double wallRestitution = 0.18;
  static const double wallFriction = 0.985;
  static const double shipRestitution = 0.42;
  static const double shipRadius = 21.0;
  static const double wingSpan = 31.0;

  // Lateral
  static const double lateralMaxSpeed = 440.0;
  static const double lateralAccel = 2200.0;
  static const double lateralDamping = 3.2;

  // Bodies
  static const double podRadius = 15.0;
  static const double podHalfSpan = 20.0;

  // Collisions
  static const double scrapeSpeedFactor = 0.62;
  static const double scrapeBounce = 0.45;
  static const double scrapeCooldown = 0.35;
  static const double headOnSpeedFactor = 0.30;
  static const double headOnStun = 0.35;
  static const double bumpRestitution = 0.7;

  // Draft
  static const double draftMinGap = 70.0;
  static const double draftMaxGap = 420.0;
  static const double draftLateral = 40.0;
  static const double draftDelay = 0.25;
  static const double draftBoostPerSec = 0.30;

  // Boost economy
  static const double boostMax = 3.0;
  static const double grazeRadius = 30.0;
  static const double grazeBoost = 0.34;
  static const double nearMissDistance = 10.0;
  static const double nearMissBoost = 0.12;

  // Supply caches
  static const double cacheRadius = 18.0;
  static const double cacheCooldown = 1.2;

  // Weapons (combat rulebook)
  static const double torpedoSpeed = 1650.0;
  static const double torpedoLife = 1.4;
  static const double torpedoStun = 0.7;
  static const double novaGrow = 0.3;
  static const double novaStun = 0.5;
  static const double novaPush = 340.0;
  static const double lanceCharge = 0.45;
  static const double lanceLength = 1500.0;
  static const double lanceHalfWidth = 12.0;
  static const double lanceStun = 0.9;
  static const double lanceShow = 0.3;
  static const double fusionSpeed = 1250.0;
  static const double fusionLife = 1.1;
  static const double fusionRadius = 110.0;
  static const double fusionStun = 1.0;
  static const double flakSpeed = 1450.0;
  static const double flakAngle = 0.6;
  static const double flakLife = 2.0;
  static const int flakBounces = 4;
  static const double flakStun = 0.45;
  static const double towSpeed = 1550.0;
  static const double towLife = 0.65;
  static const double towYank = 120.0;
  static const double towSlingshot = 280.0;
  static const double towLock = 0.35;
  static const double swarmSpeed = 1400.0;
  static const double swarmLife = 1.3;
  static const double swarmTurn = 1.4;
  static const double swarmStagger = 0.15;
  static const double cutterShow = 0.3;
  static const double cutterHalfHeight = 36.0;
  static const double cutterStun = 0.8;
  static const double shotRadius = 7.0;

  // Hazards
  static const double jellyRadius = 16.0;
  static const double jellyStun = 0.4;
  static const double jellySpeedFactor = 0.7;
  static const double ventPeriod = 3.2;
  static const double ventWarn = 1.0;
  static const double ventJet = 1.1;
  static const double ventReach = 170.0;
  static const double ventHalfHeight = 20.0;
  static const double ventPush = 2400.0;

  // Ecosystem
  static const double sporeRadius = 75.0;
  static const double sporeLifetime = 5.0;
  static const double sporeViewSeconds = 1.4;
  static const double urchinRadius = 14.0;
  static const double urchinRespawn = 15.0;
  static const double creatureStun = 0.6;
  static const double creatureDrain = 1.0;
  static const double creatureGrazeGap = 22.0;
  static const double creatureGrazeBoost = 0.35;
  static const double kelpDrag = 0.92;
  static const double currentBoost = 1.12;
  static const double currentHalfWidth = 24.0;
  static const double currentCharge = 0.15;
  static const double jellyClearSeconds = 6.0;

  /// Bot cruise pace by skill tier (1 easy .. 3 hard): the difficulty
  /// curve's main lever (test/difficulty_curve_test.dart).
  static const List<double> botPace = [0.88, 0.95, 1.0];

  // Echo rubber band (bots only)
  static const double rubberAhead = 0.94;
  static const double rubberBehind = 1.04;
}

/// Ship specials (Phase V3-2). Durations and cooldowns live on
/// `ShipSpecial`; these are the effect sizes, in sim units (cruise = 950/s).
abstract final class AbilityTuning {
  // Mag-Winch: auto-aimed harpoon at the nearest rival ahead, then a surge.
  static const double winchRange = 900.0;
  static const double winchSurge = 1.25;

  // Flak Curtain: rear bursts and shot-shredding radius behind the hull.
  static const double flakInterval = 0.25;
  static const double flakShredRadius = 170.0;

  // Sonar Concussion: forward cone.
  static const double concussionRange = 700.0;
  static const double concussionHalfWidth = 160.0;
  static const double concussionStun = 1.1;

  // Shkval Salvo: 4 torpedoes, staggered.
  static const int salvoCount = 4;
  static const double salvoInterval = 0.25;
  static const double salvoRange = 1400.0;
  static const double salvoStunMul = 1.5; // 1.35 before auto-lock made other attacks land more

  // Zero-Drag Warp.
  // The doc's 1.75x for 3.2 s won 78 % of mirror races (ability_balance_test):
  // ~2.4 s of free distance, nearly four boosts; 1.4x/2.6 s still won 47 %.
  // 1.3x/2.2 s: 40 %. 1.25x for 2.0 s ~ one boost of distance, plus the
  // warp's unique slip-through + stun immunity.
  static const double warpMultiplier = 1.25;

  // EMP Maelstrom: 360° pulse.
  static const double empRadius = 320.0;
  static const double empStun = 1.0;

  // Vortex Charge ram.
  static const double ramStun = 0.8;
  static const double ramPush = 320.0;
}

/// Hull HP (Phase V3-3). Damage values follow the Balance doc where it gives
/// them (scrape 6, head-on 22, creature strikes 20-35); weapons scale with
/// how hard they already stun.
abstract final class HullTuning {
  /// maxHull = base + span x strength rating (base 108 (raised from 90 for structure rides, see IMPLEMENTATION_PLAN_V3 Structure Allocation); doc: 100 at Tier 1 → 165 Tier 8).
  static const double base = 108.0;
  static const double span = 140.0;

  static const double criticalFraction = 0.25;
  static const double breachSeconds = 2.5;
  static const double breachSpeed = 0.3; // x cruise while rebooting
  // Playtest: rebooting at 40% with no way to heal meant a hit ship kept
  // breaching. A reboot restores the full hull (the 2.5 s crawl is the
  // penalty), and an undamaged hull slowly repairs itself.
  static const double rebootHull = 1.0; // of max
  static const double repairDelay = 3.0; // s without damage before repair
  static const double repairRate = 0.05; // of max per second
  static const double rebootGrace = 1.0; // s of invulnerability after
  static const double headOnGrace = 0.6; // doc: 0.6 s after a head-on

  static const double scrape = 6.0;
  static const double headOn = 22.0;
  // Clipping a Shelf passage. Once per passage, on top of the scrape.
  static const double passage = 22.0;
  static const double vent = 4.0;
  static const double jelly = 10.0;
  static const double creature = 22.0;
  static const double drone = 8.0;
  static const double torpedo = 20.0;
  static const double salvoTorpedo = 14.0;
  static const double flak = 9.0;
  static const double tow = 8.0;
  // Vortex Charge is already immune while ramming; 18 tipped it over the
  // balance band (2.24 mean place), 12 keeps it in.
  static const double ram = 12.0;
  static const double concussion = 16.0;
  static const double emp = 14.0;
}

/// Track power-ups (Balance doc §3; 1 m ≈ 9.4 sim units, from the nova's
/// 18 m = 170 units).
abstract final class PowerUpTuning {
  /// Pickup odds in %, per place (1st..4th), in [PowerUp] order (doc §3).
  static const List<List<int>> odds = [
    [10, 8, 5, 28, 26, 0, 15, 8],
    [22, 22, 12, 14, 12, 5, 8, 5],
    [20, 24, 18, 8, 6, 12, 6, 6],
    [15, 18, 22, 5, 4, 24, 4, 8],
  ];

  // Apex Trident: 3 piercing bolts, -26 HP, 0.65 s stagger. Auto-locked
  // bolts converge, so a volley hits each hull once (Shot.volley); breaches
  // stay occasional (hull_balance_test).
  static const double tridentSpread = 0.09;
  static const double tridentSpeed = 1900.0;
  static const double tridentLife = 1.5; // reaches a lock at the edge of view
  static const double tridentStun = 0.65;
  static const double tridentDamage = 26.0;

  /// Auto-lock: attack power-ups lock the nearest rival ahead within range
  /// (no aiming needed); Trident bolts then steer for the lock.
  // Ranges cover what a player sees ahead on screen; "I used it and nothing
  // happened" is measured by test/powerup_effect_rate_test.dart.
  static const double tridentLockRange = 1900.0;
  static const double tridentTurn = 2.6; // rad/s
  static const double swarmLockRange = 1700.0;
  static const double swarmTurn = 2.4; // power-up missiles (v2 swarm: 1.4)
  static const double hookLockRange = 1600.0;
  static const double hookSpeed = 1900.0;
  static const double hookLife = 1.3;
  static const double hookTurn = 3.0;

  /// Turn rate of a shot guided onto its auto-lock (predictive aim): it
  /// connects unless the target rolls, shields or ghosts.
  static const double guidedTurn = 10.0;

  // Stinger Swarm: 6 homing micro-missiles, -8 HP each, 3.5 s tracking.
  static const int swarmCount = 6;
  static const double swarmLife = 3.5;
  static const double swarmDamage = 8.0;

  // Helix Nova: -34 HP radial blast + knockback. Doc 18 m only touched a
  // rival alongside (54 % of uses hit nobody); 51 m reaches the pack.
  static const double novaDamage = 34.0;
  static const double novaRadius = 480.0;

  // Force Aegis: 5 s dome, blocks 1 heavy hit, +15 % deflect boost.
  static const double aegisSeconds = 5.0;
  static const double aegisDeflectBoost = 1.15;
  static const double aegisDeflectSeconds = 1.0;
  static const double aegisShatterSeconds = 0.3;

  // Anchor Vortex: rear snare, 4.5 s, 14 m pull, -45 % speed.
  static const double anchorSeconds = 4.5;
  static const double anchorRadius = 130.0;
  static const double anchorSlow = 0.55;
  static const double anchorPull = 260.0;
  static const double anchorDropBehind = 90.0;

  // Slipwarp Surge: +22 m blink, then a surge. The doc's 1.65x / 2.5 s was a
  // near-guaranteed overtake (+0.72 places per use vs same-place baseline,
  // powerup_balance_test); 1.4x / 2.0 s (+0.47) keeps it the strongest
  // catch-up tool now that auto-locked attacks knock rivals down more.
  static const double slipBlink = 210.0;
  static const double slipMultiplier = 1.4;
  static const double slipSeconds = 2.0;

  // Sonar Disruptor: scrambles the rival ahead 2.5 s (HUD + 650 Hz LPF for
  // a human, wobbling steering for a bot).
  static const double disruptRange = 1900.0;
  static const double disruptSeconds = 2.5;

  // Pulse-Net Hook: yanks a rival, -30 % speed, 1.1 s thruster stall.
  static const double hookStun = 1.1;
  static const double hookSpeedFactor = 0.7;
  static const double hookDamage = 6.0;
}

/// Designer structures should feel like threading scenery, not a pinball
/// table (playtest: "bumped again and again"). Grazes slide; the human gets
/// a pilot assist toward the open line.
abstract final class StructureTuning {
  /// Contacts below this severity (share of speed into the rock) are grazes.
  static const double grazeSeverity = 0.55;

  /// Forward speed lost per graze (scrape cooldown applies).
  static const double grazeSpeedLoss = 0.015;

  /// Pull toward the racing line with the stick idle (1/s^2 on the offset).
  static const double assistPull = 8.0;

  /// Extra push away from rock about to be hit.
  static const double assistAvoid = 14.0;

  /// How far ahead the assist looks (seconds of travel).
  static const double assistLookAhead = 0.22;
}
