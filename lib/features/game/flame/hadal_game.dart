import 'dart:ui' as ui;

import 'package:flame/camera.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/ai/ai_tier_profile.dart';
import 'package:hadal/features/ai/warden_ai_controller.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/game/flame/components/bathysphere_pod.dart';
import 'package:hadal/features/game/flame/components/tectonic_fault_line.dart';
import 'package:hadal/features/game/flame/shaders/hadal_shader_cache.dart';
import 'package:hadal/features/game/flame/sprites/hadal_sprite_cache.dart';
import 'package:hadal/features/game/flame/trench_world.dart';
import 'package:hadal/features/multiplayer/data/realtime_duel_channel.dart';

typedef TelemetrySyncCallback =
    void Function({
      required MatchPhase phase,
      required int depthMeters,
      required int hullPsi,
      required double reactorUnits,
      required int score,
      required int grazeCount,
      required double descentSpeedPxPerSec,
      required bool isBraking,
      required bool isBoosting,
      required bool isSlowedByJelly,
      required bool isOverheated,
      bool autoPilotEnabled,
      double sonarCooldownRemaining,
      bool isSonarLeakingPosition,
      int rivalHullPsi,
      int rivalDepthMeters,
      bool rivalSonarRevealActive,
      int rivalCapacitorBars,
      String rivalLaneLabel,
      bool isSiltActive,
      bool isGyroScrambled,
      bool isPressureSheared,
      bool isPhantomEchoActive,
      bool isEmpDisabled,
      double matchTimeRemainingSec,
      double suddenDeathRemainingSec,
      int rivalScore,
      String matchOutcomeReason,
      String rivalLabel,
      int sabotagesFired,
      int sonarPings,
      int eloDelta,
      int aiTier,
      bool isRivalSignalInterference,
    });

/// Core FlameGame for HADAL: The Trench Protocol.
///
/// Phase 7 mounts the horizontal split-screen architecture:
/// - Top 44% (`rivalCamera` -> `rivalWorld`)
/// - Middle 4% (`TectonicFaultLine` seismic divider)
/// - Bottom 52% (`playerCamera` -> `playerWorld`)
class HadalGame extends FlameGame with HasCollisionDetection {
  HadalGame({
    this.seed = 208901,
    this.podHull = PodHullId.vesperaDart,
    this.rivalHull,
    this.aiTier = WardenAiTier.tier3Warden,
    this.splitScreenEnabled = true,
    this.equippedDeck = SabotageRegistry.defaultDeck,
    this.onTelemetrySync,
    this.realtimeSession,
    HadalAudioEngine? audioEngine,
  }) : _audio = audioEngine ?? HadalAudioEngine.instance;

  final int seed;
  final PodHullId podHull;
  final PodHullId? rivalHull;
  final WardenAiTier aiTier;
  final bool splitScreenEnabled;
  final List<SabotageModuleId> equippedDeck;
  final TelemetrySyncCallback? onTelemetrySync;
  final RealtimeDuelSession? realtimeSession;
  final HadalAudioEngine _audio;

  late final WardenAiController wardenAi = WardenAiController(
    profile: AiTierProfile.of(aiTier),
    seed: seed,
  );

  /// Exact Extraction Beacon scoring contract (`CREATIVE_AND_DATA_SPECS.md`):
  /// `extractionScore = (depthMeters * 1.0) + (aetherOreCount * 2.5)`.
  static double computeExtractionScore({
    required double depthMeters,
    required int aetherOreCount,
  }) => (depthMeters * 1.0) + (aetherOreCount * 2.5);

  late final BathyspherePod playerPod;
  late final TrenchWorld playerWorld;
  late final CameraComponent playerCamera;

  late final BathyspherePod rivalPod;
  late final TrenchWorld rivalWorld;
  late final CameraComponent rivalCamera;

  TrenchWorld get trenchWorld => playerWorld;

  final HadalShaderCache shaderCache = HadalShaderCache();
  final HadalSpriteCache spriteCache = HadalSpriteCache();
  final TectonicFaultLine faultLine = TectonicFaultLine();

  final Paint _voidBgPaint = Paint();
  MatchPhase _phase = MatchPhase.descending;
  double _hullPsi = GameConstants.startingHullPsi;
  double _reactorUnits = 0.0;
  int _score = 0;
  int _grazeCount = 0;
  int _aetherOreCount = 0;
  int _sabotagesFiredCount = 0;
  int _sonarPingsCount = 0;
  bool autoPilotEnabled = false;
  double _autoPilotClock = 0.0;
  double _sonarCooldownTimer = 0.0;
  double _sonarLeakTimer = 0.0;

