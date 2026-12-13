import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:hadal/features/descent/render/ship_model.dart' show TrackProjector;

/// Fixed-pool additive particles drawn in ONE `drawRawAtlas` call,
/// plus expanding shockwave rings. No allocation after construction.
class FxSystem {
  FxSystem(this.glow, {this.capacity = 520})
    : _x = Float32List(capacity),
      _y = Float32List(capacity),
      _h = Float32List(capacity),
      _vx = Float32List(capacity),
      _vy = Float32List(capacity),
      _life = Float32List(capacity),
      _max = Float32List(capacity),
      _size = Float32List(capacity),
      _drag = Float32List(capacity),
      _color = Int32List(capacity),
      _transforms = Float32List(capacity * 4),
      _rects = Float32List(capacity * 4),
      _colors = Int32List(capacity) {
    final w = glow.width.toDouble();
    final h = glow.height.toDouble();
    for (var i = 0; i < capacity; i++) {
      _rects[i * 4] = 0;
      _rects[i * 4 + 1] = 0;
      _rects[i * 4 + 2] = w;
      _rects[i * 4 + 3] = h;
    }
    _glowHalf = w / 2;
  }

  final ui.Image glow;
  final int capacity;
  final Float32List _x, _y, _h, _vx, _vy, _life, _max, _size, _drag;
  final Int32List _color;
  final Float32List _transforms;
  final Float32List _rects;
  final Int32List _colors;
  late final double _glowHalf;
  int _cursor = 0;
  final math.Random _rand = math.Random(7);

  final Paint _paint = Paint()
    ..blendMode = BlendMode.plus
    ..filterQuality = FilterQuality.low;

  /// Altitude new particles / rings spawn at (set by the caller per event).
  double emitH = 60;

  // Rings
  static const int _ringCap = 24;
  final Float32List _rx = Float32List(_ringCap);
  final Float32List _rh = Float32List(_ringCap);
  final Float32List _ry = Float32List(_ringCap);
  final Float32List _rr = Float32List(_ringCap);
  final Float32List _rlife = Float32List(_ringCap);
  final Float32List _rmax = Float32List(_ringCap);
  final Float32List _rgrow = Float32List(_ringCap);
  final Int32List _rcolor = Int32List(_ringCap);
  int _rcursor = 0;
  final Paint _ringPaint = Paint()
    ..style = PaintingStyle.stroke
    ..blendMode = BlendMode.plus;

  void emit(
    double x,
    double y, {
    required int count,
    required Color color,
    double speed = 160,
    double spread = math.pi * 2,
    double angle = 0,
    double life = 0.6,
    double size = 6,
    double drag = 2.5,
    double vx = 0,
    double vy = 0,
  }) {
    for (var n = 0; n < count; n++) {
      final i = _cursor;
      _cursor = (_cursor + 1) % capacity;
      final a = angle + (_rand.nextDouble() - 0.5) * spread;
      final s = speed * (0.35 + _rand.nextDouble() * 0.65);
      _x[i] = x;
      _h[i] = emitH;
      _y[i] = y;
      _vx[i] = math.cos(a) * s + vx;
      _vy[i] = math.sin(a) * s + vy;
      _max[i] = life * (0.6 + _rand.nextDouble() * 0.4);
      _life[i] = _max[i];
      _size[i] = size * (0.6 + _rand.nextDouble() * 0.6);
      _drag[i] = drag;
      _color[i] = color.toARGB32();
    }
  }

  void ring(
    double x,
    double y,
    Color color, {
    double grow = 260,
    double life = 0.45,
  }) {
    final i = _rcursor;
    _rcursor = (_rcursor + 1) % _ringCap;
    _rx[i] = x;
    _rh[i] = emitH;
    _ry[i] = y;
    _rr[i] = 4;
    _rgrow[i] = grow;
    _rlife[i] = life;
    _rmax[i] = life;
    _rcolor[i] = color.toARGB32();
  }

