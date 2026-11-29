import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

typedef EmpDetonationCallback = void Function(bool didHitPod, double x, double y);

/// Delayed EMP Depth Charge (`mod_emp_charge`, 3 Bars, `1.8s` fuse, `85 px` blast).
///
/// Dropped `240 px` ahead of target pod. Detonation deals `-22.0 PSI` + `1.5s`
/// thruster disable. Counterplay: Holding **Dive Brake** (`0.62x`) lets it
/// detonate harmlessly below the pod.
class EmpDepthCharge extends PositionComponent {
  EmpDepthCharge({
    required this.targetPodYProvider,
    required this.targetPodXProvider,
    this.mineSprite,
    this.onDetonate,
  }) : super(size: Vector2.all(36.0), anchor: Anchor.center, priority: 18);

  static const double spawnAheadDistancePx = 240.0;
  static const double fuseDurationSec = 1.8;
  static const double blastRadiusPx = 85.0;
  static const double sinkSpeedPxPerSec = 120.0;

  final double Function() targetPodXProvider;
  final double Function() targetPodYProvider;
  Sprite? mineSprite;
  EmpDetonationCallback? onDetonate;

  bool inUse = false;
  bool detonated = false;
  double fuseRemaining = fuseDurationSec;

  final Paint _spritePaint = Paint()..blendMode = BlendMode.screen;
  final Paint _mineBodyPaint = Paint()..color = HadalColors.foregroundBasalt;
  final Paint _mineCorePaint = Paint()..color = HadalColors.thermalBreachCore;
  final Paint _ringPaint = Paint()
    ..color = HadalColors.thermalBreachCore
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;
  final Vector2 _spriteSize = Vector2.all(36.0);

  void configure({
    required double x,
    required double y,
    Sprite? sprite,
    EmpDetonationCallback? callback,
  }) {
    position.setValues(x, y);
    mineSprite = sprite;
    onDetonate = callback;
    detonated = false;
    fuseRemaining = fuseDurationSec;
  }

  @override
  void update(double dt) {
    if (detonated || !inUse) return;
    super.update(dt);
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    position.y += sinkSpeedPxPerSec * clampedDt;
    fuseRemaining -= clampedDt;

    if (fuseRemaining <= 0.0) {
      detonated = true;
      final px = targetPodXProvider();
      final py = targetPodYProvider();
      final dx = px - position.x;
      final dy = py - position.y;
      final hit = (dx * dx + dy * dy) <= (blastRadiusPx * blastRadiusPx);
      onDetonate?.call(hit, position.x, position.y);
      inUse = false;
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    if (detonated || !inUse) return;
    super.render(canvas);

    final progress = (1.0 - (fuseRemaining / fuseDurationSec)).clamp(0.0, 1.0);
    final pulse = 0.5 + 0.5 * math.sin(progress * 28.0);

    // Pulsing 85 px blast-radius fuse ring
    _ringPaint.color = Color.lerp(
      HadalColors.thermalBreachCore,
      HadalColors.sonarSpecular,
      pulse,
    )!
        .withValues(alpha: 0.35 + 0.45 * progress);
    canvas.drawCircle(
      const Offset(18, 18),
      blastRadiusPx,
      _ringPaint,
    );

    final sprite = mineSprite;
    if (sprite != null) {
      sprite.render(
        canvas,
        size: _spriteSize,
        overridePaint: _spritePaint,
      );
    } else {
      canvas.drawCircle(const Offset(18, 18), 14.0, _mineBodyPaint);
      canvas.drawCircle(const Offset(18, 18), 6.0, _mineCorePaint);
    }
  }
}
