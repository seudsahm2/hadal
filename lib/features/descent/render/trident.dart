part of 'descent_game.dart';

extension _Trident on _Trench3D {
  static const _ice = Color(0xff44eeff);
  static const _arc = Color(0xff168cff);
  static const _ember = Color(0xffffb340);

  void _lance(Canvas c, Shot sh, Offset port) {
    // The volley spends its lock once. Only the piercing spear continues.
    if (sh.target >= 0 && (sh.hitMask & (1 << sh.target)) != 0) return;
    final gap = sh.target < 0 ? 900.0 : g.sim.racers[sh.target].y - sh.y;
    final speed = sh.vy - g.sim.racers[sh.owner].vy;
    final trail = <Offset>[];
    var width = 0.0;
    // Reconstruct the opening fan in the moving launcher's frame.
    for (var j = 0; j <= 12; j++) {
      final dt = math.min(sh.hitMask == 0 ? .32 : .08, sh.age) * j / 12;
      final age = sh.age - dt;
      final fan = sh.hitMask != 0
          ? 0.0
          : (1 - age / .58).clamp(0.0, 1.0) *
                ((gap + speed * dt - 50) / 265).clamp(0.0, 1.0) *
                (1 + .86 * math.sin(math.pi * math.min(1.0, age / .34)));
      final root = sh.hitMask == 0
          ? math.pow(dt / math.max(.001, sh.age), 2).toDouble()
          : 0.0;
      final o = _at(
        (sh.x - sh.vx * dt) * (1 - root) + _rx(sh.owner) * root + port.dx * fan,
        sh.y - speed * dt,
        (sh.h - sh.vh * dt) * (1 - root) + _rh(sh.owner) * root + port.dy * fan,
      );
      if (o == null) break;
      if (j == 0) width = (cam.ps * 4.2).clamp(1.6, 7.5);
      trail.add(o);
    }
    if (trail.length < 2) return;
    final tip = trail.first;
    final paint = Paint()..blendMode = BlendMode.plus;
    if ((tip - trail.last).distance > 1) {
      for (final size in [2.6, 1.0, .32]) {
        final left = <Offset>[], right = <Offset>[];
        for (var j = 0; j < trail.length; j++) {
          final delta =
              trail[math.max(0, j - 1)] -
              trail[math.min(trail.length - 1, j + 1)];
          final n = Offset.fromDirection(
            delta.direction + math.pi / 2,
            width * (1 - j / trail.length),
          );
          left.add(trail[j] + n * size);
          right.add(trail[j] - n * size);
          if (size == 1 && j.isOdd) {
            final seed = j + port.dx.toInt().abs();
            c.drawCircle(
              trail[j] + n * (hash01(seed, 3) * 8 - 4),
              width * .23,
              Paint()..color = const Color(0xbbeaffff),
            );
          }
        }
        paint.shader = ui.Gradient.linear(
          trail.last,
          tip,
          [
            const Color(0x001452ff),
            size > 1
                ? const Color(0x401769ff)
                : size == 1
                ? const Color(0xb315beff)
                : const Color(0xffffffff),
            size > 1 ? const Color(0x8034dfff) : const Color(0xffffffff),
          ],
          const [0, .62, 1],
        );
        c.drawPath(
          Path()..addPolygon([...left, ...right.reversed], true),
          paint,
        );
      }
    }
    final dir = (tip - trail[1]).direction;
    final forward = Offset.fromDirection(dir, width);
    final wing = Offset(-forward.dy, forward.dx);
    _flare(c, tip, width * 5, _arc, .48);
    paint
      ..shader = null
      ..blendMode = BlendMode.srcOver;
    void blade(double length, double span, Color color) {
      c.drawPath(
        Path()..addPolygon([
          tip + forward * length,
          tip - forward * 2 + wing * span,
          tip - forward,
          tip - forward * 2 - wing * span,
        ], true),
        paint..color = color,
      );
    }

    blade(4, 1.55, _ember);
    blade(3.5, .8, const Color(0xffffffff));
    _flare(c, tip + forward * 2, width * 2, _ember, .7);
  }

  void tridentHit(int i, double x) {
    _pierced[i] = (g._clock, x < g.sim.racers[i].x ? -1.0 : 1.0);
  }

  double _tridentKick(int i) {
    final hit = _pierced[i];
    if (hit == null) return 0;
    final t = g._clock - hit.$1;
    if (t > .76) {
      _pierced.remove(i);
      return 0;
    }
    return hit.$2 * .7 * math.sin(t * 22) * math.exp(-5 * t);
  }

  void _fracture(Canvas c, int i, double x, double y, double h, double fade) {
    final hit = _pierced[i]!;
    final t = g._clock - hit.$1;
    final center = _at(x, y, h);
    if (center == null || fade <= 0) return;
    final r = (cam.ps * 42 * g._hullScale).clamp(14.0, cam.hgt * .19);
    final o = center + Offset(hit.$2 * r * .18, 0);
    final flash = math.max(0.0, 1 - t / .22) * fade;
    if (flash > 0) {
      _flare(c, o, r * 1.8, _arc, flash);
      _flare(c, o, r * .85, _ember, flash);
      final span = r * (2.5 - flash);
      _lit(
        c,
        Path()
          ..moveTo(o.dx - span, o.dy)
          ..lineTo(o.dx + span, o.dy),
        _ice,
        r * .034,
        flash,
      );
    }
    final life = (1 - t / .76) * fade;
    final paint = Paint()..blendMode = BlendMode.plus;
    // Hot splinters decelerate quickly underwater. Cooler fragments float up.
    for (var k = 0; k < 28; k++) {
      final a = k * 2.4 + i;
      final v = Offset(math.cos(a), math.sin(a) * .72);
      final f = hash01(k, 13);
      final d = r * (.2 + (.6 + f * 1.8) * (1 - math.exp(-6 * t)));
      final p = o + v * d - Offset(0, t * t * r * (1 + f));
      final n = Offset(-v.dy, v.dx) * r * (.012 + .034 * f) * life;
      final tail = p - v * (r * (.07 + f * .52) * life);
      final tint = k % 3 == 0 ? _ice : _ember;
      c.drawPath(
        Path()..addPolygon([p, tail + n, tail - n], true),
        paint..color = tint.withValues(alpha: life),
      );
      c.drawCircle(
        p,
        n.distance * .8,
        paint..color = const Color(0xffffffff).withValues(alpha: life),
      );
    }
    final arcs = Path();
    for (var k = 0; k < 5; k++) {
      final a = k * 1.257 + .32;
      final v = Offset(math.cos(a), math.sin(a) * .55);
      final n = Offset(-v.dy, v.dx);
      arcs.moveTo(o.dx, o.dy);
      for (var j = 1; j <= 6; j++) {
        final f = hash01(k * 9 + j, (t * 24).floor()) - .5;
        final p = o + (v * (j * .16) + n * (f * .33)) * r;
        arcs.lineTo(p.dx, p.dy);
        if (j == 3) {
          final q = p + (v * .2 - n * (f * .68)) * r;
          arcs
            ..lineTo(q.dx, q.dy)
            ..moveTo(p.dx, p.dy);
        }
      }
    }
    _lit(c, arcs, _arc, (r * .027).clamp(1.0, 4.0), life);
    _flare(c, o, r * .46, _ice, life * .52);
  }
}
