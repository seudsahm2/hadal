import 'dart:math' as math;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

/// Bioluminescent Jelly-Swarm cluster with pulsing sinusoidal tendrils.
///
/// Contact deals `-5.0 PSI` and applies a `45%` horizontal thrust slow for
/// `2.5s` unless dispersed by a Sonar Ping.
class JellySwarm extends PositionComponent {
  JellySwarm()
      : super(size: Vector2(54.0, 48.0), anchor: Anchor.center, priority: 8);

  bool inUse = false;
  bool dispersed = false;
  double _bobPhase = 0.0;

  static const double _hitRadius = 24.0;

  // Pre-allocated Paints & Paths (zero hot-loop allocations)
  final Paint _bellPaint = Paint()
    ..color = const Color(0xFF22D3EE).withValues(alpha: 0.78);
  final Paint _glowPaint = Paint()
    ..color = HadalColors.aetherOreHalo.withValues(alpha: 0.24);
  final Paint _tendrilPaint = Paint()
    ..color = const Color(0xFF22D3EE).withValues(alpha: 0.60)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  final Path _tendrilPath = Path();

  static const List<Offset> _bellOffsets = <Offset>[
    Offset(15, 14),
    Offset(32, 11),
    Offset(22, 27),
    Offset(40, 24),
  ];

  void configure({
    required double x,
    required double y,
    required double phaseOffset,
  }) {
    position.setValues(x, y);
    dispersed = false;
    _bobPhase = phaseOffset;
  }

  bool checkPodContact(double podX, double podY, double podHalfW) {
    if (dispersed) return false;
    final dx = podX - position.x;
    final dy = podY - position.y;
    final reach = _hitRadius + podHalfW * 0.6;
    if (dx * dx + dy * dy <= reach * reach) {
      dispersed = true;
      return true;
    }
    return false;
  }

  void disperseBySonar() {
    dispersed = true;
  }

  @override
  void update(double dt) {
    super.update(dt);
    _bobPhase += dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds) * 3.8;
  }

  @override
  void render(Canvas canvas) {
    if (dispersed) return;
    super.render(canvas);

    final pulse = 0.85 + 0.15 * math.sin(_bobPhase * 1.5);
    for (var i = 0; i < _bellOffsets.length; i++) {
      final base = _bellOffsets[i];
      final bobY = math.sin(_bobPhase + i * 1.4) * 2.5;
      final cx = base.dx;
      final cy = base.dy + bobY;

      canvas.drawCircle(Offset(cx, cy), 9.5 * pulse, _glowPaint);
      canvas.drawCircle(Offset(cx, cy), 5.0 * pulse, _bellPaint);

      // Pulsing bioluminescent tendrils
      final sway1 = math.sin(_bobPhase * 1.4 + i) * 3.5;
      final sway2 = math.cos(_bobPhase * 1.4 + i) * 4.0;

      _tendrilPath
        ..reset()
        ..moveTo(cx - 2.2, cy + 4.0)
        ..quadraticBezierTo(cx - 2.5 + sway1, cy + 10.0, cx - 3.0 + sway2, cy + 17.0)
        ..moveTo(cx + 2.2, cy + 4.0)
        ..quadraticBezierTo(cx + 2.5 - sway1, cy + 10.0, cx + 3.0 - sway2, cy + 17.0);
      canvas.drawPath(_tendrilPath, _tendrilPaint);
    }
  }
}
