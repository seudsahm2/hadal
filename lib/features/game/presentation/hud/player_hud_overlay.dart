import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/app/theme/cockpit_glass_panel.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/app/theme/hadal_typography.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/game/presentation/controllers/match_controller.dart';
import 'package:hadal/features/game/presentation/hud/sabotage_deck_bar.dart';
import 'package:hadal/features/profile/presentation/player_profile_controller.dart';
import 'package:material_ui/material_ui.dart';

/// Diegetic bottom cockpit HUD (`VISUAL_DESIGN_BIBLE.md` §5).
///
/// Uses granular `.select(...)` subscriptions so Flame's 120 Hz loop never
/// triggers full-screen widget rebuilds.
class PlayerHudOverlay extends ConsumerWidget {
  const PlayerHudOverlay({
    super.key,
    required this.onAbort,
    required this.onRedeploy,
    required this.onThrustAxisChanged,
    required this.onBrakeChanged,
    required this.onBoostChanged,
    this.onSonarPing,
    this.onLaunchSabotageSlot,
    this.onDebugFillCapacitor,
    this.onDebugSetHull10,
    this.onDebugSpawnAllHazards,
    this.onDebugToggleAutoPilot,
    this.onDebugJumpDepth,
    this.onDebugTriggerSabotageOnPlayer,
    this.onDebugForceSimultaneousBreach,
    this.onDebugFastForwardExtraction,
    this.onDebugSelectAiTier,
    this.onEmergencyHullPatch,
    this.onDoubleSalvage,
  });

  final VoidCallback onAbort;
  final VoidCallback onRedeploy;
  final ValueChanged<double> onThrustAxisChanged;
  final ValueChanged<bool> onBrakeChanged;
  final ValueChanged<bool> onBoostChanged;
  final VoidCallback? onSonarPing;
  final ValueChanged<int>? onLaunchSabotageSlot;
  final VoidCallback? onDebugFillCapacitor;
  final VoidCallback? onDebugSetHull10;
  final VoidCallback? onDebugSpawnAllHazards;
  final VoidCallback? onDebugToggleAutoPilot;
  final VoidCallback? onDebugJumpDepth;
  final ValueChanged<SabotageModuleId>? onDebugTriggerSabotageOnPlayer;
  final VoidCallback? onDebugForceSimultaneousBreach;
  final VoidCallback? onDebugFastForwardExtraction;
  final ValueChanged<int>? onDebugSelectAiTier;
  final VoidCallback? onEmergencyHullPatch;
  final VoidCallback? onDoubleSalvage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(matchControllerProvider.select((s) => s.phase));

