/// Future-proofed match modes spanning v1.0 through v3.0+.
enum MatchMode {
  /// v1.0: Solo Campaign ("Blackbox Archive") vs WARDEN-AI.
  soloCampaign,

  /// v1.0: 1v1 Online Ranked ("Trench Duel") across the Tectonic Fault Line.
  rankedDuel,

  /// v1.0: Offline Skirmish / Practice vs selectable AI tier.
  skirmish,

  /// v2.0: 2-Player Co-Op ("Dual Tether") synchronized Sonar Ping escape.
  coopTether,

  /// v3.0: 3-Way Split-Screen ("Leviathan Pursuit").
  leviathanPursuit,
}

/// Viewport assignment role for multi-camera split-screen rendering.
enum TrenchViewportRole {
  primaryPlayer,
  rival,
  ally,
  leviathanThreat,
}

/// Core simulation, timing, and physics constants for HADAL: The Trench Protocol.
///
/// Sourced directly from `docs/HADAL Creative, Numerical Balance & Data Contracts.md`
/// and `docs/VISUAL_DESIGN_BIBLE.md` (390x844 logical viewport baseline).
abstract final class GameConstants {
  // Logical Viewport & Split-Screen Proportions (Portrait 9:16)
  static const double logicalViewportWidth = 390.0;
  static const double logicalViewportHeight = 844.0;
  static const double topRivalViewportFraction = 0.44;
  static const double faultLineDividerFraction = 0.04;
  static const double bottomPlayerViewportFraction = 0.52;

  // Pod Dimensions & Forgiving Core Hitbox
  static const double podVisualWidthPx = 42.0;
  static const double podVisualHeightPx = 76.0;
  static const double podHitboxWidthPx = 26.0;
  static const double podHitboxHeightPx = 56.0;
  static const double minNavigableChannelMultiplier = 2.2;

  // Descent & Steering Physics
  static const double baseDescentSpeedPxPerSec = 260.0;
  static const double maxDescentSpeedPxPerSec = 440.0;
  static const double diveBoostMultiplier = 1.45;
  static const double diveBoostCapacitorDrainPerSec = 4.0;
  static const double diveBrakeMultiplier = 0.62;
  static const double horizontalMaxThrustSpeedPxPerSec = 340.0;
  static const double horizontalAccelerationPxPerSecSq = 1450.0;
  static const double horizontalWaterDamping = 0.88;
  static const double maxBankAngleRadians = 0.42; // ±24 degrees
  static const double maxPhysicsDtSeconds = 0.05;

  // Hull PSI & Damage Values
  static const double startingHullPsi = 100.0;
  static const double basaltScrapeDamagePsi = 12.0;
  static const double basaltScrapeKnockbackSec = 0.35;
  static const double basaltScrapeIFramesSec = 0.60;
  static const double basaltHeadOnDamagePsi = 28.0;
  static const double thermalVentDamagePsiPerSec = 18.0;
  static const double jellySwarmDamagePsi = 5.0;
  static const double jellySwarmSlowFactor = 0.45;
  static const double jellySwarmSlowDurationSec = 2.5;
  static const double empDetonationDamagePsi = 22.0;
  static const double empThrusterDisableSec = 1.5;

  // Sonar Ping & Reactor Capacitor
  static const double reactorCapacitorMax = 100.0;
  static const double reactorBar1Threshold = 33.3;
  static const double reactorBar2Threshold = 66.6;
  static const double reactorBar3Threshold = 100.0;
  static const double passiveReactorTricklePerSec = 2.5;
  static const double directOreCapacitorFill = 14.0;
  static const int directOreScore = 25;
  static const double grazeRadiusPx = 28.0;
  static const double grazeOreCapacitorFill = 28.0;
  static const int grazeOreScore = 60;
  static const double sonarCooldownSeconds = 5.5;
  static const double sonarMaxRadiusPx = 320.0;
  static const double sonarExpandDurationSeconds = 0.8;
  static const double sonarRevealDurationSeconds = 3.0;
  static const double sonarPositionLeakSeconds = 2.5;

  // Simultaneous Breach Tie-Breaker & Match Timers
  static const int simultaneousBreachWindowMs = 200;
  static const double suddenDeathReservePsi = 1.0;
  static const double suddenDeathChasmWidthPx = 180.0;
  static const double suddenDeathDurationSeconds = 15.0;
  static const double defaultTimedSprintSeconds = 90.0;

  // Online Sync & Disconnect Handling (Phase 14)
  static const int networkBroadcastIntervalMs = 60; // ~16 Hz
  static const double signalInterferenceThresholdSeconds = 4.0;
  static const double technicalExtractionWinSeconds = 12.0;

  // Monetization Product IDs (Phase 15)
  static const String iapNoAdsLicense = 'hadal_no_ads_license';
  static const String iapShardsSmall = 'hadal_shards_small';
  static const String iapShardsLarge = 'hadal_shards_large';
  static const String iapTacticalPack = 'hadal_tactical_pack';
  static const String iapSeasonPass = 'hadal_season_pass';
}