  // Phase 9 Match Resolution & Sudden Death state
  double _matchTimeRemainingSec = GameConstants.defaultTimedSprintSeconds;
  double _suddenDeathRemainingSec = 0.0;
  String _matchOutcomeReason = '';
  bool _playerPendingBreach = false;
  bool _rivalPendingBreach = false;
  double _playerBreachPendingTimer = 0.0;
  double _rivalBreachPendingTimer = 0.0;

  // Rival state (driven by Phase 10 WARDEN-AI / Realtime in Phase 14)
  double _rivalHullPsi = GameConstants.startingHullPsi;
  double _rivalReactorUnits = 0.0;
  int _rivalScore = 0;
  int _rivalAetherOreCount = 0;
  double _rivalSonarLeakTimer = 0.0;

  MatchPhase get phase => _phase;
  bool get isMatchOver =>
      _phase == MatchPhase.hullBreach || _phase == MatchPhase.victory;
  bool get isBreached => isMatchOver;
  bool get isSuddenDeath => _phase == MatchPhase.suddenDeath;
  bool get isSplitViewActive =>
      splitScreenEnabled && _phase != MatchPhase.suddenDeath;
  double get currentHullPsi => _hullPsi;
  double get currentReactorUnits => _reactorUnits;
  int get currentScore => _score;
  int get rivalScore => _rivalScore;
  double get matchTimeRemainingSec => _matchTimeRemainingSec;
  double get suddenDeathRemainingSec => _suddenDeathRemainingSec;
  double get sonarCooldownRemaining => _sonarCooldownTimer;
  bool get isSonarLeakingPosition => _sonarLeakTimer > 0.0;
  double get rivalHullPsi => _rivalHullPsi;
  bool get rivalSonarRevealActive => _rivalSonarLeakTimer > 0.0;

  @override
  Color backgroundColor() => HadalColors.abyssalVoidTop;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await shaderCache.preloadAll();
    await spriteCache.preloadAll(images);
    await _audio.preloadAll();
    _audio.ensureBgmLooping();
    faultLine.attachProgram(shaderCache.faultLineProgram);

    // 1. Player World & Pod (Bottom 52%)
    final hullStats = PodHullStats.fromId(podHull);
    playerPod = BathyspherePod(
      hullStats: hullStats,
      leftWallX: TrenchWorld.wallWidth,
      rightWallX: GameConstants.logicalViewportWidth - TrenchWorld.wallWidth,
      hullSprite: spriteCache.spriteForHull(podHull),
      onBasaltImpact: _handleBasaltImpact,
    )..position = Vector2(GameConstants.logicalViewportWidth * 0.5, 0.0);

    playerWorld = TrenchWorld(
      seed: seed,
      pod: playerPod,
      shaderCache: shaderCache,
      spriteCache: spriteCache,
      onOreCollected: _handleOreCollected,
      onThermalDrain: _handleThermalDrain,
      onJellyHit: _handleJellyHit,
      onEmpImpact: (dmg) {
        _audio.playSfx(HadalSfx.empDetonate);
        _applyDamage(
          dmg,
          impactX: playerPod.position.x,
          impactY: playerPod.position.y,
        );
      },
    );
    await add(playerWorld);

    playerCamera = CameraComponent(world: playerWorld);
    playerCamera.viewfinder.anchor = const Anchor(0.5, 0.38);
    playerCamera.viewfinder.position = Vector2(
      GameConstants.logicalViewportWidth * 0.5,
      0.0,
    );
    playerCamera.follow(playerPod, verticalOnly: true);
    await add(playerCamera);

