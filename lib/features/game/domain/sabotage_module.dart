import 'package:hadal/core/constants/game_constants.dart';

/// Extensible Sabotage Module identifiers (`HADAL Engineering Rules` §3).
///
/// Designed as a data-driven registry so v1.5 modules (`cryoFreeze`,
/// `gravityWell`) plug in without switch sprawl.
enum SabotageModuleId {
  siltCloud('mod_silt_cloud'),
  gyroScramble('mod_gyro_scramble'),
  pressureShear('mod_pressure_shear'),
  phantomEcho('mod_phantom_echo'),
  empDepthCharge('mod_emp_charge');

  const SabotageModuleId(this.wireId);

  final String wireId;

  static SabotageModuleId? fromWireId(String id) {
    for (final value in values) {
      if (value.wireId == id) return value;
    }
    return null;
  }
}

/// Target interface implemented by `TrenchWorld` so every `SabotageModuleSpec`
/// executes its effect polymorphically without `switch` sprawl (`HADAL Engineering Rules` §3).
abstract class SabotageTargetContext {
  void triggerSiltCloud(double durationSec);
  void triggerGyroScramble(double durationSec);
  void triggerPressureShear(double durationSec);
  void triggerPhantomEcho(double durationSec);
  void spawnEmpDepthCharge({double? targetXOverride});
}

typedef SabotageApplyEffect = void Function(
  SabotageTargetContext target,
  SabotageModuleSpec spec, {
  double? targetXOverride,
});

/// Immutable specification for a Tactical Countermeasure module
/// (`HADAL Creative, Numerical Balance & Data Contracts.md` §3).
class SabotageModuleSpec {
  const SabotageModuleSpec({
    required this.id,
    required this.name,
    required this.shortLabel,
    required this.barCost,
    required this.reactorCost,
    required this.durationSec,
    required this.assetPath,
    required this.counterplayHint,
    required this.applyEffect,
  });

  final SabotageModuleId id;
  final String name;
  final String shortLabel;
  final int barCost;
  final double reactorCost;
  final double durationSec;
  final String assetPath;
  final String counterplayHint;
  final SabotageApplyEffect applyEffect;
}

void _applySiltCloud(
  SabotageTargetContext target,
  SabotageModuleSpec spec, {
  double? targetXOverride,
}) => target.triggerSiltCloud(spec.durationSec);

void _applyGyroScramble(
  SabotageTargetContext target,
  SabotageModuleSpec spec, {
  double? targetXOverride,
}) => target.triggerGyroScramble(spec.durationSec);

void _applyPressureShear(
  SabotageTargetContext target,
  SabotageModuleSpec spec, {
  double? targetXOverride,
}) => target.triggerPressureShear(spec.durationSec);

void _applyPhantomEcho(
  SabotageTargetContext target,
  SabotageModuleSpec spec, {
  double? targetXOverride,
}) => target.triggerPhantomEcho(spec.durationSec);

void _applyEmpCharge(
  SabotageTargetContext target,
  SabotageModuleSpec spec, {
  double? targetXOverride,
}) => target.spawnEmpDepthCharge(targetXOverride: targetXOverride);

/// Central data-driven registry for all Sabotage Modules.
abstract final class SabotageRegistry {
  static const Map<SabotageModuleId, SabotageModuleSpec> specs = {
    SabotageModuleId.siltCloud: SabotageModuleSpec(
      id: SabotageModuleId.siltCloud,
      name: 'Silt Cloud',
      shortLabel: 'SILT',
      barCost: 1,
      reactorCost: GameConstants.reactorBar1Threshold,
      durationSec: 4.0,
      assetPath: 'assets/images/mod_silt_cloud.png',
      counterplayHint: 'Fire Sonar Ping to clear silt for 2.0s',
      applyEffect: _applySiltCloud,
    ),
    SabotageModuleId.gyroScramble: SabotageModuleSpec(
      id: SabotageModuleId.gyroScramble,
      name: 'Gyro Scramble',
      shortLabel: 'GYRO',
      barCost: 1,
      reactorCost: GameConstants.reactorBar1Threshold,
      durationSec: 3.5,
      assetPath: 'assets/images/mod_gyro_scramble.png',
      counterplayHint: 'Release steering for 50% auto-gyro stabilization',
      applyEffect: _applyGyroScramble,
    ),
    SabotageModuleId.pressureShear: SabotageModuleSpec(
      id: SabotageModuleId.pressureShear,
      name: 'Pressure Shear',
      shortLabel: 'SHEAR',
      barCost: 2,
      reactorCost: GameConstants.reactorBar2Threshold,
      durationSec: 5.0,
      assetPath: 'assets/images/mod_pressure_shear.png',
      counterplayHint: 'Hold center channel to avoid wall scrapes',
      applyEffect: _applyPressureShear,
    ),
    SabotageModuleId.phantomEcho: SabotageModuleSpec(
      id: SabotageModuleId.phantomEcho,
      name: 'Phantom Echo',
      shortLabel: 'ECHO',
      barCost: 2,
      reactorCost: GameConstants.reactorBar2Threshold,
      durationSec: 6.0,
      assetPath: 'assets/images/mod_phantom_echo.png',
      counterplayHint: 'Real rocks cast rim shadows; fakes flicker every 1.2s',
      applyEffect: _applyPhantomEcho,
    ),
    SabotageModuleId.empDepthCharge: SabotageModuleSpec(
      id: SabotageModuleId.empDepthCharge,
      name: 'EMP Depth Charge',
      shortLabel: 'EMP',
      barCost: 3,
      reactorCost: GameConstants.reactorBar3Threshold,
      durationSec: 1.8, // 1.8s fuse
      assetPath: 'assets/images/mod_emp_charge.png',
      counterplayHint: 'Hold Dive Brake so mine detonates harmlessly below',
      applyEffect: _applyEmpCharge,
    ),
  };

  static const List<SabotageModuleId> defaultDeck = [
    SabotageModuleId.siltCloud,
    SabotageModuleId.pressureShear,
    SabotageModuleId.empDepthCharge,
  ];

  static SabotageModuleSpec of(SabotageModuleId id) => specs[id]!;
}
