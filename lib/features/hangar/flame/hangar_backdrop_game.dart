import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/painting.dart';
import 'package:hadal/app/theme/hadal_colors.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/flame/sprites/hadal_sprite_cache.dart';
import 'package:hadal/features/hangar/domain/hull_cosmetic.dart';

/// Live animated Flame docking-bay backdrop for "The Bathysphere Hangar".
///
/// Implements `VISUAL_DESIGN_BIBLE.md` Section 5:
/// - Vertical Abyssal Void gradient (`#04070B` -> `#010204`)
/// - Volumetric top-down light shafts
/// - Floating deep-sea dust motes (pre-allocated fixed pool, zero GC)
/// - Suspended Tether-Class Bathysphere silhouette with gentle buoyancy sway
class HangarBackdropGame extends FlameGame {
  HangarBackdropGame();

  static const int _moteCount = 42;
  static const double _maxDt = 0.05;

  final math.Random _rng = math.Random(11000);
  final List<_DustMote> _motes = <_DustMote>[];

  // Pre-allocated Paints & Paths (zero hot-loop allocations)
  final Paint _bgPaint = Paint();
  final Paint _shaftPaint = Paint();
  final Paint _motePaint = Paint();
  final Paint _hullPaint = Paint()..color = HadalColors.foregroundBasalt;
  final Paint _hullRimPaint = Paint()
    ..color = HadalColors.basaltRimLight
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;
  final Paint _floodlightPaint = Paint()
    ..color = HadalColors.sonarGold.withValues(alpha: 0.85);
  final Paint _tetherPaint = Paint()
    ..color = HadalColors.cockpitBezel
    ..strokeWidth = 1.2;

  final Path _shaftLeftPath = Path();
  final Path _shaftRightPath = Path();
  final Path _podBodyPath = Path();

  final HadalSpriteCache _spriteCache = HadalSpriteCache();
  PodHullId _selectedPod = PodHullId.vesperaDart;
  HullCosmeticId _selectedCosmetic = HullCosmeticId.obsidianStealth;

  final Paint _spritePaint = Paint()..blendMode = BlendMode.screen;
  final Paint _cosmeticAuraPaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.0;
  final Vector2 _spriteSize = Vector2(72, 118);
  final Vector2 _spritePos = Vector2(-36, -59);

  double _elapsed = 0.0;
  Vector2 _cachedSize = Vector2.zero();

  void setPodAndCosmetic(PodHullId pod, HullCosmeticId cosmetic) {
    _selectedPod = pod;
    _selectedCosmetic = cosmetic;
  }

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    await _spriteCache.preloadAll(images);
    for (var i = 0; i < _moteCount; i++) {
      _motes.add(
        _DustMote(
          nx: _rng.nextDouble(),
          ny: _rng.nextDouble(),
          radius: 0.9 + _rng.nextDouble() * 1.8,
          speedY: 0.008 + _rng.nextDouble() * 0.016,
          driftPhase: _rng.nextDouble() * math.pi * 2,
          isGold: _rng.nextDouble() < 0.22,
          alpha: 0.18 + _rng.nextDouble() * 0.42,
        ),
      );
    }
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    if (size.x <= 0 || size.y <= 0) return;
    _cachedSize = size.clone();

    _bgPaint.shader = ui.Gradient.linear(Offset.zero, Offset(0, size.y), const [
      HadalColors.abyssalVoidTop,
      HadalColors.abyssalVoidBottom,
    ]);

    _shaftPaint.shader = ui.Gradient.linear(
      Offset(size.x * 0.5, 0),
      Offset(size.x * 0.5, size.y * 0.78),
      [
        HadalColors.sonarGold.withValues(alpha: 0.08),
        HadalColors.sonarGold.withValues(alpha: 0.0),
      ],
    );

    _shaftLeftPath
      ..reset()
      ..moveTo(size.x * 0.24, 0)
      ..lineTo(size.x * 0.36, 0)
      ..lineTo(size.x * 0.56, size.y * 0.78)
      ..lineTo(size.x * 0.14, size.y * 0.78)
      ..close();