    // 2. Rival World & Pod (Top 44%, identical deterministic seed)
    if (splitScreenEnabled) {
      final effectiveRivalHull = rivalHull ?? wardenAi.profile.assignedHull;
      final rivalStats = PodHullStats.fromId(effectiveRivalHull);
      rivalPod = BathyspherePod(
        hullStats: rivalStats,
        leftWallX: TrenchWorld.wallWidth,
        rightWallX: GameConstants.logicalViewportWidth - TrenchWorld.wallWidth,
        hullSprite: spriteCache.spriteForHull(effectiveRivalHull),
        onBasaltImpact:
            ({
              required bool isHeadOn,
              required double impactX,
              required double impactY,
            }) {
              final baseDmg = isHeadOn
                  ? GameConstants.basaltHeadOnDamagePsi
                  : GameConstants.basaltScrapeDamagePsi;
              _applyRivalDamage(
                baseDmg * rivalPod.hullStats.damageTakenMultiplier,
                impactX: impactX,
                impactY: impactY,
              );
            },
      )..position = Vector2(GameConstants.logicalViewportWidth * 0.5, 0.0);

      rivalWorld = TrenchWorld(
        seed: seed,
        pod: rivalPod,
        shaderCache: shaderCache,
        spriteCache: spriteCache,
        onOreCollected: ({required bool isGraze}) {
          if (isMatchOver) return;
          final fill = isGraze
              ? GameConstants.grazeOreCapacitorFill
              : GameConstants.directOreCapacitorFill;
          _rivalReactorUnits = (_rivalReactorUnits + fill).clamp(
            0.0,
            GameConstants.reactorCapacitorMax,
          );
          _rivalScore += isGraze
              ? GameConstants.grazeOreScore
              : GameConstants.directOreScore;
          _rivalAetherOreCount++;
        },
        onThermalDrain: (dmg) => _applyRivalDamage(dmg),
        onJellyHit: () => _applyRivalDamage(
          GameConstants.jellySwarmDamagePsi *
              rivalPod.hullStats.damageTakenMultiplier,
        ),
        onEmpImpact: (dmg) => _applyRivalDamage(
          dmg,
          impactX: rivalPod.position.x,
          impactY: rivalPod.position.y,
        ),
      );
      await add(rivalWorld);

      rivalCamera = CameraComponent(world: rivalWorld);
      rivalCamera.viewfinder.anchor = const Anchor(0.5, 0.42);
      rivalCamera.viewfinder.position = Vector2(
        GameConstants.logicalViewportWidth * 0.5,
        0.0,
      );
      rivalCamera.follow(rivalPod, verticalOnly: true);
      await add(rivalCamera);
    }

