import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

enum ThermalVentPhase { dormant, telegraph, active }

/// Wall-mounted hydrothermal vent cycling between dormant, telegraph, and
/// pooled rising heat-plume particles (`#EF4444` to `#F97316`).
///
/// Active plume contact drains `-18.0 PSI/sec` (`* damageTakenMultiplier`).
class ThermalVent extends PositionComponent {
  ThermalVent() : super(anchor: Anchor.topLeft, priority: 7);

  static const double _dormantSec = 1.6;
  static const double _telegraphSec = 1.2;
  static const double _activeSec = 1.5;
  static const double _cycleSec = _dormantSec + _telegraphSec + _activeSec;
  static const double plumeWidth = 155.0;
  static const double plumeHeight = 28.0;
  static const int _particleCount = 16;

  bool inUse = false;
  bool isLeftWall = true;
  double _cycleTimer = 0.0;
  double sonarRevealTimer = 0.0;

  // Pre-allocated Paints & Pooled Plume Particles (zero hot-loop allocations)
  final Paint _fissurePaint = Paint()..color = HadalColors.thermalBreachCore;
  final Paint _telegraphPaint = Paint()
    ..color = HadalColors.thermalHeatDistortion.withValues(alpha: 0.45);
  final Paint _particlePaint = Paint();

  final List<_VentParticle> _particles = List<_VentParticle>.generate(
    _particleCount,
    (i) => _VentParticle(
      t: i / _particleCount,
      yOffset: ((i * 7) % 13) - 6.0,
      radius: 3.5 + (i % 4) * 1.4,
      riseBias: ((i % 3) - 1) * 5.0,
    ),
    growable: false,
  );

  ThermalVentPhase get phase {
    final t = _cycleTimer % _cycleSec;
    if (t < _dormantSec) return ThermalVentPhase.dormant;
    if (t < _dormantSec + _telegraphSec) return ThermalVentPhase.telegraph;
    return ThermalVentPhase.active;
  }

  void configure({
    required double x,
    required double y,
    required bool isLeftWall,
    required double initialPhaseOffset,
  }) {
    position.setValues(x, y);
    size.setValues(plumeWidth, plumeHeight);
    this.isLeftWall = isLeftWall;
    _cycleTimer = initialPhaseOffset % _cycleSec;
    sonarRevealTimer = 0.0;
  }

  bool overlapsActivePlume(
    double podX,
    double podY,
    double podHalfW,
    double podHalfH,
  ) {
    if (phase != ThermalVentPhase.active) return false;

    final left = position.x;
    final right = position.x + plumeWidth;
    final top = position.y + 4.0;
    final bottom = position.y + plumeHeight - 4.0;

    return (podX + podHalfW) > left &&
        (podX - podHalfW) < right &&
        (podY + podHalfH) > top &&
        (podY - podHalfH) < bottom;
  }

  @override
  void update(double dt) {
    super.update(dt);
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    _cycleTimer += clampedDt;
    if (sonarRevealTimer > 0.0) {
      sonarRevealTimer = (sonarRevealTimer - clampedDt)
          .clamp(0.0, GameConstants.sonarRevealDurationSeconds);
    }

    if (phase == ThermalVentPhase.active) {
      for (var i = 0; i < _particleCount; i++) {
        final p = _particles[i];
        p.t = (p.t + clampedDt * 1.35) % 1.0;
      }
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);

    final nozzleX = isLeftWall ? 0.0 : plumeWidth - 8.0;
    final currentPhase = phase;

    // Wall fissure nozzle
    canvas.drawRect(
      Rect.fromLTWH(nozzleX, 4, 8, plumeHeight - 8),
      _fissurePaint,
    );

    if (currentPhase == ThermalVentPhase.telegraph) {
      final pulse = 0.35 + 0.35 * math.sin(_cycleTimer * 18.0);
      _telegraphPaint.color =
          HadalColors.thermalHeatDistortion.withValues(alpha: pulse);
      final startX = isLeftWall ? 8.0 : plumeWidth - 46.0;
      canvas.drawRect(
        Rect.fromLTWH(startX, 7, 38.0, plumeHeight - 14),
        _telegraphPaint,
      );
    } else if (currentPhase == ThermalVentPhase.active) {
      const centerY = plumeHeight * 0.5;
      for (var i = 0; i < _particleCount; i++) {
        final p = _particles[i];
        final progress = p.t;
        final px = isLeftWall
            ? 8.0 + progress * (plumeWidth - 14.0)
            : (plumeWidth - 8.0) - progress * (plumeWidth - 14.0);
        final py = centerY +
            p.yOffset * (0.4 + progress * 0.8) -
            progress * (6.0 + p.riseBias);
        final radius = p.radius * (1.0 - progress * 0.45);
        final alpha = (1.0 - progress).clamp(0.0, 1.0) * 0.82;

        // Lerp #EF4444 (core) -> #F97316 (heat plume)
        _particlePaint.color = Color.lerp(
          HadalColors.thermalBreachCore,
          HadalColors.thermalHeatDistortion,
          progress,
        )!
            .withValues(alpha: alpha);

        canvas.drawCircle(Offset(px, py), radius, _particlePaint);
      }
    }
  }
}

class _VentParticle {
  _VentParticle({
    required this.t,
    required this.yOffset,
    required this.radius,
    required this.riseBias,
  });

  double t;
  final double yOffset;
  final double radius;
  final double riseBias;
}