    _shaftRightPath
      ..reset()
      ..moveTo(size.x * 0.60, 0)
      ..lineTo(size.x * 0.72, 0)
      ..lineTo(size.x * 0.88, size.y * 0.72)
      ..lineTo(size.x * 0.48, size.y * 0.72)
      ..close();
  }

  @override
  void update(double dt) {
    super.update(dt);
    final clampedDt = dt.clamp(0.0, _maxDt);
    _elapsed += clampedDt;

    for (var i = 0; i < _motes.length; i++) {
      final m = _motes[i];
      m.ny -= m.speedY * clampedDt;
      if (m.ny < -0.02) {
        m.ny = 1.02;
      }
    }
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    final w = _cachedSize.x;
    final h = _cachedSize.y;
    if (w <= 0 || h <= 0) return;

    // 1. Abyssal Void vertical gradient
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), _bgPaint);

    // 2. Volumetric top-down docking bay light shafts
    canvas.drawPath(_shaftLeftPath, _shaftPaint);
    canvas.drawPath(_shaftRightPath, _shaftPaint);

    // 3. Suspended Tether-Class Bathysphere silhouette
    final podCenterX = w * 0.5;
    final podCenterY = h * 0.38 + math.sin(_elapsed * 1.15) * 6.0;
    final swayAngle = math.sin(_elapsed * 0.85) * 0.035;

    // Tether cable from docking gantry
    canvas.drawLine(
      Offset(podCenterX, 0),
      Offset(podCenterX, podCenterY - 36),
      _tetherPaint,
    );

    canvas.save();
    canvas.translate(podCenterX, podCenterY);
    canvas.rotate(swayAngle);

    final cosmeticSpec = HullCosmeticSpec.of(_selectedCosmetic);
    _cosmeticAuraPaint.color = cosmeticSpec.rimColor.withValues(alpha: 0.55);
    canvas.drawOval(const Rect.fromLTWH(-28, -46, 56, 92), _cosmeticAuraPaint);

    final sprite = _spriteCache.spriteForHull(_selectedPod);
    if (sprite != null) {
      if (_selectedCosmetic != HullCosmeticId.obsidianStealth) {
        _spritePaint.colorFilter = ColorFilter.mode(
          cosmeticSpec.tintColor.withValues(alpha: 0.35),
          BlendMode.srcATop,
        );
      } else {
        _spritePaint.colorFilter = null;
      }
      sprite.render(
        canvas,
        position: _spritePos,
        size: _spriteSize,
        overridePaint: _spritePaint,
      );
    } else {
      _podBodyPath
        ..reset()
        ..addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-19, -34, 38, 68),
            const Radius.circular(14),
          ),
        );
      canvas.drawPath(_podBodyPath, _hullPaint);
      canvas.drawPath(_podBodyPath, _hullRimPaint);
      canvas.drawCircle(const Offset(0, 26), 5.0, _floodlightPaint);
    }
    canvas.restore();

    // 4. Floating deep-sea dust motes
    for (var i = 0; i < _motes.length; i++) {
      final m = _motes[i];
      final x = (m.nx * w) + math.sin(_elapsed * 0.7 + m.driftPhase) * 8.0;
      final y = m.ny * h;
      _motePaint.color =
          (m.isGold ? HadalColors.sonarSpecular : HadalColors.textSecondary)
              .withValues(alpha: m.alpha);
      canvas.drawCircle(Offset(x, y), m.radius, _motePaint);
    }
  }
}

class _DustMote {
  _DustMote({
    required this.nx,
    required this.ny,
    required this.radius,
    required this.speedY,
    required this.driftPhase,
    required this.isGold,
    required this.alpha,
  });

  final double nx;
  double ny;
  final double radius;
  final double speedY;
  final double driftPhase;
  final bool isGold;
  final double alpha;
}
