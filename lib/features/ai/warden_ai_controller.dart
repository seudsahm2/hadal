import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/core/utils/deterministic_rng.dart';
import 'package:hadal/features/ai/ai_tier_profile.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/game/flame/components/bathysphere_pod.dart';
import 'package:hadal/features/game/flame/components/thermal_vent.dart';
import 'package:hadal/features/game/flame/trench_world.dart';

typedef AiSabotageTrigger = void Function(
  SabotageModuleId moduleId,
  double costUnits, {
  double? targetXOverride,
});

/// Fair simulated AI pilot for the top-half Rival Pod (`Phase 10`).
///
/// Obeys `HADAL Engineering Rules` §1: zero hot-loop allocations inside [update].
/// Never teleports or bypasses collisions; steers only via `pod.horizontalInput`
/// and `pod.isBraking` using its tier's lookahead window and reaction delay.
class WardenAiController {
  WardenAiController({
    required this.profile,
    required int seed,
  }) : _rng = DeterministicRng(seed ^ 0x5F3759DF);

  AiTierProfile profile;
  final DeterministicRng _rng;

  double _reactionTimer = 0.0;
  double _targetX = GameConstants.logicalViewportWidth * 0.5;
  double _sonarCooldown = 3.5;

  // Tier 2 combo state (2-Bar Pressure Shear -> 1-Bar Silt Cloud)
  double _comboFollowupTimer = 0.0;
  bool _pendingSiltFollowup = false;

  // Tier 3 rolling habitual dodge-lane tracker (left vs right bias)
  double _leftLaneBias = 0.0;
  double _rightLaneBias = 0.0;

  double get leftLaneBias => _leftLaneBias;
  double get rightLaneBias => _rightLaneBias;

  /// Returns the X coordinate of the player's habitual dodge lane.
  double get habitualDodgeX {
    const center = GameConstants.logicalViewportWidth * 0.5;
    if (_leftLaneBias > _rightLaneBias + 0.05) {
      return center - 90.0;
    }
    if (_rightLaneBias > _leftLaneBias + 0.05) {
      return center + 90.0;
    }
    return center;
  }

  void setTier(WardenAiTier tier) {
    profile = AiTierProfile.of(tier);
    _reactionTimer = 0.0;
    _pendingSiltFollowup = false;
  }

  /// Advances AI perception, steering, counterplay, and sabotage decisions.
  void update({
    required double dt,
    required BathyspherePod rivalPod,
    required TrenchWorld rivalWorld,
    required BathyspherePod playerPod,
    required double rivalReactorUnits,
    required AiSabotageTrigger onFireSabotage,
    required void Function() onFireSonar,
  }) {
    if (rivalPod.isHalted) return;

    // 1. Track player's habitual horizontal dodge lane (Tier 3 intelligence)
    const center = GameConstants.logicalViewportWidth * 0.5;
    final decay = (1.0 - dt * 0.35).clamp(0.0, 1.0);
    _leftLaneBias *= decay;
    _rightLaneBias *= decay;
    if (playerPod.position.x < center - 24.0) {
      _leftLaneBias += dt;
    } else if (playerPod.position.x > center + 24.0) {
      _rightLaneBias += dt;
    }

    // 2. Tier 2 queued combo follow-up
    if (_pendingSiltFollowup) {
      _comboFollowupTimer -= dt;
      if (_comboFollowupTimer <= 0.0) {
        _pendingSiltFollowup = false;
        onFireSabotage(
          SabotageModuleId.siltCloud,
          GameConstants.reactorBar1Threshold,
        );
      }
    }

    // 3. Sonar counterplay (clear Silt Cloud immediately or periodic reveal)
    _sonarCooldown = (_sonarCooldown - dt).clamp(0.0, 20.0);
    if (_sonarCooldown <= 0.0 &&
        (rivalWorld.isSiltActive || profile.tier != WardenAiTier.tier1Scout)) {
      _sonarCooldown = GameConstants.sonarCooldownSeconds + 1.2;
      onFireSonar();
    }

    // 4. Reaction-gated hazard lookahead & Ore Graze steering
    _reactionTimer -= dt;
    if (_reactionTimer <= 0.0) {
      _reactionTimer = profile.reactionDelaySec;
      _evaluateSteeringTarget(rivalPod, rivalWorld);
    }

    rivalPod.horizontalInput = ((_targetX - rivalPod.position.x) / 42.0).clamp(
      -1.0,
      1.0,
    );

    // 5. EMP Dive Brake counterplay (Tier 2 & Tier 3)
    if (profile.usesDiveBrakeVsEmp) {
      var empAhead = false;
      final mines = rivalWorld.activeEmpMines;
      for (var i = 0; i < mines.length; i++) {
        final mine = mines[i];
        if (!mine.inUse || mine.detonated) continue;
        final dy = mine.position.y - rivalPod.position.y;
        final dx = (mine.position.x - rivalPod.position.x).abs();
        if (dy > -20.0 && dy < 260.0 && dx < 95.0) {
          empAhead = true;
          break;
        }
      }
      rivalPod.isBraking = empAhead;
    } else {
      rivalPod.isBraking = false;
    }

    // 6. Tiered Sabotage firing when Reactor Capacitor hits 3 Bars (100.0)
    if (rivalReactorUnits >= GameConstants.reactorBar3Threshold &&
        !_pendingSiltFollowup) {
      _fireTierSabotage(onFireSabotage);
    }
  }