    if (hasLayout) {
      _configureCameraViewports(size);
    }
  }

  void _configureCameraViewports(Vector2 gameSize) {
    if (gameSize.x <= 0 || gameSize.y <= 0) return;
    final zoom = gameSize.x / GameConstants.logicalViewportWidth;

    if (isSplitViewActive) {
      final topH = gameSize.y * GameConstants.topRivalViewportFraction;
      final bottomTop =
          gameSize.y *
          (GameConstants.topRivalViewportFraction +
              GameConstants.faultLineDividerFraction);
      final bottomH = gameSize.y * GameConstants.bottomPlayerViewportFraction;

      rivalCamera.viewport = FixedSizeViewport(gameSize.x, topH)
        ..position = Vector2(0, 0);
      rivalCamera.viewfinder.zoom = zoom;

      playerCamera.viewport = FixedSizeViewport(gameSize.x, bottomH)
        ..position = Vector2(0, bottomTop);
      playerCamera.viewfinder.zoom = zoom;
    } else {
      playerCamera.viewport = FixedSizeViewport(gameSize.x, gameSize.y)
        ..position = Vector2(0, 0);
      playerCamera.viewfinder.zoom = zoom;
    }
  }

  void _applyDamage(double dmg, {double? impactX, double? impactY}) {
    if (isMatchOver || _playerPendingBreach) return;
    _hullPsi = (_hullPsi - dmg).clamp(0.0, GameConstants.startingHullPsi);
    if (_hullPsi <= 0.0) {
      _onPlayerZeroPsi();
    } else if (impactX != null && impactY != null) {
      playerWorld.sparkLayer.emitDamageBurst(impactX, impactY);
    }
  }

  void _applyRivalDamage(double dmg, {double? impactX, double? impactY}) {
    if (!splitScreenEnabled || isMatchOver || _rivalPendingBreach) return;
    _rivalHullPsi = (_rivalHullPsi - dmg).clamp(
      0.0,
      GameConstants.startingHullPsi,
    );
    if (_rivalHullPsi <= 0.0) {
      _onRivalZeroPsi();
    } else if (impactX != null && impactY != null) {
      final sparkWorld = _phase == MatchPhase.suddenDeath
          ? playerWorld
          : rivalWorld;
      sparkWorld.sparkLayer.emitDamageBurst(impactX, impactY);
    }
  }

  void _onPlayerZeroPsi() {
    if (isMatchOver) return;
    _hullPsi = 0.0;
    _audio.playSfx(HadalSfx.hullBreach);
    playerPod.haltOnBreach();
    playerWorld.sparkLayer.emitDamageBurst(
      playerPod.position.x,
      playerPod.position.y,
    );
    if (_phase == MatchPhase.suddenDeath) {
      _resolveMatch(MatchPhase.hullBreach, 'SUDDEN DEATH HULL BREACH');
      return;
    }
    if (!splitScreenEnabled) {
      _resolveMatch(MatchPhase.hullBreach, 'HULL INTEGRITY FAILED');
      return;
    }
    if (_rivalPendingBreach) {
      _enterSuddenDeath();
      return;
    }
    _playerPendingBreach = true;
    _playerBreachPendingTimer = GameConstants.simultaneousBreachWindowMs / 1000.0;
    _emitTelemetry();
  }

  void _onRivalZeroPsi() {
    if (!splitScreenEnabled || isMatchOver) return;
    _rivalHullPsi = 0.0;
    rivalPod.haltOnBreach();
    final sparkWorld = _phase == MatchPhase.suddenDeath
        ? playerWorld
        : rivalWorld;
    sparkWorld.sparkLayer.emitDamageBurst(
      rivalPod.position.x,
      rivalPod.position.y,
    );
    if (_phase == MatchPhase.suddenDeath) {
      _resolveMatch(MatchPhase.victory, 'RIVAL BREACHED IN SUDDEN DEATH');
      return;
    }
    if (_playerPendingBreach) {
      _enterSuddenDeath();
      return;
    }
    _rivalPendingBreach = true;
    _rivalBreachPendingTimer = GameConstants.simultaneousBreachWindowMs / 1000.0;
    _emitTelemetry();
  }

  void _enterSuddenDeath() {
    _playerPendingBreach = false;
    _rivalPendingBreach = false;
    _playerBreachPendingTimer = 0.0;
    _rivalBreachPendingTimer = 0.0;
    _phase = MatchPhase.suddenDeath;
    _suddenDeathRemainingSec = GameConstants.suddenDeathDurationSeconds;
    _hullPsi = GameConstants.suddenDeathReservePsi;
    _rivalHullPsi = GameConstants.suddenDeathReservePsi;

    playerPod.isHalted = false;
    playerPod.invulnerableTimer = 1.0;
    playerPod.position.x = GameConstants.logicalViewportWidth * 0.5 - 32.0;

    if (splitScreenEnabled) {
      rivalPod.isHalted = false;
      rivalPod.invulnerableTimer = 1.0;
      if (rivalCamera.isMounted) {
        rivalCamera.removeFromParent();
      }
      if (rivalWorld.isMounted) {
        rivalWorld.removeFromParent();
      }
      if (rivalPod.isMounted) {
        rivalPod.removeFromParent();
      }
      rivalPod.position = Vector2(
        GameConstants.logicalViewportWidth * 0.5 + 32.0,
        playerPod.position.y,
      );
      final halfChasm = GameConstants.suddenDeathChasmWidthPx * 0.5;
      final center = GameConstants.logicalViewportWidth * 0.5;
      rivalPod.leftWallX = center - halfChasm;
      rivalPod.rightWallX = center + halfChasm;
      playerWorld.add(rivalPod);
    }

    playerWorld.isSuddenDeathChasm = true;
    playerWorld.pressureShearTimer = 0.0;
    if (hasLayout) {
      _configureCameraViewports(size);
    }
    _emitTelemetry();
  }

  void _resolveMatch(MatchPhase outcome, String reason) {
    if (isMatchOver) return;
    _phase = outcome;
    _matchOutcomeReason = reason;
    _playerPendingBreach = false;
    _rivalPendingBreach = false;
    playerPod.haltOnBreach();
    if (splitScreenEnabled) {
      rivalPod.haltOnBreach();
    }
    _emitTelemetry();
  }

  /// Restores `40%` Hull PSI via Emergency Hull Patch Rewarded Ad (`Phase 15`).
  void reviveWithEmergencyPatch({double psi = 40.0}) {
    if (_phase != MatchPhase.hullBreach) return;
    _phase = MatchPhase.descending;
    _matchOutcomeReason = '';
    _hullPsi = psi.clamp(1.0, GameConstants.startingHullPsi);
    playerPod.isHalted = false;
    playerPod.invulnerableTimer = 2.0;
    if (splitScreenEnabled) {
      rivalPod.isHalted = false;
    }
    _emitTelemetry();
  }

  void _handleBasaltImpact({
    required bool isHeadOn,
    required double impactX,
    required double impactY,
  }) {
    _audio.playSfx(isHeadOn ? HadalSfx.hullImpact : HadalSfx.hullScrape);
    final baseDmg = isHeadOn
        ? GameConstants.basaltHeadOnDamagePsi
        : GameConstants.basaltScrapeDamagePsi;
    final dmg = baseDmg * playerPod.hullStats.damageTakenMultiplier;
    _applyDamage(dmg, impactX: impactX, impactY: impactY);
  }

  void _handleOreCollected({required bool isGraze}) {
    if (isMatchOver) return;
    _aetherOreCount++;
    _audio.playSfx(isGraze ? HadalSfx.oreGraze : HadalSfx.oreCollect);
    if (isGraze) {
      _reactorUnits = (_reactorUnits + GameConstants.grazeOreCapacitorFill)
          .clamp(0.0, GameConstants.reactorCapacitorMax);
      _score += GameConstants.grazeOreScore;
      _grazeCount++;
    } else {
      _reactorUnits = (_reactorUnits + GameConstants.directOreCapacitorFill)
          .clamp(0.0, GameConstants.reactorCapacitorMax);
      _score += GameConstants.directOreScore;
    }
  }

  void _handleThermalDrain(double damagePsi) {
    _applyDamage(damagePsi);
  }

  void _handleJellyHit() {
    _audio.playSfx(HadalSfx.jellyShock);
    final dmg =
        GameConstants.jellySwarmDamagePsi *
        playerPod.hullStats.damageTakenMultiplier;
    _applyDamage(dmg);
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _voidBgPaint.shader = ui.Gradient.linear(
      Offset.zero,
      Offset(0, size.y),
      const [HadalColors.abyssalVoidTop, HadalColors.abyssalVoidBottom],
    );
    if (isLoaded) {
      _configureCameraViewports(size);
    }
  }

  @override
  void render(Canvas canvas) {
    canvas.drawRect(Rect.fromLTWH(0, 0, size.x, size.y), _voidBgPaint);
    super.render(canvas);

    if (isSplitViewActive && size.x > 0 && size.y > 0) {
      faultLine.render(canvas, Size(size.x, size.y));
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (isMatchOver) return;
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);

    // 1. 200ms Simultaneous Breach Buffer Check (Case A vs Case B)
    if (_phase == MatchPhase.descending) {
      if (_playerPendingBreach) {
        _playerBreachPendingTimer -= clampedDt;
        if (_playerBreachPendingTimer <= 0.0) {
          _resolveMatch(MatchPhase.hullBreach, 'HULL INTEGRITY FAILED');
          return;
        }
      }
      if (_rivalPendingBreach) {
        _rivalBreachPendingTimer -= clampedDt;
        if (_rivalBreachPendingTimer <= 0.0) {
          _resolveMatch(MatchPhase.victory, 'RIVAL HULL BREACHED');
          return;
        }
      }

      // 2. Case C: 90s Extraction Beacon Countdown
      _matchTimeRemainingSec = (_matchTimeRemainingSec - clampedDt).clamp(
        0.0,
        GameConstants.defaultTimedSprintSeconds,
      );
      if (_matchTimeRemainingSec <= 0.0) {
        final playerTotal = computeExtractionScore(
          depthMeters: playerPod.depthMeters,
          aetherOreCount: _aetherOreCount,
        );
        final rivalTotal = splitScreenEnabled
            ? computeExtractionScore(
                depthMeters: rivalPod.depthMeters,
                aetherOreCount: _rivalAetherOreCount,
              )
            : 0.0;
        if (!splitScreenEnabled || playerTotal >= rivalTotal) {
          _resolveMatch(MatchPhase.victory, 'EXTRACTION BEACON REACHED');
        } else {
          _resolveMatch(MatchPhase.hullBreach, 'OUTSCORED AT EXTRACTION');
        }
        return;
      }
    } else if (_phase == MatchPhase.suddenDeath) {
      // Case B: 15s Sudden Death Survival Timer in 180px Chasm
      _suddenDeathRemainingSec = (_suddenDeathRemainingSec - clampedDt).clamp(
        0.0,
        GameConstants.suddenDeathDurationSeconds,
      );
      if (_suddenDeathRemainingSec <= 0.0) {
        if (!splitScreenEnabled || _score >= _rivalScore) {
          _resolveMatch(MatchPhase.victory, 'SUDDEN DEATH SURVIVED');
        } else {
          _resolveMatch(MatchPhase.hullBreach, 'SUDDEN DEATH OUTSCORED');
        }
        return;
      }
    }

    if (isSplitViewActive) {
      faultLine.update(clampedDt);
      if (realtimeSession != null) {
        _stepRealtimeRival(clampedDt, realtimeSession!);
      } else {
        _stepWardenAi(clampedDt, rivalWorld);
      }
    } else if (_phase == MatchPhase.suddenDeath && splitScreenEnabled) {
      if (realtimeSession != null) {
        _stepRealtimeRival(clampedDt, realtimeSession!);
      } else {
        _stepWardenAi(clampedDt, playerWorld);
      }
    }

    if (autoPilotEnabled) {
      _stepAutoPilot(clampedDt);
    }

    if (_sonarCooldownTimer > 0.0) {
      _sonarCooldownTimer = (_sonarCooldownTimer - clampedDt).clamp(0.0, 10.0);
    }
    if (_sonarLeakTimer > 0.0) {
      _sonarLeakTimer = (_sonarLeakTimer - clampedDt).clamp(0.0, 10.0);
    }
    if (_rivalSonarLeakTimer > 0.0) {
      _rivalSonarLeakTimer = (_rivalSonarLeakTimer - clampedDt).clamp(
        0.0,
        10.0,
      );
    }

    if (playerPod.isBoosting && _reactorUnits > 0.0) {
      _reactorUnits =
          (_reactorUnits -
                  GameConstants.diveBoostCapacitorDrainPerSec * clampedDt)
              .clamp(0.0, GameConstants.reactorCapacitorMax);
      if (_reactorUnits <= 0.0) {
        playerPod.isBoosting = false;
      }
    } else {
      _reactorUnits =
          (_reactorUnits +
                  GameConstants.passiveReactorTricklePerSec * clampedDt)
              .clamp(0.0, GameConstants.reactorCapacitorMax);
    }

    _emitTelemetry();
  }

  void _stepRealtimeRival(double dt, RealtimeDuelSession session) {
    session.tick(
      dt: dt,
      localX: playerPod.position.x,
      localVx: playerPod.vx,
      localY: playerPod.position.y,
      localVy: playerPod.vy,
      localHullPsi: _hullPsi,
      localCapacitorBars: _barsForUnits(_reactorUnits),
      isDiving: playerPod.isBoosting || playerPod.isBraking,
    );

    if (session.isTechnicalWinTriggered) {
      _resolveMatch(
        MatchPhase.victory,
        'TECHNICAL EXTRACTION WIN (RIVAL DISCONNECTED)',
      );
      return;
    }

    final inboundSab = session.consumeInboundSabotage();
    final inboundSabX = session.consumeInboundSabotageX();
    if (inboundSab != null) {
      final modId = SabotageModuleId.fromWireId(inboundSab);
      if (modId != null) {
        triggerSabotageOnPlayer(modId, targetXOverride: inboundSabX);
      }
    }

    if (session.consumeInboundSonar()) {
      triggerRivalSonarPing();
    }

    final remote = session.latestRemotePacket;
    if (remote != null) {
      // Smoothly interpolate toward remote packet + velocity dead-reckoning
      final age = session.timeSinceLastRemotePacket.clamp(0.0, 2.0);
      final predictedX = (remote.x + remote.vx * age).clamp(
        rivalPod.leftWallX + 14.0,
        rivalPod.rightWallX - 14.0,
      );
      final predictedY = remote.y + remote.vy * age;
      final blend = (dt * 12.0).clamp(0.0, 1.0);
      rivalPod.position.x += (predictedX - rivalPod.position.x) * blend;
      rivalPod.position.y += (predictedY - rivalPod.position.y) * blend;
      rivalPod.depthMeters = (rivalPod.position.y.abs() / 12.0) + 1000.0;
      _rivalHullPsi = remote.hullPsi.clamp(0.0, GameConstants.startingHullPsi);
    }
  }

  void _stepWardenAi(double dt, TrenchWorld targetWorld) {
    _rivalReactorUnits =
        (_rivalReactorUnits + GameConstants.passiveReactorTricklePerSec * dt)
            .clamp(0.0, GameConstants.reactorCapacitorMax);

    wardenAi.update(
      dt: dt,
      rivalPod: rivalPod,
      rivalWorld: targetWorld,
      playerPod: playerPod,
      rivalReactorUnits: _rivalReactorUnits,
      onFireSabotage: _handleAiSabotage,
      onFireSonar: triggerRivalSonarPing,
    );
  }

  void _handleAiSabotage(
    SabotageModuleId moduleId,
    double costUnits, {
    double? targetXOverride,
  }) {
    if (isMatchOver) return;
    _rivalReactorUnits = (_rivalReactorUnits - costUnits).clamp(
      0.0,
      GameConstants.reactorCapacitorMax,
    );
    triggerSabotageOnPlayer(moduleId, targetXOverride: targetXOverride);
  }

  void setAiTier(WardenAiTier tier) {
    wardenAi.setTier(tier);
    if (isLoaded && splitScreenEnabled) {
      rivalPod.hullSprite = spriteCache.spriteForHull(
        wardenAi.profile.assignedHull,
      );
    }
    _emitTelemetry();
  }

  void _stepAutoPilot(double dt) {
    _autoPilotClock += dt;
    final py = playerPod.position.y;
    var targetX = GameConstants.logicalViewportWidth * 0.5;
    var hazardAhead = false;

    final spires = playerWorld.spirePool.activeSpires;
    for (var i = 0; i < spires.length; i++) {
      final s = spires[i];
      if (s.position.y + s.size.y < py - 20.0 || s.position.y > py + 260.0) {
        continue;
      }
      final spireCenter = s.position.x + s.size.x * 0.5;
      if ((playerPod.position.x - spireCenter).abs() < s.size.x * 0.75) {
        hazardAhead = true;
        targetX = spireCenter < GameConstants.logicalViewportWidth * 0.5
            ? GameConstants.logicalViewportWidth - 85.0
            : 85.0;
        break;
      }
    }

    final dx = targetX - playerPod.position.x;
    playerPod.horizontalInput = (dx / 45.0).clamp(-1.0, 1.0);
    playerPod.isBraking = hazardAhead;
    playerPod.isBoosting =
        !hazardAhead && _reactorUnits > 35.0 && (_autoPilotClock % 5.0) < 1.2;
  }

  String _laneForX(double x) {
    if (x < GameConstants.logicalViewportWidth * 0.36) return 'PORT';
    if (x > GameConstants.logicalViewportWidth * 0.64) return 'STBD';
    return 'CENTER';
  }

  int _barsForUnits(double units) {
    if (units >= GameConstants.reactorBar3Threshold) return 3;
    if (units >= GameConstants.reactorBar2Threshold) return 2;
    if (units >= GameConstants.reactorBar1Threshold) return 1;
    return 0;
  }

  void _emitTelemetry() {
    onTelemetrySync?.call(
      phase: _phase,
      depthMeters: playerPod.depthMeters.round(),
      hullPsi: _hullPsi.round(),
      reactorUnits: _reactorUnits,
      score: _score,
      grazeCount: _grazeCount,
      descentSpeedPxPerSec: playerPod.vy.abs(),
      isBraking: playerPod.isBraking,
      isBoosting: playerPod.isBoosting,
      isSlowedByJelly: playerPod.isSlowedByJelly,
      isOverheated: playerWorld.isTakingThermalDamage,
      autoPilotEnabled: autoPilotEnabled,
      sonarCooldownRemaining: _sonarCooldownTimer,
      isSonarLeakingPosition: _sonarLeakTimer > 0.0,
      rivalHullPsi: _rivalHullPsi.round(),
      rivalDepthMeters: splitScreenEnabled
          ? rivalPod.depthMeters.round()
          : 1000,
      rivalSonarRevealActive: _rivalSonarLeakTimer > 0.0,
      rivalCapacitorBars: _barsForUnits(_rivalReactorUnits),
      rivalLaneLabel: splitScreenEnabled
          ? _laneForX(rivalPod.position.x)
          : 'CENTER',
      isSiltActive: playerWorld.isSiltActive,
      isGyroScrambled: playerPod.isGyroScrambled,
      isPressureSheared: playerWorld.isPressureSheared,
      isPhantomEchoActive: playerWorld.isPhantomEchoActive,
      isEmpDisabled: playerPod.isEmpDisabled,
      matchTimeRemainingSec: _matchTimeRemainingSec,
      suddenDeathRemainingSec: _suddenDeathRemainingSec,
      rivalScore: _rivalScore,
      matchOutcomeReason: _matchOutcomeReason,
      rivalLabel: wardenAi.profile.label,
      sabotagesFired: _sabotagesFiredCount,
      sonarPings: _sonarPingsCount,
      eloDelta: _phase == MatchPhase.victory
          ? 18
          : (_phase == MatchPhase.hullBreach ? -14 : 0),
      aiTier: wardenAi.profile.tier.tierNumber,
      isRivalSignalInterference:
          realtimeSession?.isSignalInterference ?? false,
    );
  }

  /// Launches an equipped Sabotage Module from [slotIndex] across the Tectonic Fault Line.
  bool firePlayerSabotage(int slotIndex) {
    if (isMatchOver || slotIndex < 0 || slotIndex >= equippedDeck.length) {
      return false;
    }
    final moduleId = equippedDeck[slotIndex];
    final spec = SabotageRegistry.of(moduleId);
    if (_reactorUnits < spec.reactorCost) return false;

    _reactorUnits = (_reactorUnits - spec.reactorCost)
        .clamp(0.0, GameConstants.reactorCapacitorMax);
    _sabotagesFiredCount++;
    _audio.playSfx(HadalSfx.sabotageLaunch);
    realtimeSession?.queueOutboundSabotage(moduleId.wireId);
    if (isSplitViewActive) {
      faultLine.triggerShockwave(towardRival: true, impulse: 260.0);
      if (realtimeSession == null) {
        rivalWorld.applySabotage(moduleId);
      }
    }
    _emitTelemetry();
    return true;
  }

  /// Applies a Sabotage Module directly onto the Player's shaft (AI attack / DEV test).
  void triggerSabotageOnPlayer(
    SabotageModuleId moduleId, {
    double? targetXOverride,
  }) {
    if (isMatchOver) return;
    if (isSplitViewActive) {
      faultLine.triggerShockwave(towardRival: false, impulse: 260.0);
    }
    playerWorld.applySabotage(moduleId, targetXOverride: targetXOverride);
    _emitTelemetry();
  }

  /// Triggers a Sonar Ping if off cooldown. Sends a cross-fault seismic pulse.
  bool triggerSonarPing() {
    if (isMatchOver || _sonarCooldownTimer > 0.0) return false;
    final cooldown =
        (GameConstants.sonarCooldownSeconds -
                playerPod.hullStats.sonarCooldownReductionSec)
            .clamp(1.0, 10.0);
    _sonarCooldownTimer = cooldown;
    _sonarLeakTimer = GameConstants.sonarPositionLeakSeconds;
    _sonarPingsCount++;
    _audio.playSfx(HadalSfx.sonarPing);
    realtimeSession?.queueOutboundSonar();
    playerWorld.fireSonarPing();
    if (isSplitViewActive) {
      faultLine.triggerShockwave(towardRival: true, impulse: 130.0);
    }
    _emitTelemetry();
    return true;
  }

  /// Rival fires Sonar Ping across the Tectonic Fault Line, revealing their
  /// Reactor bars & lane on the player's Rival HUD for `2.5s`.
  void triggerRivalSonarPing() {
    if (!isSplitViewActive || isMatchOver) return;
    _rivalSonarLeakTimer = GameConstants.sonarPositionLeakSeconds;
    rivalWorld.fireSonarPing();
    faultLine.triggerShockwave(towardRival: false, impulse: 130.0);
    _emitTelemetry();
  }

  void setHorizontalInput(double axis) {
    if (isMatchOver) return;
    playerPod.horizontalInput = axis.clamp(-1.0, 1.0);
  }

  void setDiveBrake(bool active) {
    if (isMatchOver) return;
    playerPod.isBraking = active;
    if (active) playerPod.isBoosting = false;
  }

  void setDiveBoost(bool active) {
    if (isMatchOver) return;
    final wasBoosting = playerPod.isBoosting;
    playerPod.isBoosting = active && _reactorUnits > 1.0;
    if (playerPod.isBoosting) {
      playerPod.isBraking = false;
      if (!wasBoosting) {
        _audio.playSfx(HadalSfx.thrusterBoost);
      }
    }
  }

  void debugFillCapacitor() {
    _reactorUnits = GameConstants.reactorCapacitorMax;
    _emitTelemetry();
  }

  void debugSetHullPsi(double psi) {
    _hullPsi = psi.clamp(0.0, GameConstants.startingHullPsi);
    if (_hullPsi <= 0.0) {
      _onPlayerZeroPsi();
    } else {
      _emitTelemetry();
    }
  }

  void debugSetRivalHullPsi(double psi) {
    if (!splitScreenEnabled) return;
    _rivalHullPsi = psi.clamp(0.0, GameConstants.startingHullPsi);
    if (_rivalHullPsi <= 0.0) {
      _onRivalZeroPsi();
    } else {
      _emitTelemetry();
    }
  }

  void debugForceSimultaneousBreach() {
    if (!splitScreenEnabled || isMatchOver || _phase == MatchPhase.suddenDeath) {
      return;
    }
    _applyDamage(_hullPsi + 10.0);
    _applyRivalDamage(_rivalHullPsi + 10.0);
  }

  void debugFastForwardExtraction() {
    if (_phase != MatchPhase.descending) return;
    _matchTimeRemainingSec = 3.0;
    _emitTelemetry();
  }

  void debugSpawnAllHazards() {
    playerWorld.spawnDebugHazardCluster();
  }

  void debugToggleAutoPilot() {
    autoPilotEnabled = !autoPilotEnabled;
    if (!autoPilotEnabled) {
      playerPod.horizontalInput = 0.0;
      playerPod.isBraking = false;
      playerPod.isBoosting = false;
    }
    _emitTelemetry();
  }

  void debugJumpDepth(double deltaMeters) {
    playerPod.depthMeters += deltaMeters;
    _emitTelemetry();
  }
}
