import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/game/flame/components/bathysphere_pod.dart';
import 'package:hadal/features/game/flame/components/sonar_ping_wave.dart';
import 'package:hadal/features/game/flame/pooling/trench_component_pool.dart';

/// 82–84% Abyssal darkness overlay with volumetric forward spotlight cone
/// (`spotlight_cone.frag`) and 3.0s Sonar Ping wireframe reveal pass.
///
/// Rendered at `priority: 15` (above rocks/ore `5..8`, below pod `20` & wave `22`).
/// Uses pre-allocated `Paint`, `Path`, and precompiled `FragmentShader` objects.
class TrenchDarknessLayer extends Component {
  TrenchDarknessLayer({
    required this.pod,
    required this.pool,
    this.sonarPingWave,
    ui.FragmentProgram? spotlightProgram,
  })  : _spotlightShader = spotlightProgram?.fragmentShader(),
        super(priority: 15);

  final BathyspherePod pod;
  final TrenchComponentPool pool;
  final SonarPingWave? sonarPingWave;
  ui.FragmentShader? _spotlightShader;

  double _elapsedTime = 0.0;

  static const double _coneLength = 250.0;

  final Paint _shaderPaint = Paint();
  final Paint _shadowPaint = Paint()
    ..color = HadalColors.abyssalVoidBottom.withValues(alpha: 0.58);
  final Paint _spireWirePaint = Paint()
    ..color = HadalColors.sonarGold
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;
  final Paint _oreWirePaint = Paint()
    ..color = HadalColors.aetherOreHalo
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;
  final Paint _ventWirePaint = Paint()
    ..color = HadalColors.thermalBreachCore
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4;

  final Path _screenPath = Path();
  final Path _conePath = Path();
  Path _maskPath = Path();

  void attachSpotlightProgram(ui.FragmentProgram? program) {
    _spotlightShader = program?.fragmentShader();
  }

  @override
  void update(double dt) {
    super.update(dt);
    _elapsedTime += dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds);
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);

    final px = pod.position.x;
    final py = pod.position.y;
    final top = py - 500.0;
    const width = GameConstants.logicalViewportWidth;
    const height = 1150.0;

    final shader = _spotlightShader;
    if (shader != null) {
      final halfAngleRad =
          (pod.hullStats.spotlightConeDegrees * 0.5) * (math.pi / 180.0);
      final podAngle = pod.angle;
      final noseX = px - math.sin(podAngle) * 28.0;
      final noseY = py + math.cos(podAngle) * 28.0;

      // Transform world coordinates into physical FlutterFragCoord pixels
      final m = canvas.getTransform();
      final scaleX = m[0];
      final scaleY = m[5];
      final podFragX = noseX * scaleX + m[12];
      final podFragY = noseY * scaleY + m[13];

      final wave = sonarPingWave;
      final sonarActive = wave != null && wave.isActive;
      final sonarFragX =
          sonarActive ? (wave.originX * scaleX + m[12]) : podFragX;
      final sonarFragY =
          sonarActive ? (wave.originY * scaleY + m[13]) : podFragY;

      shader
        ..setFloat(0, GameConstants.logicalViewportWidth * scaleX)
        ..setFloat(1, GameConstants.logicalViewportHeight * scaleY)
        ..setFloat(2, podFragX)
        ..setFloat(3, podFragY)
        ..setFloat(4, podAngle)
        ..setFloat(5, halfAngleRad)
        ..setFloat(6, _elapsedTime)
        ..setFloat(7, sonarFragX)
        ..setFloat(8, sonarFragY)
        ..setFloat(9, sonarActive ? wave.currentRadius : 0.0)
        ..setFloat(10, sonarActive ? 1.0 : 0.0)
        ..setFloat(11, scaleX);

      _shaderPaint.shader = shader;
      canvas.drawRect(Rect.fromLTWH(0, top, width, height), _shaderPaint);
    } else {
      // Deterministic Canvas fallback for headless tests
      _screenPath
        ..reset()
        ..addRect(Rect.fromLTWH(0, top, width, height));

      final halfAngleRad =
          (pod.hullStats.spotlightConeDegrees * 0.5) * (math.pi / 180.0);
      final podAngle = pod.angle;
      final noseX = px - math.sin(podAngle) * 28.0;
      final noseY = py + math.cos(podAngle) * 28.0;

      final leftAngle = podAngle - halfAngleRad;
      final rightAngle = podAngle + halfAngleRad;

      final leftEndX = noseX - math.sin(leftAngle) * _coneLength;
      final leftEndY = noseY + math.cos(leftAngle) * _coneLength;
      final rightEndX = noseX - math.sin(rightAngle) * _coneLength;
      final rightEndY = noseY + math.cos(rightAngle) * _coneLength;

      _conePath
        ..reset()
        ..moveTo(noseX - 6.0, noseY)
        ..lineTo(noseX + 6.0, noseY)
        ..lineTo(rightEndX, rightEndY)
        ..lineTo(leftEndX, leftEndY)
        ..close();

      _maskPath = Path.combine(PathOperation.difference, _screenPath, _conePath);
      canvas.drawPath(_maskPath, _shadowPaint);
    }

    // 2. Render Sonar-revealed wireframe silhouettes above the 82% darkness
    final spires = pool.activeSpires;
    for (var i = 0; i < spires.length; i++) {
      final s = spires[i];
      if (s.sonarRevealTimer <= 0.0) continue;
      final alpha = (s.sonarRevealTimer / GameConstants.sonarRevealDurationSeconds)
          .clamp(0.0, 1.0);
      _spireWirePaint.color = HadalColors.sonarGold.withValues(alpha: alpha * 0.85);
      canvas.save();
      canvas.translate(s.position.x, s.position.y);
      canvas.drawPath(s.rockPath, _spireWirePaint);
      canvas.restore();
    }

    final ores = pool.activeOres;
    for (var i = 0; i < ores.length; i++) {
      final o = ores[i];
      if (o.collected || o.sonarRevealTimer <= 0.0) continue;
      final alpha = (o.sonarRevealTimer / GameConstants.sonarRevealDurationSeconds)
          .clamp(0.0, 1.0);
      _oreWirePaint.color =
          HadalColors.aetherOreHalo.withValues(alpha: alpha * 0.95);
      canvas.drawCircle(Offset(o.position.x, o.position.y), 14.0, _oreWirePaint);
    }

    final vents = pool.activeVents;
    for (var i = 0; i < vents.length; i++) {
      final v = vents[i];
      if (v.sonarRevealTimer <= 0.0) continue;
      final alpha = (v.sonarRevealTimer / GameConstants.sonarRevealDurationSeconds)
          .clamp(0.0, 1.0);
      _ventWirePaint.color =
          HadalColors.thermalBreachCore.withValues(alpha: alpha * 0.85);
      canvas.drawRect(
        Rect.fromLTWH(v.position.x, v.position.y, v.size.x, v.size.y),
        _ventWirePaint,
      );
    }
  }
}
