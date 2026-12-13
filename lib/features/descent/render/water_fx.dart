part of 'descent_game.dart';

/// Pooled bubbles in track space: buoyant, wobbling, drawn in one
/// `drawRawAtlas` call with a baked sprite.
class _Bubbles {
  _Bubbles() : sprite = _bake() {
    final w = sprite.width.toDouble();
    for (var i = 0; i < cap; i++) {
      _rects[i * 4 + 2] = w;
      _rects[i * 4 + 3] = w;
    }
  }

  static const int cap = 900;
  final ui.Image sprite;
  final Float32List _x = Float32List(cap), _y = Float32List(cap), _h = Float32List(cap);
  final Float32List _vx = Float32List(cap), _vy = Float32List(cap), _vh = Float32List(cap);
  final Float32List _size = Float32List(cap), _life = Float32List(cap), _max = Float32List(cap), _ph = Float32List(cap);
  final Float32List _xf = Float32List(cap * 4), _rects = Float32List(cap * 4);
  final Int32List _col = Int32List(cap);
  int _cursor = 0;
  final math.Random _rnd = math.Random(11);
  final Paint _paint = Paint()
    ..filterQuality = FilterQuality.low
    ..blendMode = BlendMode.srcOver;

  static ui.Image _bake() {
    const s = 32.0;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    const o = Offset(s / 2, s / 2);
    c.drawCircle(o, s * 0.42, Paint()..color = const Color(0x2ECFF6FF));
    c.drawCircle(
      o,
      s * 0.42,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = const Color(0xD0EFFCFF),
    );
    c.drawCircle(const Offset(s * 0.36, s * 0.34), s * 0.1, Paint()..color = const Color(0xF0FFFFFF));
    return rec.endRecording().toImageSync(s.toInt(), s.toInt());
  }

  double rand() => _rnd.nextDouble();

  void spawn(double x, double y, double h, {double vx = 0, double vy = 0, double vh = 40, double size = 4, double life = 1.6}) {
    final i = _cursor;
    _cursor = (_cursor + 1) % cap;
    _x[i] = x;
    _y[i] = y;
    _h[i] = h;
    _vx[i] = vx;
    _vy[i] = vy;
    _vh[i] = vh;
    _size[i] = size;
    _life[i] = life;
    _max[i] = life;
    _ph[i] = _rnd.nextDouble() * 6.28;
  }

  void burst(double x, double y, double h, int n, {double speed = 120, double size = 4}) {
    for (var k = 0; k < n; k++) {
      final a = _rnd.nextDouble() * math.pi * 2;
      final b = _rnd.nextDouble() * math.pi - math.pi / 2;
      spawn(
        x,
        y,
        h,
        vx: math.cos(a) * math.cos(b) * speed,
        vy: math.sin(a) * math.cos(b) * speed,
        vh: math.sin(b) * speed + 50,
        size: size * (0.5 + _rnd.nextDouble()),
        life: 1.0 + _rnd.nextDouble() * 1.2,
      );
    }
  }

  void clear() => _life.fillRange(0, cap, 0);

  void update(double dt, double clock) {
    final dragH = 1 - math.min(1.0, 1.4 * dt);
    final drag = 1 - math.min(1.0, 2.6 * dt);
    for (var i = 0; i < cap; i++) {
      if (_life[i] <= 0) continue;
      _life[i] -= dt;
      _vh[i] = (_vh[i] + 90 * dt) * dragH; // buoyancy vs. drag
      _vx[i] *= drag;
      _vy[i] *= drag;
      final wob = math.sin(clock * 7 + _ph[i]) * 14;
      _x[i] += (_vx[i] + wob) * dt;
      _y[i] += _vy[i] * dt;
      _h[i] += _vh[i] * dt;
      _size[i] += dt * 0.8; // bubbles swell as they rise
    }
  }

  void render(Canvas canvas, TrackProjector cam) {
    var n = 0;
    final half = sprite.width / 2;
    for (var i = 0; i < cap; i++) {
      final life = _life[i];
      if (life <= 0) continue;
      if (!cam.project(_x[i], _y[i], _h[i])) continue;
      final dz = cam.dz;
      if (dz > Cam3D.drawDist * 0.7) continue;
      if (dz < 90) continue; // never balloon over the lens
      final sc = math.min(_size[i] * cam.ps, 9.0) / half;
      if (sc < 0.04) continue;
      final o = n * 4;
      _xf[o] = sc;
      _xf[o + 1] = 0;
      _xf[o + 2] = cam.px - half * sc;
      _xf[o + 3] = cam.py - half * sc;
      final fadeIn = ((_max[i] - life) / 0.15).clamp(0.0, 1.0);
      final fadeOut = (life / 0.5).clamp(0.0, 1.0);
      final near = ((dz - 90) / 160).clamp(0.0, 1.0);
      final a = (fadeIn * fadeOut * near * (1 - dz / (Cam3D.drawDist * 0.7)) * 255).round().clamp(0, 255);
      _col[n] = (a << 24) | 0xFFFFFF;
      n++;
    }
    if (n == 0) return;
    canvas.drawRawAtlas(
      sprite,
      Float32List.sublistView(_xf, 0, n * 4),
      Float32List.sublistView(_rects, 0, n * 4),
      Int32List.sublistView(_col, 0, n),
      BlendMode.modulate,
      null,
      _paint,
    );
  }
}

/// A school of small fish orbiting a drifting centre; scatters from jets.
class _FishSchool {
  _FishSchool(this.y, this.x, this.h, this.seed);
  final double y;
  final double x;
  final double h;
  final int seed;
  double scatter = 0;
}
