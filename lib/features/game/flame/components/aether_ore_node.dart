import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

/// Jagged emerald Aether-Ore crystal cluster with an outer Graze Ring.
///
/// Direct hit: `+14.0` Reactor Capacitor, `+25` Score.
/// Skimming within `28.0 px` (`* grazeRadiusMultiplier`) without hitting core:
/// **Graze Bonus** (`+28.0` Reactor Capacitor, `+60` Score + golden sparks).
class AetherOreNode extends PositionComponent {
  AetherOreNode()
      : super(size: Vector2.all(26.0), anchor: Anchor.center, priority: 6);

  bool inUse = false;
  bool collected = false;
  bool grazed = false;
  bool enteredGrazeRing = false;
  double sonarRevealTimer = 0.0;
  Sprite? _oreSprite;

  double _pulsePhase = 0.0;
  double _grazeRadius = 13.0 + GameConstants.grazeRadiusPx;

  static const double _coreHitRadius = 15.0;

  // Pre-allocated Paints & Paths (zero hot-loop allocations)
  final Paint _corePaint = Paint()..color = HadalColors.aetherOreCore;
  final Paint _spriteScreenPaint = Paint()..blendMode = BlendMode.screen;
  final Vector2 _spriteSize = Vector2.all(28.0);
  final Vector2 _spriteOffset = Vector2(-1.0, -1.0);
  final Paint _haloPaint = Paint()
    ..color = HadalColors.aetherOreHalo.withValues(alpha: 0.28)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final Paint _grazeRingPaint = Paint()
    ..color = HadalColors.aetherOreHalo.withValues(alpha: 0.22)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;
  final Paint _grazeActivePaint = Paint()
    ..color = HadalColors.sonarGold.withValues(alpha: 0.78)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8;

  final Path _crystalPath = Path()
    ..moveTo(13, 1)
    ..lineTo(23, 9)
    ..lineTo(19, 24)
    ..lineTo(7, 24)
    ..lineTo(3, 10)
    ..close();

  void configure({
    required double x,
    required double y,
    required double grazeRadiusMultiplier,
    Sprite? oreSprite,
  }) {
    position.setValues(x, y);
    collected = false;
    grazed = false;
    enteredGrazeRing = false;
    sonarRevealTimer = 0.0;
    _oreSprite = oreSprite;
    _pulsePhase = 0.0;
    _grazeRadius =
        13.0 + (GameConstants.grazeRadiusPx * grazeRadiusMultiplier);
  }

  /// Evaluates pod proximity: returns `0` = none, `1` = direct collect, `2` = graze bonus.
  int evaluatePodProximity(
    double podX,
    double podY,
    double podHalfCoreWidth,
  ) {
    if (collected || grazed) return 0;

    final dx = podX - position.x;
    final dy = podY - position.y;
    final distSq = dx * dx + dy * dy;

    final directDist = _coreHitRadius + podHalfCoreWidth * 0.65;
    if (distSq <= directDist * directDist) {
      collected = true;
      return 1;
    }

    final outerDist = _grazeRadius + podHalfCoreWidth * 0.5;
    if (distSq <= outerDist * outerDist) {
      enteredGrazeRing = true;
      return 0;
    }

    if (enteredGrazeRing) {
      grazed = true;
      return 2;
    }

    return 0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    _pulsePhase += clampedDt * 4.5;
    if (sonarRevealTimer > 0.0) {
      sonarRevealTimer = (sonarRevealTimer - clampedDt)
          .clamp(0.0, GameConstants.sonarRevealDurationSeconds);
    }
  }

  @override
  void render(Canvas canvas) {
    if (collected) return;
    super.render(canvas);

    final center = const Offset(13, 13);
    final haloRadius = 15.0 + math.sin(_pulsePhase) * 2.5;
    canvas.drawCircle(center, haloRadius, _haloPaint);

    if (!grazed) {
      canvas.drawCircle(
        center,
        _grazeRadius,
        enteredGrazeRing ? _grazeActivePaint : _grazeRingPaint,
      );
    }

    final sprite = _oreSprite;
    if (sprite != null) {
      sprite.render(
        canvas,
        position: _spriteOffset,
        size: _spriteSize,
        overridePaint: _spriteScreenPaint,
      );
    } else {
      canvas.drawPath(_crystalPath, _corePaint);
    }
  }
}
