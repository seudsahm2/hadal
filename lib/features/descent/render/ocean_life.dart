import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:hadal/features/descent/render/descent_palette.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

/// Wall-anchored bioluminescent kelp _reefs (render-only, seeded).
///
/// Each reef is a textured triangle mesh. Vertices sway with the current and
/// are pushed aside by passing pods, weighted by height² so the base stays
/// rooted and the frond tips move the most (HADAL v2 §6, playtest #1).
class KelpField {
  KelpField(TrenchTrack track, this.image) {
    // Reefs come from the simulation so visuals match the drag/lock zones.
    for (final r in track.reefs) {
      _reefs.add(_Reef(r.x, r.y, r.side, r.scale, r.phase));
    }
    _paint.shader = ImageShader(
      image,
      TileMode.clamp,
      TileMode.clamp,
      _identity,
    );
    final w = image.width.toDouble();
    final h = image.height.toDouble();
    for (var r = 0; r <= _rows; r++) {
      for (var c = 0; c <= _cols; c++) {
        final i = (r * (_cols + 1) + c) * 2;
        _uv[i] = c / _cols * w;
        _uv[i + 1] = r / _rows * h;
      }
    }
    var k = 0;
    for (var r = 0; r < _rows; r++) {
      for (var c = 0; c < _cols; c++) {
        final a = r * (_cols + 1) + c;
        final b = a + 1;
        final d = a + _cols + 1;
        final e = d + 1;
        _idx[k++] = a;
        _idx[k++] = b;
        _idx[k++] = d;
        _idx[k++] = b;
        _idx[k++] = e;
        _idx[k++] = d;
      }
    }
  }

  static const int _cols = 5;
  static const int _rows = 6;
  static final Float64List _identity = Float64List.fromList([
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
  ]);

  final ui.Image image;
  final List<_Reef> _reefs = [];
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;
  final Float32List _pos = Float32List((_cols + 1) * (_rows + 1) * 2);
  final Float32List _uv = Float32List((_cols + 1) * (_rows + 1) * 2);
  final Uint16List _idx = Uint16List(_cols * _rows * 6);

  void update(double dt, List<Racer> racers, double camY, double viewH) {
    for (final reef in _reefs) {
      if (reef.y < camY - 200 || reef.y > camY + viewH + 200) continue;
      // Push target: pods within reach bend the fronds away from them.
      var target = 0.0;
      for (final r in racers) {
        final dy = r.y - reef.y;
        if (dy.abs() > 130) continue;
        final dx = (r.x - reef.x).abs();
        if (dx > 170) continue;
        final k = (1 - dy.abs() / 130) * (1 - dx / 170);
        // Fronds swept downstream (the way the pod is travelling).
        target += k * (dy < 0 ? -1 : 1) * (0.6 + r.vy / 600);
      }
      target = target.clamp(-1.6, 1.6);
      reef.push += (target - reef.push) * math.min(1.0, dt * 5);
    }
  }

  void render(Canvas canvas, double camY, double viewH, double clock) {
    final w = image.width.toDouble();
    final h = image.height.toDouble();
    for (final reef in _reefs) {
      if (reef.y < camY - 140 || reef.y > camY + viewH + 140) continue;
      final size = 92 * reef.scale;
      final sx = size / w;
      final sy = size / h;
      for (var r = 0; r <= _rows; r++) {
        // Height fraction: 0 at the rooted base (image bottom) → 1 at the tips.
        final hf = 1 - r / _rows;
        final bend = hf * hf;
        for (var c = 0; c <= _cols; c++) {
          final i = (r * (_cols + 1) + c) * 2;
          final u = _uv[i] - w / 2;
          final v = _uv[i + 1] - h;
          final sway =
              math.sin(clock * 1.25 + reef.phase + hf * 2.2 + c * 0.35) *
                  9 *
                  bend +
              math.sin(clock * 2.9 + reef.phase * 1.7 + c) * 2.5 * bend;
          _pos[i] = u * sx + sway + reef.push * 30 * bend;
          _pos[i + 1] = v * sy;
        }
      }
      canvas.save();
      canvas.translate(reef.x - reef.side * 10, reef.y);
      canvas.rotate(reef.side < 0 ? math.pi / 2 : -math.pi / 2);
      final verts = ui.Vertices.raw(
        VertexMode.triangles,
        _pos,
        textureCoordinates: _uv,
        indices: _idx,
      );
      canvas.drawVertices(verts, BlendMode.srcOver, _paint);
      verts.dispose();
      canvas.restore();
    }
  }
}

class _Reef {
  _Reef(this.x, this.y, this.side, this.scale, this.phase);
  final double x;
  final double y;
  final int side;
  final double scale;
  final double phase;
  double push = 0;
}

