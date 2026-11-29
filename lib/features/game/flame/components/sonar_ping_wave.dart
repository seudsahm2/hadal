import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

/// Expanding golden acoustic distortion wave (`sonar_ripple.frag`).
///
/// Expands to `320.0 px` over `0.8s` (`HADAL Creative, Numerical Balance & Data Contracts.md` §1).
/// Falls back cleanly to `canvas.drawCircle` in headless tests without shaders.
class SonarPingWave extends Component {
  SonarPingWave({ui.FragmentProgram? sonarRippleProgram})
      : _rippleShader = sonarRippleProgram?.fragmentShader(),
        super(priority: 22);

  ui.FragmentShader? _rippleShader;
  bool isActive = false;
  double originX = 0.0;
  double originY = 0.0;
  double currentRadius = 0.0;
  double _elapsed = 0.0;
  double _shaderTime = 0.0;

  final Paint _shaderPaint = Paint();
  final Paint _outerRingPaint = Paint()
    ..color = HadalColors.sonarGold
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;

  final Paint _innerEchoPaint = Paint()
    ..color = HadalColors.sonarSpecular.withValues(alpha: 0.45)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;

  void attachProgram(ui.FragmentProgram? program) {
    _rippleShader = program?.fragmentShader();
  }

  void trigger(double x, double y) {
    isActive = true;
    originX = x;
    originY = y;
    currentRadius = 0.0;
    _elapsed = 0.0;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    _shaderTime += clampedDt;
    if (!isActive) return;

    _elapsed += clampedDt;
    final progress =
        (_elapsed / GameConstants.sonarExpandDurationSeconds).clamp(0.0, 1.0);
    currentRadius = progress * GameConstants.sonarMaxRadiusPx;

    if (progress >= 1.0) {
      isActive = false;
    }
  }

  @override
  void render(Canvas canvas) {
    if (!isActive) return;
    super.render(canvas);

    final progress =
        (_elapsed / GameConstants.sonarExpandDurationSeconds).clamp(0.0, 1.0);
    final alpha = (1.0 - progress * 0.65).clamp(0.0, 1.0);

    final shader = _rippleShader;
    if (shader != null) {
      final m = canvas.getTransform();
      final scaleX = m[0];
      final scaleY = m[5];
      final fragOriginX = originX * scaleX + m[12];
      final fragOriginY = originY * scaleY + m[13];

      shader
        ..setFloat(0, GameConstants.logicalViewportWidth * scaleX)
        ..setFloat(1, GameConstants.logicalViewportHeight * scaleY)
        ..setFloat(2, fragOriginX)
        ..setFloat(3, fragOriginY)
        ..setFloat(4, currentRadius)
        ..setFloat(5, alpha)
        ..setFloat(6, _shaderTime)
        ..setFloat(7, scaleX);

      _shaderPaint.shader = shader;
      final pad = currentRadius + 24.0;
      canvas.drawRect(
        Rect.fromLTWH(originX - pad, originY - pad, pad * 2, pad * 2),
        _shaderPaint,
      );
      return;
    }

    // Headless test fallback
    _outerRingPaint.color = HadalColors.sonarGold.withValues(alpha: alpha);
    canvas.drawCircle(
      Offset(originX, originY),
      currentRadius,
      _outerRingPaint,
    );

    if (currentRadius > 28.0) {
      _innerEchoPaint.color =
          HadalColors.sonarSpecular.withValues(alpha: alpha * 0.55);
      canvas.drawCircle(
        Offset(originX, originY),
        currentRadius - 22.0,
        _innerEchoPaint,
      );
    }
  }
}