  void update(double dt) {
    for (var i = 0; i < capacity; i++) {
      if (_life[i] <= 0) continue;
      _life[i] -= dt;
      final d = 1 - _drag[i] * dt;
      _vx[i] *= d;
      _vy[i] *= d;
      _x[i] += _vx[i] * dt;
      _y[i] += _vy[i] * dt;
    }
    for (var i = 0; i < _ringCap; i++) {
      if (_rlife[i] <= 0) continue;
      _rlife[i] -= dt;
      _rr[i] += _rgrow[i] * dt;
      _rgrow[i] *= 1 - 2.5 * dt;
    }
  }

  void clear() {
    for (var i = 0; i < capacity; i++) {
      _life[i] = 0;
    }
    for (var i = 0; i < _ringCap; i++) {
      _rlife[i] = 0;
    }
  }

  /// World-space render; the caller has already applied the camera transform.
  void render(Canvas canvas) {
    var n = 0;
    for (var i = 0; i < capacity; i++) {
      final life = _life[i];
      if (life <= 0) continue;
      final t = life / _max[i];
      final scale = _size[i] * (0.4 + 0.6 * t) / _glowHalf;
      final o = n * 4;
      _transforms[o] = scale;
      _transforms[o + 1] = 0;
      _transforms[o + 2] = _x[i] - _glowHalf * scale;
      _transforms[o + 3] = _y[i] - _glowHalf * scale;
      final c = _color[i];
      final a = ((c >>> 24) * t).round().clamp(0, 255);
      _colors[n] = (a << 24) | (c & 0x00FFFFFF);
      n++;
    }
    if (n > 0) {
      canvas.drawRawAtlas(
        glow,
        Float32List.sublistView(_transforms, 0, n * 4),
        Float32List.sublistView(_rects, 0, n * 4),
        Int32List.sublistView(_colors, 0, n),
        BlendMode.modulate,
        null,
        _paint,
      );
    }
    for (var i = 0; i < _ringCap; i++) {
      final life = _rlife[i];
      if (life <= 0) continue;
      final t = life / _rmax[i];
      final c = _rcolor[i];
      _ringPaint
        ..strokeWidth = 1 + 5 * t
        ..color = Color((((c >>> 24) * t).round() << 24) | (c & 0x00FFFFFF));
      canvas.drawCircle(Offset(_rx[i], _ry[i]), _rr[i], _ringPaint);
    }
  }

  /// Perspective render for the 3D chase camera (particles float at h = 18).
  void renderProjected(Canvas canvas, TrackProjector cam) {
    var n = 0;
    for (var i = 0; i < capacity; i++) {
      final life = _life[i];
      if (life <= 0) continue;
      if (!cam.project(_x[i], _y[i], _h[i])) continue;
      final ps = cam.ps;
      final sx = cam.px;
      final sy = cam.py;
      final t = life / _max[i];
      final scale = _size[i] * ps * 1.3 * (0.4 + 0.6 * t) / _glowHalf;
      if (scale < 0.02) continue;
      final o = n * 4;
      _transforms[o] = scale;
      _transforms[o + 1] = 0;
      _transforms[o + 2] = sx - _glowHalf * scale;
      _transforms[o + 3] = sy - _glowHalf * scale;
      final c = _color[i];
      final a = ((c >>> 24) * t).round().clamp(0, 255);
      _colors[n] = (a << 24) | (c & 0x00FFFFFF);
      n++;
    }
    if (n > 0) {
      canvas.drawRawAtlas(
        glow,
        Float32List.sublistView(_transforms, 0, n * 4),
        Float32List.sublistView(_rects, 0, n * 4),
        Int32List.sublistView(_colors, 0, n),
        BlendMode.modulate,
        null,
        _paint,
      );
    }
    for (var i = 0; i < _ringCap; i++) {
      final life = _rlife[i];
      if (life <= 0) continue;
      if (!cam.project(_rx[i], _ry[i], _rh[i])) continue;
      final ps = cam.ps;
      final t = life / _rmax[i];
      final c = _rcolor[i];
      _ringPaint
        ..strokeWidth = (1 + 6 * t) * ps.clamp(0.3, 3.0)
        ..color = Color((((c >>> 24) * t).round() << 24) | (c & 0x00FFFFFF));
      final r = _rr[i] * ps;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cam.px, cam.py), width: r * 2, height: r * 1.3),
        _ringPaint,
      );
    }
  }

}
