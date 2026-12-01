/// Every gameplay number from `docs/HADAL_V2_DESIGN.md` §2 lives here.
abstract final class DescentTuning {
  // Simulation
  static const double dt = 1.0 / 60.0;
  static const double trackWidth = 390.0;
  static const double finishY = 24000.0;
  static const double startY = 340.0;
  static const double countdownSeconds = 3.0;
  static const double launchWindowSeconds = 0.35;

  /// World px → displayed metres. Start 6,200 m, Lantern at 11,000 m.
  static const double metresStart = 6200.0;
  static const double metresPerPx = 0.2;

  // Descent
  static const double cruiseSpeed = 430.0;
  static const double boostMultiplier = 1.55;
  static const double boostSeconds = 1.2;
  static const double draftMultiplier = 1.14;
  static const double inkMultiplier = 0.78;
  static const double stunnedMultiplier = 0.35;
  static const double descentAccel = 520.0;
  static const double boostAccel = 1500.0;
  static const double descentDecel = 900.0;

  // Lateral
  static const double lateralMaxSpeed = 310.0;
  static const double lateralAccel = 2300.0;
  static const double lateralDamping = 7.0;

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
  static const double draftMinGap = 40.0;
  static const double draftMaxGap = 220.0;
  static const double draftLateral = 30.0;
  static const double draftDelay = 0.25;
  static const double draftBoostPerSec = 0.30;

  // Boost economy
  static const double boostMax = 3.0;
  static const double grazeRadius = 26.0;
  static const double grazeBoost = 0.34;
  static const double nearMissDistance = 10.0;
  static const double nearMissBoost = 0.12;

  // Supply caches
  static const double cacheRadius = 18.0;
  static const double cacheCooldown = 1.2;

  // Weapons (combat rulebook)
  static const double torpedoSpeed = 720.0;
  static const double torpedoLife = 1.4;
  static const double torpedoStun = 0.7;
  static const double novaRadius = 150.0;
  static const double novaGrow = 0.3;
  static const double novaStun = 0.5;
  static const double novaPush = 340.0;
  static const double lanceCharge = 0.45;
  static const double lanceLength = 950.0;
  static const double lanceHalfWidth = 12.0;
  static const double lanceStun = 0.9;
  static const double lanceShow = 0.3;
  static const double fusionSpeed = 520.0;
  static const double fusionLife = 1.1;
  static const double fusionRadius = 110.0;
  static const double fusionStun = 1.0;
  static const double flakSpeed = 640.0;
  static const double flakAngle = 0.6;
  static const double flakLife = 2.0;
  static const int flakBounces = 4;
  static const double flakStun = 0.45;
  static const double towSpeed = 680.0;
  static const double towLife = 0.65;
  static const double towYank = 120.0;
  static const double towSlingshot = 280.0;
  static const double towLock = 0.35;
  static const double swarmSpeed = 600.0;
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
  static const double ventReach = 150.0;
  static const double ventHalfHeight = 20.0;
  static const double ventPush = 1800.0;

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

  // Echo rubber band (bots only)
  static const double rubberAhead = 0.96;
  static const double rubberBehind = 1.05;
}
