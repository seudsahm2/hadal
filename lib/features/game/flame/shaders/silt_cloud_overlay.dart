import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/flame/components/bathysphere_pod.dart';

/// Silt Cloud sabotage overlay (`silt_cloud.frag`, `priority: 30`).
///
/// Obscures 65% of the target's viewport for `4.0s`.
/// Counterplay: Firing Sonar Ping clears the silt for `2.0s`.
class SiltCloudOverlay extends Component {
  SiltCloudOverlay({
    required this.pod,
    ui.FragmentProgram? siltCloudProgram,
  })  : _shader = siltCloudProgram?.fragmentShader(),
        super(priority: 30);

  final BathyspherePod pod;
  ui.FragmentShader? _shader;

  double activeTimer = 0.0;
  double sonarClearTimer = 0.0;
  double _time = 0.0;

  final Paint _shaderPaint = Paint();
  final Paint _fallbackPaint = Paint()
    ..color = const Color(0xCC1E1A14);

  bool get isActive => activeTimer > 0.0;
  bool get isObscuring => activeTimer > 0.0 && sonarClearTimer <= 0.0;

  void attachProgram(ui.FragmentProgram? program) {
    _shader = program?.fragmentShader();
  }

  void trigger({double durationSec = 4.0}) {
    activeTimer = durationSec;
  }

  void clearBySonar({double durationSec = 2.0}) {
    if (activeTimer > 0.0) {
      sonarClearTimer = durationSec;
    }
  }

  @override
  void update(double dt) {
    super.update(dt);
    final clampedDt = dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
    _time += clampedDt;

    if (activeTimer > 0.0) {
      activeTimer = (activeTimer - clampedDt).clamp(0.0, 10.0);
    }
    if (sonarClearTimer > 0.0) {
      sonarClearTimer = (sonarClearTimer - clampedDt).clamp(0.0, 10.0);
    }
  }

  @override
  void render(Canvas canvas) {
    if (!isObscuring) return;
    super.render(canvas);

    final py = pod.position.y;
    final top = py - 500.0;
    const w = GameConstants.logicalViewportWidth;
    const h = 1150.0;

    final intensity = (activeTimer / 0.6).clamp(0.0, 1.0);
    final shader = _shader;
    if (shader != null) {
      final m = canvas.getTransform();
      shader
        ..setFloat(0, GameConstants.logicalViewportWidth * m[0])
        ..setFloat(1, GameConstants.logicalViewportHeight * m[5])
        ..setFloat(2, _time)
        ..setFloat(3, intensity);

      _shaderPaint.shader = shader;
      canvas.drawRect(Rect.fromLTWH(0, top, w, h), _shaderPaint);
      return;
    }

    _fallbackPaint.color = const Color(0xFF1E1A14).withValues(alpha: 0.65 * intensity);
    canvas.drawRect(Rect.fromLTWH(0, top, w, h), _fallbackPaint);
  }
}
