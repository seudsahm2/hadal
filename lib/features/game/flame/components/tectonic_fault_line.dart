import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

/// Living seismic Tectonic Fault Line (`fault_line.frag`) separating the
/// Top 44% Rival viewport and Bottom 52% Player viewport (`VISUAL_DESIGN_BIBLE.md` §3).
///
/// Maintains a spring-damped `bendAmplitude` that physically flexes toward the
/// target's half whenever a Sabotage Module or cross-fault Sonar Ping fires.
class TectonicFaultLine {
  TectonicFaultLine({ui.FragmentProgram? faultLineProgram})
      : _shader = faultLineProgram?.fragmentShader();

  ui.FragmentShader? _shader;
  double _time = 0.0;
  double bendAmplitude = 0.0;
  double _bendVelocity = 0.0;

  static const double _springStiffness = 140.0;
  static const double _springDamping = 9.5;

  final Paint _shaderPaint = Paint();
  final Paint _fallbackCorePaint = Paint()
    ..color = HadalColors.sonarSpecular
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.4;
  final Paint _fallbackGlowPaint = Paint()
    ..color = HadalColors.sonarGold.withValues(alpha: 0.45)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 8.0;
  final Path _fallbackPath = Path();

  void attachProgram(ui.FragmentProgram? program) {
    _shader = program?.fragmentShader();
  }

  /// Applies a seismic shockwave toward the rival (`towardRival: true`, bends up)
  /// or toward the player (`towardRival: false`, bends down).
  void triggerShockwave({required bool towardRival, double impulse = 240.0}) {
    _bendVelocity += towardRival ? -impulse : impulse;
  }

  void update(double dt) {
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    _time += clampedDt;

    // Spring-damper oscillation back to rest
    final force = -_springStiffness * bendAmplitude - _springDamping * _bendVelocity;
    _bendVelocity += force * clampedDt;
    bendAmplitude += _bendVelocity * clampedDt;

    if (bendAmplitude.abs() < 0.05 && _bendVelocity.abs() < 0.2) {
      bendAmplitude = 0.0;
      _bendVelocity = 0.0;
    }
  }

  void render(Canvas canvas, Size gameSize) {
    final bandTop = gameSize.height * GameConstants.topRivalViewportFraction;
    final bandHeight = gameSize.height * GameConstants.faultLineDividerFraction;
    final centerY = bandTop + bandHeight * 0.5;

    final shader = _shader;
    if (shader != null) {
      final m = canvas.getTransform();
      final scaleX = m[0];
      final scaleY = m[5];

      shader
        ..setFloat(0, gameSize.width * scaleX)
        ..setFloat(1, gameSize.height * scaleY)
        ..setFloat(2, _time)
        ..setFloat(3, bendAmplitude * scaleY);

      _shaderPaint.shader = shader;
      canvas.drawRect(
        Rect.fromLTWH(0, bandTop - 22.0, gameSize.width, bandHeight + 44.0),
        _shaderPaint,
      );
      return;
    }

    // Headless test fallback
    _fallbackPath.reset();
    const steps = 16;
    for (var i = 0; i <= steps; i++) {
      final u = i / steps;
      final x = u * gameSize.width;
      final arch = math.sin(u * math.pi) * bendAmplitude;
      final jitter = math.sin(u * 38.0 + _time * 9.0) * 1.8;
      final y = centerY + arch + jitter;
      if (i == 0) {
        _fallbackPath.moveTo(x, y);
      } else {
        _fallbackPath.lineTo(x, y);
      }
    }
    canvas.drawPath(_fallbackPath, _fallbackGlowPaint);
    canvas.drawPath(_fallbackPath, _fallbackCorePaint);
  }
}
