import 'package:flame/collisions.dart';
import 'package:flame/components.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/core/constants/game_constants.dart';

/// Angular basalt rock spire or wall overhang (`VISUAL_DESIGN_BIBLE.md` §4).
///
/// Designed for `TrenchComponentPool` reuse: all `Paint`s, `Path`s, and
/// polygon vertices are pre-allocated and mutated in-place on `configure()`.
class BasaltSpire extends PositionComponent {
  BasaltSpire() : super(anchor: Anchor.topLeft, priority: 5);

  bool inUse = false;
  double sonarRevealTimer = 0.0;

  Path get rockPath => _rockPath;

  // Pre-allocated Paints & Paths (zero hot-loop allocations)
  final Paint _bodyPaint = Paint()..color = HadalColors.foregroundBasalt;
  final Paint _facetPaint = Paint()..color = HadalColors.midgroundCanyon;
  final Paint _rimPaint = Paint()
    ..color = HadalColors.basaltRimLight
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6;

  final Path _rockPath = Path();
  final Path _facetPath = Path();
  final Path _rimPath = Path();

  // Fixed 5-vertex angular polygon buffer
  final List<Vector2> _vertices = List<Vector2>.generate(
    5,
    (_) => Vector2.zero(),
    growable: false,
  );

  late final _BasaltPolygonHitbox _hitbox;
  bool _hitboxAdded = false;

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    if (!_hitboxAdded) {
      _hitbox = _BasaltPolygonHitbox(_vertices);
      add(_hitbox);
      _hitboxAdded = true;
    }
  }

  /// Reconfigures this pooled spire in-place without allocating memory.
  ///
  /// [isLeftAttached] = true for left-wall overhang, false for right-wall
  /// overhang, or null for a mid-chasm jagged spire.
  void configure({
    required double x,
    required double y,
    required double width,
    required double height,
    required double tipBias,
    bool? isLeftAttached,
  }) {
    position.setValues(x, y);
    size.setValues(width, height);
    sonarRevealTimer = 0.0;

    if (isLeftAttached == true) {
      // Jagged overhang protruding from left shaft wall
      _vertices[0].setValues(0, 0);
      _vertices[1].setValues(width * 0.72, height * 0.22);
      _vertices[2].setValues(width, height * tipBias);
      _vertices[3].setValues(width * 0.65, height * 0.84);
      _vertices[4].setValues(0, height);
    } else if (isLeftAttached == false) {
      // Jagged overhang protruding from right shaft wall
      _vertices[0].setValues(width, 0);
      _vertices[1].setValues(width, height);
      _vertices[2].setValues(width * 0.35, height * 0.84);
      _vertices[3].setValues(0, height * tipBias);
      _vertices[4].setValues(width * 0.28, height * 0.22);
    } else {
      // Mid-chasm angular basalt spire
      final peakX = width * tipBias;
      _vertices[0].setValues(peakX, 0);
      _vertices[1].setValues(width, height * 0.38);
      _vertices[2].setValues(width * 0.82, height);
      _vertices[3].setValues(width * 0.18, height);
      _vertices[4].setValues(0, height * 0.42);
    }

    _rebuildPaths();
    if (_hitboxAdded) {
      _hitbox.updateVertices(_vertices);
    }
  }

  void _rebuildPaths() {
    _rockPath
      ..reset()
      ..moveTo(_vertices[0].x, _vertices[0].y)
      ..lineTo(_vertices[1].x, _vertices[1].y)
      ..lineTo(_vertices[2].x, _vertices[2].y)
      ..lineTo(_vertices[3].x, _vertices[3].y)
      ..lineTo(_vertices[4].x, _vertices[4].y)
      ..close();

    // Inner darker basalt facet for 3D chisel depth
    _facetPath
      ..reset()
      ..moveTo(_vertices[0].x, _vertices[0].y)
      ..lineTo(_vertices[2].x, _vertices[2].y)
      ..lineTo(_vertices[3].x, _vertices[3].y)
      ..lineTo(_vertices[4].x, _vertices[4].y)
      ..close();

    // Rim-light highlights the upper/inner edges facing the player's spotlight
    _rimPath
      ..reset()
      ..moveTo(_vertices[0].x, _vertices[0].y)
      ..lineTo(_vertices[1].x, _vertices[1].y)
      ..lineTo(_vertices[2].x, _vertices[2].y)
      ..moveTo(_vertices[0].x, _vertices[0].y)
      ..lineTo(_vertices[2].x, _vertices[2].y);
  }

  @override
  void update(double dt) {
    super.update(dt);
    if (sonarRevealTimer > 0.0) {
      sonarRevealTimer = (sonarRevealTimer -
              dt.clamp(0.0, GameConstants.maxPhysicsDtSeconds))
          .clamp(0.0, GameConstants.sonarRevealDurationSeconds);
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    canvas.drawPath(_rockPath, _bodyPaint);
    canvas.drawPath(_facetPath, _facetPaint);
    canvas.drawPath(_rimPath, _rimPaint);
  }
}

class _BasaltPolygonHitbox extends PolygonHitbox {
  _BasaltPolygonHitbox(super.vertices);

  void updateVertices(List<Vector2> vertices) {
    refreshVertices(newVertices: vertices);
  }
}