/// Distant sea giants swimming through the water column, chosen by depth zone,
/// plus an occasional huge shadow sweeping over the trench.
class FaunaSystem {
  FaunaSystem(this.images, int seed, double finishY) {
    final rng = math.Random(seed ^ 0xFA7A);
    var y = 500.0;
    while (y < finishY + 800) {
      final p = y / finishY;
      final pool = p < 0.38
          ? const ['bg_hammerhead_shark', 'bg_giant_oarfish', 'bg_sperm_whale']
          : p < 0.72
          ? const [
              'bg_sperm_whale_b',
              'bg_colossal_squid',
              'bg_giant_oarfish',
              'bg_hammerhead_shark',
            ]
          : const [
              'bg_abyssal_anglerfish',
              'bg_colossal_squid',
              'bg_giant_oarfish',
            ];
      final name = pool[rng.nextInt(pool.length)];
      final big = name.startsWith('bg_sperm') || name == 'bg_colossal_squid';
      final dir = rng.nextBool() ? 1.0 : -1.0;
      final depth = 0.18 + rng.nextDouble() * 0.22;
      _creatures.add(
        _Creature(
          name: name,
          layerY: y * depth,
          depth: depth,
          size: (big ? 300 : 170) * (0.75 + rng.nextDouble() * 0.5),
          dir: dir,
          speed:
              (big || name == 'bg_hammerhead_shark' ? 10 : 4) +
              rng.nextDouble() * 14,
          startX: dir > 0
              ? -260 - rng.nextDouble() * 200
              : 650 + rng.nextDouble() * 200,
          phase: rng.nextDouble() * 6.28,
        ),
      );
      y += 700 + rng.nextDouble() * 900;
    }
    // Foreground shadow passes (a whale gliding just above the trench).
    for (
      var s = 3200.0;
      s < finishY - 1500;
      s += 5200 + rng.nextDouble() * 2500
    ) {
      _shadows.add(_Shadow(s, rng.nextBool() ? 1.0 : -1.0, rng.nextDouble()));
    }
  }

  /// (painted facing: -1 left / +1 right / 0 vertical, rotation to level it).
  static const Map<String, (double, double)> _poses = {
    'bg_sperm_whale': (-1, 0.72),
    'bg_sperm_whale_b': (-1, 0.72),
    'bg_hammerhead_shark': (1, -0.72),
  };

  final Map<String, ui.Image> images;
  final List<_Creature> _creatures = [];
  final List<_Shadow> _shadows = [];
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;
  final Paint _shadowPaint = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Color(0xFF000000), BlendMode.srcIn);

  void renderBackground(
    Canvas canvas,
    double camY,
    double viewH,
    double clock,
    ZonePalette pal,
  ) {
    // Distance haze: tint every creature toward the water colour.
    _paint.colorFilter = ColorFilter.mode(
      Color.lerp(pal.fog, pal.waterBottom, 0.4)!.withValues(alpha: 0.55),
      BlendMode.srcATop,
    );
    for (final c in _creatures) {
      final sy = c.layerY - camY * c.depth;
      if (sy < -c.size || sy > viewH + c.size) continue;
      final img = images[c.name];
      if (img == null) continue;
      final x = c.startX + c.dir * c.speed * clock;
      final bob = math.sin(clock * 0.6 + c.phase) * 8;
      final w = c.size;
      final h = w * img.height / img.width;
      canvas.save();
      canvas.translate(x, sy + bob);
      final pose = _poses[c.name] ?? const (0.0, 0.0);
      // Mirror so the head leads the swim direction, then level the body.
      if (pose.$1 != 0 && pose.$1 != c.dir) canvas.scale(-1, 1);
      canvas.rotate(pose.$2 + math.sin(clock * 0.4 + c.phase) * 0.05);
      _paint.color = Color.fromRGBO(0, 0, 0, 0.42 + c.depth);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: w, height: h),
        _paint,
      );
      canvas.restore();
    }
  }

  /// Big soft shadow sweeping across the screen (called in world space).
  void renderShadows(Canvas canvas, double camY, double viewH, double clock) {
    final img = images['bg_sperm_whale'];
    if (img == null) return;
    for (final s in _shadows) {
      final local = camY + viewH * 0.5 - s.y;
      if (local < -900 || local > 900) continue;
      final t = (local + 900) / 1800; // 0 → 1 while the camera passes
      final x = s.dir > 0 ? -500 + t * 1400 : 890 - t * 1400;
      final alpha = math.sin(t * math.pi) * 0.32;
      canvas.save();
      canvas.translate(x, s.y + (t - 0.5) * 300);
      canvas.rotate(-0.25 * s.dir + 0.1 * s.tilt);
      if (s.dir > 0) canvas.scale(-1, 1);
      _shadowPaint.color = Color.fromRGBO(0, 0, 0, alpha);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Rect.fromCenter(center: Offset.zero, width: 900, height: 890),
        _shadowPaint,
      );
      canvas.restore();
    }
  }
}

class _Creature {
  _Creature({
    required this.name,
    required this.layerY,
    required this.depth,
    required this.size,
    required this.dir,
    required this.speed,
    required this.startX,
    required this.phase,
  });
  final String name;
  final double layerY;
  final double depth;
  final double size;
  final double dir;
  final double speed;
  final double startX;
  final double phase;
}

class _Shadow {
  _Shadow(this.y, this.dir, this.tilt);
  final double y;
  final double dir;
  final double tilt;
}
