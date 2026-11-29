import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

/// Zero-allocation pooled spark & floating feedback layer (`priority: 25`).
///
/// Pre-allocates 40 spark slots for Aether-Ore Graze bursts (`#F5B041`),
/// direct ore pickups (`#34D399`), and Basalt collision sparks (`#EF4444`).
class SparkLayer extends Component {
  SparkLayer() : super(priority: 25);

  static const int _maxSparks = 40;
  final List<_SparkSlot> _slots = List<_SparkSlot>.generate(
    _maxSparks,
    (_) => _SparkSlot(),
    growable: false,
  );
  final math.Random _rng = math.Random(77);
  final Paint _sparkPaint = Paint();

  void emitBurst({
    required double x,
    required double y,
    required Color color,
    int count = 10,
  }) {
    var spawned = 0;
    for (var i = 0; i < _maxSparks && spawned < count; i++) {
      final s = _slots[i];
      if (!s.active) {
        final angle = (_rng.nextDouble() * math.pi * 2);
        final speed = 60.0 + _rng.nextDouble() * 140.0;
        s
          ..active = true
          ..x = x
          ..y = y
          ..vx = math.cos(angle) * speed
          ..vy = math.sin(angle) * speed
          ..life = 0.0
          ..maxLife = 0.35 + _rng.nextDouble() * 0.25
          ..radius = 1.8 + _rng.nextDouble() * 1.8
          ..color = color;
        spawned++;
      }
    }
  }

  void emitGrazeBurst(double x, double y) {
    emitBurst(x: x, y: y, color: HadalColors.sonarSpecular, count: 14);
  }

  void emitDamageBurst(double x, double y) {
    emitBurst(x: x, y: y, color: HadalColors.thermalBreachCore, count: 12);
  }

  @override
  void update(double dt) {
    super.update(dt);
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    for (var i = 0; i < _maxSparks; i++) {
      final s = _slots[i];
      if (!s.active) continue;
      s.life += clampedDt;
      if (s.life >= s.maxLife) {
        s.active = false;
        continue;
      }
      s.x += s.vx * clampedDt;
      s.y += s.vy * clampedDt;
      s.vx *= 0.94;
      s.vy *= 0.94;
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    for (var i = 0; i < _maxSparks; i++) {
      final s = _slots[i];
      if (!s.active) continue;
      final alpha = (1.0 - (s.life / s.maxLife)).clamp(0.0, 1.0);
      _sparkPaint.color = s.color.withValues(alpha: alpha);
      canvas.drawCircle(Offset(s.x, s.y), s.radius, _sparkPaint);
    }
  }
}

class _SparkSlot {
  bool active = false;
  double x = 0.0;
  double y = 0.0;
  double vx = 0.0;
  double vy = 0.0;
  double life = 0.0;
  double maxLife = 0.4;
  double radius = 2.0;
  Color color = HadalColors.sonarGold;
}