    if (phase == MatchPhase.hullBreach || phase == MatchPhase.victory) {
      return _MatchResultOverlay(
        isVictory: phase == MatchPhase.victory,
        onRedeploy: onRedeploy,
        onReturnToHangar: onAbort,
        onEmergencyHullPatch: onEmergencyHullPatch,
        onDoubleSalvage: onDoubleSalvage,
      );
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [_buildTopBar(context, ref), _buildBottomCockpit(ref)],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, WidgetRef ref) {
    final speed = ref.watch(
      matchControllerProvider.select((s) => s.descentSpeedPxPerSec.round()),
    );
    final score = ref.watch(matchControllerProvider.select((s) => s.score));
    final grazeCount = ref.watch(
      matchControllerProvider.select((s) => s.grazeCount),
    );
    final isSlowed = ref.watch(
      matchControllerProvider.select((s) => s.isSlowedByJelly),
    );
    final isOverheated = ref.watch(
      matchControllerProvider.select((s) => s.isOverheated),
    );
    final autoPilot = ref.watch(
      matchControllerProvider.select((s) => s.autoPilotEnabled),
    );
    final isLeakingPos = ref.watch(
      matchControllerProvider.select((s) => s.isSonarLeakingPosition),
    );
    final isGyroScrambled = ref.watch(
      matchControllerProvider.select((s) => s.isGyroScrambled),
    );
    final isPressureSheared = ref.watch(
      matchControllerProvider.select((s) => s.isPressureSheared),
    );
    final isEmpDisabled = ref.watch(
      matchControllerProvider.select((s) => s.isEmpDisabled),
    );
    final phase = ref.watch(matchControllerProvider.select((s) => s.phase));
    final matchTimeSec = ref.watch(
      matchControllerProvider.select((s) => s.matchTimeRemainingSec),
    );
    final suddenDeathSec = ref.watch(
      matchControllerProvider.select((s) => s.suddenDeathRemainingSec),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CockpitGlassPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  onTap: onAbort,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.close_rounded,
                        size: 15,
                        color: HadalColors.thermalBreachCore,
                      ),
                      const SizedBox(width: 4),
                      Text('ABORT', style: HadalTypography.telemetryLabel),
                    ],
                  ),
                ),
                if (kDebugMode) ...[
                  const SizedBox(width: 6),
                  CockpitGlassPanel(
                    isActive: autoPilot,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    onTap: () => _openDevInspector(context, autoPilot),
                    child: Text(
                      autoPilot ? 'DEV:AI' : 'DEV',
                      style: HadalTypography.telemetryLabel.copyWith(
                        color: autoPilot
                            ? HadalColors.aetherOreCore
                            : HadalColors.sonarGold,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: 6),
                ValueListenableBuilder<bool>(
                  valueListenable: HadalAudioEngine.instance.isMutedNotifier,
                  builder: (context, isMuted, _) => CockpitGlassPanel(
                    padding: const EdgeInsets.all(7),
                    onTap: HadalAudioEngine.instance.toggleMute,
                    child: Icon(
                      isMuted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 14,
                      color: isMuted
                          ? HadalColors.textMuted
                          : HadalColors.sonarGold,
                    ),
                  ),
                ),
              ],
            ),
            Flexible(
              child: CockpitGlassPanel(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('ORE ', style: HadalTypography.telemetryLabel),
                      Text(
                        '$score',
                        style: HadalTypography.telemetryValue.copyWith(
                          fontSize: 11,
                          color: HadalColors.aetherOreCore,
                        ),
                      ),
                      if (grazeCount > 0) ...[
                        const SizedBox(width: 4),
                        Text(
                          'x$grazeCount GRZ',
                          style: HadalTypography.telemetryLabel.copyWith(
                            fontSize: 8.5,
                            color: HadalColors.sonarGold,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: CockpitGlassPanel(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        phase == MatchPhase.suddenDeath
                            ? 'SD ${suddenDeathSec.toStringAsFixed(1)}S'
                            : '${matchTimeSec.ceil()}S',
                        style: HadalTypography.telemetryValue.copyWith(
                          fontSize: 11,
                          color: phase == MatchPhase.suddenDeath
                              ? HadalColors.thermalBreachCore
                              : HadalColors.sonarGold,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$speed PX/S',
                        style: HadalTypography.telemetryValue.copyWith(
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        if (isSlowed ||
            isOverheated ||
            isLeakingPos ||
            isGyroScrambled ||
            isPressureSheared ||
            isEmpDisabled) ...[
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              if (isGyroScrambled)
                CockpitGlassPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    'GYRO SCRAMBLE // RELEASE TO STABILIZE',
                    style: HadalTypography.telemetryLabel.copyWith(
                      color: HadalColors.thermalHeatDistortion,
                    ),
                  ),
                ),
              if (isPressureSheared)
                CockpitGlassPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    'PRESSURE SHEAR -30%',
                    style: HadalTypography.telemetryLabel.copyWith(
                      color: HadalColors.sonarGold,
                    ),
                  ),
                ),
              if (isEmpDisabled)
                CockpitGlassPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    'EMP THRUSTER LOCKOUT',
                    style: HadalTypography.telemetryLabel.copyWith(
                      color: HadalColors.thermalBreachCore,
                    ),
                  ),
                ),
              if (isLeakingPos)
                CockpitGlassPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    'PING ACTIVE // POS LEAKED',
                    style: HadalTypography.telemetryLabel.copyWith(
                      color: HadalColors.sonarGold,
                    ),
                  ),
                ),
              if (isLeakingPos && (isSlowed || isOverheated))
                const SizedBox(width: 8),
              if (isOverheated)
                CockpitGlassPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    'THERMAL DRAIN -18 PSI/S',
                    style: HadalTypography.telemetryLabel.copyWith(
                      color: HadalColors.thermalBreachCore,
                    ),
                  ),
                ),
              if (isSlowed && isOverheated) const SizedBox(width: 8),
              if (isSlowed)
                CockpitGlassPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    'JELLY SLOW -45%',
                    style: HadalTypography.telemetryLabel.copyWith(
                      color: const Color(0xFF22D3EE),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  void _openDevInspector(BuildContext context, bool autoPilot) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HadalColors.abyssalVoidTop,
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'TACTICAL INSPECTOR // DEBUG ONLY',
                style: HadalTypography.subtitleProtocol,
              ),
              const SizedBox(height: 12),
              _DevActionTile(
                label: 'FILL CAPACITOR (100%)',
                onTap: () {
                  onDebugFillCapacitor?.call();
                  Navigator.of(sheetCtx).pop();
                },
              ),
              const SizedBox(height: 8),
              _DevActionTile(
                label: 'SET HULL 10%',
                onTap: () {
                  onDebugSetHull10?.call();
                  Navigator.of(sheetCtx).pop();
                },
              ),
              const SizedBox(height: 8),
              _DevActionTile(
                label: 'SPAWN ALL HAZARDS',
                onTap: () {
                  onDebugSpawnAllHazards?.call();
                  Navigator.of(sheetCtx).pop();
                },
              ),
              const SizedBox(height: 8),
              _DevActionTile(
                label: autoPilot ? 'DISABLE AUTO-PILOT' : 'TOGGLE AUTO-PILOT',
                onTap: () {
                  onDebugToggleAutoPilot?.call();
                  Navigator.of(sheetCtx).pop();
                },
              ),
              const SizedBox(height: 8),
              _DevActionTile(
                label: 'JUMP DEPTH +2000M',
                onTap: () {
                  onDebugJumpDepth?.call();
                  Navigator.of(sheetCtx).pop();
                },
              ),
              const SizedBox(height: 8),
              _DevActionTile(
                label: 'FORCE SIMULTANEOUS BREACH (200MS)',
                onTap: () {
                  onDebugForceSimultaneousBreach?.call();
                  Navigator.of(sheetCtx).pop();
                },
              ),
              const SizedBox(height: 8),
              _DevActionTile(
                label: 'FAST-FORWARD EXTRACTION (3S)',
                onTap: () {
                  onDebugFastForwardExtraction?.call();
                  Navigator.of(sheetCtx).pop();
                },
              ),
              const SizedBox(height: 8),
              _DevActionTile(
                label: 'UNLOCK ALL + 5000 SHARDS',
                onTap: () {
                  final container = ProviderScope.containerOf(context);
                  container
                      .read(playerProfileProvider.notifier)
                      .debugUnlockAllAndGrantShards();
                  Navigator.of(sheetCtx).pop();
                },
              ),
              const SizedBox(height: 12),
              Text(
                'RIVAL AI TIER',
                style: HadalTypography.telemetryLabel,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final entry in const [
                    (1, 'T1 SCOUT'),
                    (2, 'T2 ENFORCER'),
                    (3, 'T3 WARDEN'),
                  ]) ...[
                    Expanded(
                      child: CockpitGlassPanel(
                        onTap: () {
                          onDebugSelectAiTier?.call(entry.$1);
                          Navigator.of(sheetCtx).pop();
                        },
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          entry.$2,
                          textAlign: TextAlign.center,
                          style: HadalTypography.telemetryLabel.copyWith(
                            color: HadalColors.sonarGold,
                          ),
                        ),
                      ),
                    ),
                    if (entry.$1 != 3) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'INJECT SABOTAGE ON PLAYER',
                style: HadalTypography.telemetryLabel,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: SabotageModuleId.values.map((id) {
                  final spec = SabotageRegistry.of(id);
                  return CockpitGlassPanel(
                    onTap: () {
                      onDebugTriggerSabotageOnPlayer?.call(id);
                      Navigator.of(sheetCtx).pop();
                    },
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Text(
                      spec.shortLabel,
                      style: HadalTypography.telemetryLabel.copyWith(
                        color: HadalColors.sonarGold,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomCockpit(WidgetRef ref) {
    final depthMeters = ref.watch(
      matchControllerProvider.select((s) => s.depthMeters),
    );
    final hullPsi = ref.watch(matchControllerProvider.select((s) => s.hullPsi));
    final reactorUnits = ref.watch(
      matchControllerProvider.select((s) => s.reactorUnits),
    );
    final isBraking = ref.watch(
      matchControllerProvider.select((s) => s.isBraking),
    );
    final isBoosting = ref.watch(
      matchControllerProvider.select((s) => s.isBoosting),
    );
    final sonarCooldown = ref.watch(
      matchControllerProvider.select((s) => s.sonarCooldownRemaining),
    );
    final sonarReady = sonarCooldown <= 0.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Bottom-Left: Curved Submarine Cockpit Hull PSI Dial + Depth
        _HullPsiDialGauge(hullPsi: hullPsi, depthMeters: depthMeters),
        const SizedBox(width: 6),

        // Vertical Segmented Reactor Capacitor (3 Bars)
        _ReactorCapacitorBar(reactorUnits: reactorUnits),
        const SizedBox(width: 6),

        // Bottom-Right Console: Ping/Brake/Boost + 3-Slot Sabotage Deck + Port/Stbd
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CockpitGlassPanel(
                      isActive: sonarReady,
                      onTap: sonarReady ? onSonarPing : null,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 7,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.radar_rounded,
                            size: 14,
                            color: sonarReady
                                ? HadalColors.sonarGold
                                : HadalColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            sonarReady
                                ? 'PING READY'
                                : '${sonarCooldown.toStringAsFixed(1)}S',
                            style: HadalTypography.telemetryLabel.copyWith(
                              fontSize: 9,
                              color: sonarReady
                                  ? HadalColors.sonarSpecular
                                  : HadalColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 5),
                    _HoldControlPad(
                      label: 'BRAKE',
                      icon: Icons.keyboard_double_arrow_up_rounded,
                      isActive: isBraking,
                      activeColor: HadalColors.aetherOreCore,
                      onChanged: onBrakeChanged,
                    ),
                    const SizedBox(width: 5),
                    _HoldControlPad(
                      label: 'BOOST',
                      icon: Icons.keyboard_double_arrow_down_rounded,
                      isActive: isBoosting,
                      activeColor: HadalColors.sonarGold,
                      onChanged: onBoostChanged,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    SabotageDeckHud(
                      equippedDeck: ref.watch(
                        playerProfileProvider.select((p) => p.equippedDeck),
                      ),
                      reactorUnits: reactorUnits,
                      onLaunchSlot: (slot) => onLaunchSabotageSlot?.call(slot),
                    ),
                    const SizedBox(width: 6),
                    _HoldControlPad(
                      label: '',
                      icon: Icons.chevron_left_rounded,
                      isActive: false,
                      activeColor: HadalColors.sonarGold,
                      onChanged: (down) =>
                          onThrustAxisChanged(down ? -1.0 : 0.0),
                    ),
                    const SizedBox(width: 4),
                    _HoldControlPad(
                      label: '',
                      icon: Icons.chevron_right_rounded,
                      isActive: false,
                      activeColor: HadalColors.sonarGold,
                      onChanged: (down) =>
                          onThrustAxisChanged(down ? 1.0 : 0.0),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReactorCapacitorBar extends StatelessWidget {
  const _ReactorCapacitorBar({required this.reactorUnits});

  final double reactorUnits;

  @override
  Widget build(BuildContext context) {
    final bar1 = reactorUnits >= GameConstants.reactorBar1Threshold;
    final bar2 = reactorUnits >= GameConstants.reactorBar2Threshold;
    final bar3 = reactorUnits >= GameConstants.reactorBar3Threshold;

    return CockpitGlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Segment(filled: bar3),
          const SizedBox(height: 4),
          _Segment(filled: bar2),
          const SizedBox(height: 4),
          _Segment(filled: bar1),
          const SizedBox(height: 6),
          Text(
            'CAP',
            style: HadalTypography.telemetryLabel.copyWith(fontSize: 8),
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.filled});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 18,
      decoration: BoxDecoration(
        color: filled ? HadalColors.sonarGold : HadalColors.foregroundBasalt,
        borderRadius: BorderRadius.circular(2),
        border: Border.all(
          color: filled ? HadalColors.sonarSpecular : HadalColors.cockpitBezel,
        ),
      ),
    );
  }
}

class _HoldControlPad extends StatelessWidget {
  const _HoldControlPad({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.activeColor,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final bool isActive;
  final Color activeColor;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => onChanged(true),
      onTapUp: (_) => onChanged(false),
      onTapCancel: () => onChanged(false),
      child: CockpitGlassPanel(
        isActive: isActive,
        padding: EdgeInsets.symmetric(
          horizontal: label.isEmpty ? 8 : 8,
          vertical: 7,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isActive ? activeColor : HadalColors.textSecondary,
            ),
            if (label.isNotEmpty) ...[
              const SizedBox(width: 3),
              Text(
                label,
                style: HadalTypography.telemetryLabel.copyWith(
                  fontSize: 9,
                  color: isActive ? activeColor : HadalColors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MatchResultOverlay extends ConsumerWidget {
  const _MatchResultOverlay({
    required this.isVictory,
    required this.onRedeploy,
    required this.onReturnToHangar,
    this.onEmergencyHullPatch,
    this.onDoubleSalvage,
  });

  final bool isVictory;
  final VoidCallback onRedeploy;
  final VoidCallback onReturnToHangar;
  final VoidCallback? onEmergencyHullPatch;
  final VoidCallback? onDoubleSalvage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final depthMeters = ref.watch(
      matchControllerProvider.select((s) => s.depthMeters),
    );
    final score = ref.watch(matchControllerProvider.select((s) => s.score));
    final grazeCount = ref.watch(
      matchControllerProvider.select((s) => s.grazeCount),
    );
    final reason = ref.watch(
      matchControllerProvider.select((s) => s.matchOutcomeReason),
    );
    final sabotagesFired = ref.watch(
      matchControllerProvider.select((s) => s.sabotagesFired),
    );
    final sonarPings = ref.watch(
      matchControllerProvider.select((s) => s.sonarPings),
    );
    final eloDelta = ref.watch(
      matchControllerProvider.select((s) => s.eloDelta),
    );
    final rivalLabel = ref.watch(
      matchControllerProvider.select((s) => s.rivalLabel),
    );

    final accent = isVictory
        ? HadalColors.sonarGold
        : HadalColors.thermalBreachCore;
    final eloColor = eloDelta >= 0
        ? HadalColors.aetherOreCore
        : HadalColors.thermalBreachCore;
    final eloText = eloDelta >= 0 ? '+$eloDelta ELO' : '$eloDelta ELO';
    final title = isVictory
        ? 'TRENCH VICTORY // SECURED'
        : 'HULL BREACH // 0% PSI';
    final subtitle = reason.isNotEmpty
        ? reason
        : (isVictory
              ? 'EXTRACTION BEACON LOCKED'
              : 'EMERGENCY BALLAST BLOWOUT TRIGGERED');

    return ColoredBox(
      color: const Color(0xAA04070B),
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: CockpitGlassPanel(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    isVictory
                        ? Icons.verified_rounded
                        : Icons.warning_amber_rounded,
                    size: 42,
                    color: accent,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.4,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: HadalTypography.telemetryLabel,
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _StatReadout(label: 'DEPTH', value: '-${depthMeters}M'),
                      _StatReadout(label: 'ORE SCORE', value: '$score'),
                      _StatReadout(label: 'GRAZES', value: '$grazeCount'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: eloColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: eloColor, width: 1.0),
                      ),
                      child: Text(
                        eloText,
                        style: HadalTypography.telemetryValue.copyWith(
                          fontSize: 12,
                          color: eloColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '• GRAZE EFFICIENCY: x$grazeCount CAPACITOR SURGES',
                    style: HadalTypography.telemetryLabel.copyWith(fontSize: 9),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '• SONAR COUNTERPLAY: $sonarPings ACOUSTIC PINGS',
                    style: HadalTypography.telemetryLabel.copyWith(fontSize: 9),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '• SABOTAGE IMPACT: $sabotagesFired FIRED VS $rivalLabel',
                    style: HadalTypography.telemetryLabel.copyWith(fontSize: 9),
                  ),
                  const SizedBox(height: 14),
                  if (!isVictory && onEmergencyHullPatch != null) ...[
                    CockpitGlassPanel(
                      isActive: true,
                      onTap: onEmergencyHullPatch,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        'EMERGENCY HULL PATCH (40% PSI // AD)',
                        textAlign: TextAlign.center,
                        style: HadalTypography.telemetryLabel.copyWith(
                          color: HadalColors.aetherOreCore,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (onDoubleSalvage != null) ...[
                    CockpitGlassPanel(
                      onTap: onDoubleSalvage,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        '2X SALVAGE EXTRACTION (+65 SHD // AD)',
                        textAlign: TextAlign.center,
                        style: HadalTypography.telemetryLabel.copyWith(
                          color: HadalColors.sonarGold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  CockpitGlassPanel(
                    isActive: true,
                    onTap: onRedeploy,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: const Text(
                      'REDEPLOY POD',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.2,
                        color: HadalColors.sonarSpecular,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  CockpitGlassPanel(
                    onTap: onReturnToHangar,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'RETURN TO HANGAR',
                      textAlign: TextAlign.center,
                      style: HadalTypography.telemetryLabel,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatReadout extends StatelessWidget {
  const _StatReadout({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: HadalTypography.telemetryLabel),
        const SizedBox(height: 4),
        Text(value, style: HadalTypography.telemetryValue),
      ],
    );
  }
}

class _HullPsiDialGauge extends StatelessWidget {
  const _HullPsiDialGauge({required this.hullPsi, required this.depthMeters});

  final int hullPsi;
  final int depthMeters;

  @override
  Widget build(BuildContext context) {
    final isCritical = hullPsi <= 25;
    final dialColor = isCritical
        ? HadalColors.thermalBreachCore
        : HadalColors.sonarGold;

    return CockpitGlassPanel(
      borderRadius: 14.0,
      padding: const EdgeInsets.all(6),
      child: SizedBox(
        width: 82,
        height: 82,
        child: CustomPaint(
          painter: _HullDialPainter(
            fraction: (hullPsi / 100.0).clamp(0.0, 1.0),
            activeColor: dialColor,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'HULL PSI',
                  style: HadalTypography.telemetryLabel.copyWith(fontSize: 8),
                ),
                Text(
                  '$hullPsi%',
                  style: HadalTypography.telemetryValue.copyWith(
                    fontSize: 18,
                    color: dialColor,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '-${depthMeters}M',
                  style: HadalTypography.telemetryLabel.copyWith(
                    fontSize: 9,
                    color: HadalColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HullDialPainter extends CustomPainter {
  _HullDialPainter({required this.fraction, required this.activeColor});

  final double fraction;
  final Color activeColor;

  static const double _startAngle = 140.0 * math.pi / 180.0;
  static const double _sweepTotal = 260.0 * math.pi / 180.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final radius = (math.min(size.width, size.height) * 0.5) - 5.0;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = HadalColors.cockpitBezel
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, _startAngle, _sweepTotal, false, trackPaint);
    if (fraction > 0.0) {
      canvas.drawArc(
        rect,
        _startAngle,
        _sweepTotal * fraction,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_HullDialPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.activeColor != activeColor;
}

class _DevActionTile extends StatelessWidget {
  const _DevActionTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return CockpitGlassPanel(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Text(
        label,
        style: HadalTypography.telemetryValue.copyWith(fontSize: 13),
      ),
    );
  }
}