  void _evaluateSteeringTarget(BathyspherePod pod, TrenchWorld world) {
    final py = pod.position.y;
    final lookahead = profile.lookaheadPx;
    const center = GameConstants.logicalViewportWidth * 0.5;
    var desiredX = center;
    var hazardBlocking = false;

    // Scan Basalt Spires in lookahead window
    final spires = world.spirePool.activeSpires;
    for (var i = 0; i < spires.length; i++) {
      final s = spires[i];
      if (s.position.y + s.size.y < py - 12.0 || s.position.y > py + lookahead) {
        continue;
      }
      final spireCenter = s.position.x + s.size.x * 0.5;
      if ((pod.position.x - spireCenter).abs() < s.size.x * 0.72) {
        desiredX = spireCenter < center
            ? pod.rightWallX - 36.0
            : pod.leftWallX + 36.0;
        hazardBlocking = true;
        break;
      }
    }

    // Scan active/telegraphing Thermal Vents in lookahead window
    if (!hazardBlocking) {
      final vents = world.spirePool.activeVents;
      for (var i = 0; i < vents.length; i++) {
        final v = vents[i];
        if (v.phase == ThermalVentPhase.dormant) continue;
        if (v.position.y + v.size.y < py - 12.0 ||
            v.position.y > py + lookahead) {
          continue;
        }
        desiredX = v.isLeftWall ? pod.rightWallX - 42.0 : pod.leftWallX + 42.0;
        hazardBlocking = true;
        break;
      }
    }

    // If clear, pursue Aether-Ore Graze ring based on tier intent
    if (!hazardBlocking && _rng.nextDouble() < profile.oreGrazeIntent) {
      final ores = world.spirePool.activeOres;
      for (var i = 0; i < ores.length; i++) {
        final o = ores[i];
        if (o.collected || o.grazed) continue;
        final dy = o.position.y - py;
        if (dy > 16.0 && dy < lookahead) {
          final grazeOffset = o.position.x < center ? 26.0 : -26.0;
          desiredX = (o.position.x + grazeOffset).clamp(
            pod.leftWallX + 26.0,
            pod.rightWallX - 26.0,
          );
          break;
        }
      }
    }

    _targetX = desiredX.clamp(pod.leftWallX + 24.0, pod.rightWallX - 24.0);
  }

  void _fireTierSabotage(AiSabotageTrigger onFireSabotage) {
    switch (profile.tier) {
      case WardenAiTier.tier1Scout:
        final pick = _rng.nextDouble() < 0.5
            ? SabotageModuleId.siltCloud
            : SabotageModuleId.gyroScramble;
        onFireSabotage(pick, GameConstants.reactorBar1Threshold);
      case WardenAiTier.tier2Enforcer:
        onFireSabotage(
          SabotageModuleId.pressureShear,
          GameConstants.reactorBar2Threshold,
        );
        _pendingSiltFollowup = true;
        _comboFollowupTimer = 0.45;
      case WardenAiTier.tier3Warden:
        // Drop EMP into player's habitual dodge lane + simultaneous Phantom Echo
        onFireSabotage(
          SabotageModuleId.empDepthCharge,
          GameConstants.reactorBar3Threshold,
          targetXOverride: habitualDodgeX,
        );
        onFireSabotage(SabotageModuleId.phantomEcho, 0.0);
    }
  }
}
