import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

/// Holographic fake hazard spawned by `Phantom Echo` (`mod_phantom_echo`, 6.0s).
///
/// Counterplay: Casts **zero** spotlight rim shadow and flickers every `1.2s`.
/// Deals zero damage on contact.
class FakeEchoHazard extends PositionComponent {
  FakeEchoHazard() : super(anchor: Anchor.topLeft, priority: 16);

  bool inUse = false;
  bool isThermalFake = false;
  double remainingSec = 6.0;
  double _flickerClock = 0.0;

  final Paint _spirePaint = Paint()
    ..color = HadalColors.sonarGold.withValues(alpha: 0.55)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  final Paint _ventPaint = Paint()
    ..color = HadalColors.thermalBreachCore.withValues(alpha: 0.55)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  final Path _fakeRockPath = Path();

  void configure({
    required double x,
    required double y,
    required double width,
    required double height,
    required bool isThermal,
    double durationSec = 6.0,
  }) {
    position.setValues(x, y);
    size.setValues(width, height);
    isThermalFake = isThermal;
    remainingSec = durationSec;
    _flickerClock = 0.0;

    if (!isThermal) {
      _fakeRockPath
        ..reset()
        ..moveTo(width * 0.5, 0)
        ..lineTo(width, height * 0.4)
        ..lineTo(width * 0.8, height)
        ..lineTo(width * 0.2, height)
        ..lineTo(0, height * 0.42)
        ..close();
    }
  }

  @override
  void update(double dt) {
    if (!inUse) return;
    super.update(dt);
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    _flickerClock += clampedDt;
    remainingSec -= clampedDt;
    if (remainingSec <= 0.0) {
      inUse = false;
      removeFromParent();
    }
  }

  @override
  void render(Canvas canvas) {
    if (!inUse) return;
    // Flicker dip every 1.2s as the Phantom Echo counterplay tell
    final phase = _flickerClock % 1.2;
    if (phase > 1.02) return;

    super.render(canvas);
    if (isThermalFake) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.x, size.y),
        _ventPaint,
      );
    } else {
      canvas.drawPath(_fakeRockPath, _spirePaint);
    }
  }
}
