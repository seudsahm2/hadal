part of 'descent_game.dart';

// Effects share the chase camera and the sim's coordinates. Only the short
// result label and peripheral Slipwarp streaks are in screen coordinates.
class _PowerFeedback {
  PowerUp? power;
  double born = -10;
  int priority = 0;
  TextPainter? label;
  final jetPoint = [0.0, 0.0, 0.0];
  final ports = <Shot, Offset>{};
  final blocks = <int, (double, double)>{};
}

extension _CombatWater on _Trench3D {
  void clearCombat() {
    _pierced.clear();
    _mfx.clear();
    _netUntil.clear();
    _markers.clear();
    _spins.clear();
    _feedback.blocks.clear();
    _feedback.ports.clear();
    _feedback.born = -10;
  }

  void cue(PowerUp p, String text, {int priority = 1}) {
    final f = _feedback;
    if (g._clock - f.born < .5 && priority < f.priority) return;
    f.label?.dispose();
    f
      ..born = g._clock
      ..priority = priority
      ..power = p
      ..label = (TextPainter(
        text: TextSpan(
          text: text,
          style: GoogleFonts.exo2(
            fontStyle: FontStyle.italic,
            fontSize: 15,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
            color: const Color(0xfff4ffff),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout());
  }

  void used(PowerUp p, int pilot) {
    final lock = g.sim.lockTarget(g.sim.racers[pilot], p);
    cue(p, switch (p) {
      PowerUp.apexTrident => 'TRIDENT',
      PowerUp.stingerSwarm => 'SWARM',
      PowerUp.helixNova => 'NOVA',
      PowerUp.forceAegis => 'SHIELD UP',
      PowerUp.slipwarpSurge => 'SLIPWARP',
      PowerUp.anchorVortex => 'TRAP SET',
      PowerUp.sonarDisruptor => lock == null ? 'NO LOCK' : 'SONAR',
      PowerUp.pulsenetHook => 'HOOK',
    });
  }

  void deflect(int victim, int attacker) {
    final r = g.sim.racers[victim];
    final last = _feedback.blocks[victim];
    if (last != null &&
        g._clock - last.$1 < PowerUpTuning.aegisShatterSeconds) {
      return;
    }
    final side = attacker < 0
        ? 0.0
        : ((g.sim.racers[attacker].x - r.x) / 110).clamp(-1.0, 1.0);
    _feedback.blocks[victim] = (g._clock, side);
  }

  void strike(PowerUp p, int victim) {
    final r = g.sim.racers[victim];
    if (p == PowerUp.stingerSwarm &&
        _mfx.any(
          (f) => f.follow == victim && f.p == p && g._clock - f.born < .075,
        )) {
      return;
    }
    spawnFx(
      p,
      PowerUpPart.blast,
      r.x,
      r.y,
      r.h,
      follow: victim,
      impact: true,
      life: p == PowerUp.stingerSwarm ? 0.38 : .52,
      r1: p == PowerUp.helixNova ? 100 : 70,
    );
  }

  Offset? _at(double x, double y, double h) =>
      cam.project(x, y, h) ? Offset(cam.px, cam.py) : null;
  bool _surging(Racer r) =>
      r.surgeTimer > 0 && r.surgeMul >= PowerUpTuning.slipMultiplier - 1e-6;

  // Soft coloured falloff, hard specular centre. No offscreen blur passes.
  void _flare(Canvas c, Offset o, double r, Color tint, double a) {
    if (r < .5 || a <= 0) return;
    c.drawCircle(
      o,
      r,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.radial(
          o,
          r,
          [
            const Color(0xffffffff).withValues(alpha: a),
            tint.withValues(alpha: .72 * a),
            tint.withValues(alpha: 0),
          ],
          const [0, .22, 1],
        ),
    );
  }

  void _lit(Canvas c, Path path, Color tint, double w, double a) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    c.drawPath(
      path,
      pen
        ..strokeWidth = w * 2.8
        ..color = tint.withValues(alpha: .19 * a),
    );
    c.drawPath(
      path,
      pen
        ..strokeWidth = w
        ..color = tint.withValues(alpha: a),
    );
    c.drawPath(
      path,
      pen
        ..strokeWidth = w * .34
        ..color = const Color(0xffffffff).withValues(alpha: a),
    );
  }

  // A volley is spawned at the nose on a single tick. Split its visual
  // exhaust ports across the wings. Ease the offsets to zero before contact.
  void launch(int pilot, PowerUp p) {
    final swarm = p == PowerUp.stingerSwarm;
    if (!swarm && p != PowerUp.apexTrident) return;
    final type = swarm
        ? WeaponType.bioluminescentSwarm
        : WeaponType.tridentBolt;
    var i = 0;
    for (final sh in g.sim.shots) {
      if (!sh.active ||
          sh.owner != pilot ||
          sh.type != type ||
          sh.age > RaceSim.dt + 1e-6) {
        continue;
      }
      final x = swarm ? (i - 2.5) * 22 : (i - 1) * 48.0;
      final h = swarm
          ? [4.0, 32.0, 50.0, 50.0, 32.0, 4.0][i % 6]
          : (i == 1 ? 43.0 : 20.0);
      _feedback.ports[sh] = Offset(x, h);
      i++;
    }
  }

  void _missile(Canvas c, Shot sh, PowerUp p, PowerUpPart part, double radius) {
    final tint = PowerUpFx.glow(p);
    final swarm = p == PowerUp.stingerSwarm;
    final hook = p == PowerUp.pulsenetHook;
    final port = swarm || sh.type == WeaponType.tridentBolt
        ? _feedback.ports[sh] ?? Offset.zero
        : Offset.zero;
    if (sh.type == WeaponType.tridentBolt) {
      _lance(c,sh,port);
      return;
    }
    final target = sh.target < 0 ? null : g.sim.racers[sh.target];
    final distance = target == null ? 900.0 : (target.y - sh.y);
    final decay = (1 - sh.age / .46).clamp(0.0, 1.0);
    final factor =
        (sh.hitMask != 0 ? 0.0 : decay) *
        ((distance - 72) / 240).clamp(0.0, 1.0);
    final travel = 1 + .65 * math.sin(math.pi * math.min(1.0, sh.age / .32));
    final head = port * (factor * travel);
    final o = _at(sh.x + head.dx, sh.y, sh.h + head.dy);
    if (o == null) return;
    final s = cam.ps;
    // Project the exhaust back through the water. Foam expands as it loses speed.
    final width = (s * (swarm ? 3.0 : 5.0)).clamp(1.4, 8.0);
    final trail = Path()..moveTo(o.dx, o.dy);
    final foam = Paint()..style = PaintingStyle.stroke;
    for (var i = 1; i <= 10 && !hook; i++) {
      final u = i / 10;
      final dt = math.min(sh.age, swarm ? 0.115 : .084) * u;
      final wake = _at(
        sh.x + head.dx - sh.vx * dt,
        sh.y - sh.vy * dt,
        sh.h + head.dy - sh.vh * dt - 18 * u * factor,
      );
      if (wake == null) break;
      trail.lineTo(wake.dx, wake.dy);
      final spread = width * (.5 + u) * 1.5;
      final spray =
          wake + Offset.fromDirection(i * 2.4 + sh.volley + sh.age * 9, spread);
      c.drawCircle(
        spray,
        spread * .42,
        foam
          ..strokeWidth = width * .34
          ..color = Color.fromRGBO(210, 247, 255, .56 * (1 - u)),
      );
    }
    if (!hook) {
      c.drawPath(
        trail,
        foam
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width * 1.6
          ..color = Color.fromRGBO(209, 246, 255, swarm ? 0.28 : .48),
      );
    }
    final (yaw, pitch) = PowerUpFx.aim(sh.vx, sh.vy, sh.vh);
    final size = hook
        ? 34.0
        : swarm
        ? 25.0
        : radius;
    final bank = port.dx * .008 * factor;
    _part(
      c,
      p,
      part,
      sh.x + head.dx,
      sh.y,
      sh.h + head.dy,
      size,
      yaw: yaw - bank,
      pitch: pitch + .24 * factor,
      roll: hook ? sh.age * 8 : bank,
      glow: .36,
    );
    _flare(c, o, width * 1.85, tint, .64);
  }

  // Pressure front and trailing cavitation, both at the actual blast radius.
  void _nova(Canvas c, Pulse p) {
    final fade = 1 - ((p.age - DescentTuning.novaGrow) / .25).clamp(0.0, 1.0);
    final tint = PowerUpFx.glow(PowerUp.helixNova);
    final r = p.radius;
    if (r < 1 || !cam.project(p.x, p.y, p.h)) return;
    final w = (cam.ps * 3).clamp(1.4, 6.0);
    final foam = Paint()..style = PaintingStyle.stroke;
    for (var k = 0; k < 3; k++) {
      final d = r * (1 - k * .09);
      final path = Path();
      var move = true;
      for (var i = 0; i <= 96; i++) {
        final a = i * math.pi / 48;
        final q = _at(
          p.x + d * math.cos(a),
          p.y + d * math.sin(a),
          p.h + math.sin(2 * a - p.age * 17) * k * 5,
        );
        if (q == null) {
          move = true;
          continue;
        }
        if (move) {
          path.moveTo(q.dx, q.dy);
          move = false;
        } else {
          path.lineTo(q.dx, q.dy);
        }
        if (k == 1 && i.isEven) {
          final b = hash01(i, 8);
          c.drawCircle(
            q - Offset(0, b * w * 9),
            (.3 + b) * w,
            foam
              ..strokeWidth = 1.2
              ..color = Color.fromRGBO(220, 255, 200, fade * .7),
          );
        }
      }
      c.drawPath(
        path,
        foam
          ..strokeWidth = w * (k == 0 ? 6 : 2)
          ..color = tint.withValues(alpha: fade * .14),
      );
      c.drawPath(
        path,
        foam
          ..strokeWidth = w
          ..color = (k == 0 ? const Color(0xffefffd5) : tint).withValues(
            alpha: fade * (1 - k * .32),
          ),
      );
    }
  }

  void _drawAnchor(Canvas c, AnchorTrap t) {
    final a = (t.age / .21).clamp(0.0, 1.0);
    final grow = Curves.easeOutCubic.transform(a);
    final alpha = ((PowerUpTuning.anchorSeconds - t.age) / .6).clamp(0.0, 1.0);
    final r = PowerUpTuning.anchorRadius * grow;
    if (r < 1 || !cam.project(t.x, t.y, t.h)) return;
    // Spin the funnel below the anchor head, with debris pulled down the throat.
    _part(
      c,
      PowerUp.anchorVortex,
      PowerUpPart.vortex,
      t.x,
      t.y,
      t.h - r * .34,
      r,
      yaw: t.age * 4,
      alpha: .65 * alpha,
      glow: .43 * alpha,
    );
    final flecks = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 32; i++) {
      final f = (t.age * 1.1 + hash01(i, 4)) % 1;
      final angle = i * 2.4 + t.age * 5 + f * 2;
      final d = r * (1 - f * .86);
      final o = _at(
        t.x + math.cos(angle) * d,
        t.y + math.sin(angle) * d,
        t.h + r * (.12 - f * .63),
      );
      if (o != null)
        c.drawLine(
          o,
          o + Offset.fromDirection(angle + 1.57, cam.ps * 8),
          flecks
            ..strokeWidth = (cam.ps * 2).clamp(1.0, 5.0)
            ..color = Color.fromRGBO(174, 255, 240, alpha * (1 - f)),
        );
    }
    _part(
      c,
      PowerUp.anchorVortex,
      PowerUpPart.device,
      t.x,
      t.y,
      t.h + 12,
      38,
      yaw: math.sin(t.age * 3) * .48,
      alpha: alpha,
      glow: .18 * alpha,
    );
  }

  void _jet(
    Canvas c,
    ShipModel model,
    int k,
    Offset origin,
    double s,
    double fade,
    double remaining,
  ) {
    final ex = model.exhausts;
    final point = _feedback.jetPoint;
    final energy = (remaining / .32).clamp(0.0, 1.0);
    final flick = .93 + .07 * math.sin(g._clock * 43 + k * 4);
    if (!model.projectModel(
      cam,
      ex[k * 3],
      ex[k * 3 + 1],
      ex[k * 3 + 2] - 9 * energy * flick,
      point,
    )) {
      return;
    }
    final delta = Offset(point[0], point[1]) - origin;
    if (delta.distance < 1) return;
    final tint = PowerUpFx.glow(PowerUp.slipwarpSurge);
    final a = energy * fade;
    final width = s * .98 * flick;
    c.save();
    c.translate(origin.dx, origin.dy);
    c.rotate(delta.direction);
    final len = delta.distance;
    for (final scale in [1.7, 1.0, .46]) {
      final w = width * scale;
      final l =
          len *
          (scale > 1
              ? 1.15
              : scale == 1
              ? 1
              : .76);
      final jet = Path()
        ..moveTo(0, -w * .65)
        ..quadraticBezierTo(.27 * l, -w * 1.45, l, 0)
        ..quadraticBezierTo(.27 * l, w * 1.45, 0, w * .65)
        ..close();
      c.drawPath(
        jet,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(l, 0),
            [
              const Color(
                0xffffffff,
              ).withValues(alpha: a * (scale > 1 ? 0.4 : 1)),
              (scale < 1 ? const Color(0xffffffff) : tint).withValues(
                alpha: a * (scale > 1 ? 0.24 : .93),
              ),
              const Color(0x001673ff),
            ],
            const [0, .4, 1],
          ),
      );
    }
    c.restore();
    _flare(c, origin, width * 2.6, tint, a * .8);
  }

  void _statuses(Canvas c, Racer r, double x, double y, double h, double fade) {
    final block = _feedback.blocks[r.index];
    final age = block == null ? 10.0 : g._clock - block.$1;
    final net = (_netUntil[r.index] ?? 0) - g._clock;
    if (!r.shielded &&
        age > .44 &&
        net <= 0 &&
        !r.disrupted &&
        r.anchoredTimer <= 0) {
      return;
    }
    final o = _at(x, y, h);
    if (o == null) return;
    final radius = cam.ps * 42 * g._hullScale;
    final time = g._clock;
    if (r.shielded) {
      // Deploy three convex armour plates behind the stern, leaving the upper view open.
      final deploy = Curves.easeOutBack.transform(
        ((PowerUpTuning.aegisSeconds - r.aegisTimer) / .31).clamp(0.0, 1.0),
      );
      final a = fade * (r.aegisTimer / .38).clamp(0.0, 1.0);
      final k = radius * (.3 + .7 * deploy);
      for (final side in [-1, 1, 0]) {
        c.save();
        c.translate(
          o.dx + side * k * .71,
          o.dy +
              k * (side == 0 ? .36 : .19) +
              k * .025 * math.sin(time * 4 + side),
        );
        c.rotate(side * .27);
        c.scale(k * (side == 0 ? .008 : .0062));
        c.drawImageRect(
          CombatMarks.image(PowerUp.forceAegis),
          const Rect.fromLTWH(0, 0, 160, 160),
          const Rect.fromLTRB(-80, -80, 80, 80),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Color.fromRGBO(255, 255, 255, a),
        );
        c.restore();
      }
    }
    if (age < .44) {
      final t = age / .44;
      final side = block!.$2;
      final center = o + Offset(side * .64, .40) * radius;
      final tint = PowerUpFx.glow(PowerUp.forceAegis);
      _flare(c, center, radius * .73, tint, fade * (1 - t) * (1 - t));
      final pieces = Path();
      for (var i = 0; i < 16; i++) {
        final a = math.pi * i / 8;
        final d =
            radius *
            (.8 + (.4 + hash01(i, 7)) * Curves.easeOutCubic.transform(t));
        final pt = o + Offset(math.cos(a), .8 * math.sin(a)) * d;
        c.save();
        c.translate(pt.dx, pt.dy);
        c.rotate(a + i * t);
        final w = radius * .15 * (1 - t);
        final shard = Path()
          ..moveTo(-w, -w)
          ..lineTo(w * .7, -w * .62)
          ..lineTo(w, w)
          ..lineTo(-w * .5, .5 * w)
          ..close();
        c.drawPath(
          shard,
          Paint()..color = tint.withValues(alpha: fade * .62 * (1 - t)),
        );
        c.drawPath(
          shard,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = Color.fromRGBO(255, 255, 221, fade * (1 - t)),
        );
        c.restore();
        pieces.moveTo(pt.dx, pt.dy);
        final inner = Offset.lerp(pt, o, .24 * (1 - t))!;
        pieces.lineTo(inner.dx, inner.dy);
      }
      _lit(c, pieces, tint, 2, fade * (1 - t));
    }
    if (r.disrupted) {
      final a = fade * (r.disruptTimer / .32).clamp(0.0, 1.0);
      final tint = PowerUpFx.glow(PowerUp.sonarDisruptor);
      final bolts = Path();
      for (var j = 0; j < 3; j++) {
        final angle = j * 2.094 + time * 4;
        for (var i = 0; i <= 10; i++) {
          final d = angle + i * .19;
          final f = .61 + .29 * hash01(j * 17 + i, (time * 13).floor());
          final pt = o + Offset(math.cos(d), .56 * math.sin(d)) * radius * f;
          if (i == 0) {
            bolts.moveTo(pt.dx, pt.dy);
          } else {
            bolts.lineTo(pt.dx, pt.dy);
          }
        }
      }
      _lit(c, bolts, tint, (radius * .036).clamp(1.4, 4.0), a);
    }
    if (net > 0) {
      final a = fade * (net / .22).clamp(0.0, 1.0);
      // Claws close from both sides at the thrusters.
      for (final side in [-1, 1]) {
        final dx = side * (26 + 24 * math.max(0.0, net - .8)) * g._hullScale;
        _part(
          c,
          PowerUp.pulsenetHook,
          PowerUpPart.claw,
          x + dx,
          y - 24,
          h,
          27 * g._hullScale,
          yaw: -side * 1.23,
          roll: time * 2,
          alpha: a,
          glow: .44 * a,
        );
      }
      _lit(
        c,
        Path()
          ..moveTo(o.dx - radius * .56, o.dy)
          ..quadraticBezierTo(
            o.dx,
            o.dy + radius * .57,
            o.dx + radius * .56,
            o.dy,
          ),
        PowerUpFx.glow(PowerUp.pulsenetHook),
        3,
        a,
      );
    }
    if (r.anchoredTimer > 0) {
      final tint = PowerUpFx.glow(PowerUp.anchorVortex);
      for (final sign in [-1, 1]) {
        final point = o + Offset(sign * .72, .15) * radius;
        final end = point + Offset(sign * .41, .65) * radius;
        _lit(
          c,
          Path()
            ..moveTo(point.dx, point.dy)
            ..lineTo(end.dx, end.dy),
          tint,
          3,
          fade,
        );
      }
    }
  }

  void _burst(Canvas c, _ModelFx f, double x, double y, double h, double t) {
    final o = _at(x, y, h);
    if (o == null) return;
    final tint = PowerUpFx.glow(f.p);
    final r = (cam.ps * g._hullScale * f.r1).clamp(
      23.0,
      math.max(23.0, cam.hgt * .37),
    );
    final d = Curves.easeOutCubic.transform(t);
    final a = 1 - t;
    // Flash, incandescent fragments, then separate rising pockets of air.
    final fire = f.p == PowerUp.stingerSwarm;
    if (fire)
      _part(
        c,
        f.p,
        PowerUpPart.blast,
        x,
        y,
        h,
        12 + d * 44,
        roll: t * 4,
        alpha: a * .52,
        glow: a * .38,
      );
    final paint = Paint();
    for (var i = 0; i < 24; i++) {
      final b = hash01(i, 14);
      final v = Offset.fromDirection(i * 2.4 + f.born, r * (.3 + b * .75));
      final pt = o + v * d - Offset(0, r * t * t * b * .8);
      final size = (1 + b) * r * .057 * a;
      if (i % 3 == 0) {
        _flare(c, pt, size * 2.7, tint, a);
      } else if (i.isOdd) {
        c.drawCircle(
          pt,
          size,
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..color = Color.fromRGBO(208, 250, 255, a * .8),
        );
      } else {
        c.drawLine(
          pt,
          pt - v * (.115 * a),
          paint
            ..strokeWidth = size * .45
            ..color = tint.withValues(alpha: a),
        );
      }
    }
  }

  void _sonar(Canvas c, int from, int to, double t) {
    final tint = PowerUpFx.glow(PowerUp.sonarDisruptor);
    for (var i = 0; i < 3; i++) {
      final f = t * 1.55 - i * .275;
      if (f < 0 || f > 1) continue;
      final o = _at(
        ui.lerpDouble(_rx(from), _rx(to), f)!,
        ui.lerpDouble(_ry(from) + 55, _ry(to), f)!,
        ui.lerpDouble(_rh(from), _rh(to), f)!,
      );
      if (o == null) continue;
      final r = (20 + f * 52) * cam.ps;
      final ring = Rect.fromCenter(center: o, width: r * 2, height: r * 1.57);
      c.drawOval(
        ring,
        Paint()
          ..shader = ui.Gradient.radial(
            o,
            r,
            [
              tint.withValues(alpha: 0),
              tint.withValues(alpha: .12),
              tint.withValues(alpha: .53),
            ],
            const [0, .72, 1],
          ),
      );
      c.drawOval(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..color = const Color(0xfff8bfff),
      );
    }
  }

  void _tether(
    Canvas c,
    double ax,
    double ay,
    double ah,
    double bx,
    double by,
    double bh,
  ) {
    final dx = bx - ax, dy = by - ay, dh = bh - ah;
    final len = math.sqrt(dx * dx + dy * dy + dh * dh);
    final braid = PowerUpFx.model(PowerUp.pulsenetHook, PowerUpPart.tether);
    if (braid != null && len > 12) {
      final (yaw, pitch) = PowerUpFx.aim(dx, dy, dh);
      _part(
        c,
        PowerUp.pulsenetHook,
        PowerUpPart.tether,
        (ax + bx) / 2,
        (ay + by) / 2,
        (ah + bh) / 2,
        braid.radius * 8,
        yaw: yaw,
        pitch: pitch,
        stretchZ: len / 8,
        roll: g._clock * 6,
        glow: .44,
      );
    }
    final tint = PowerUpFx.glow(PowerUp.pulsenetHook);
    final line = Path();
    var start = true;
    for (var i = 0; i <= 16; i++) {
      final f = i / 16;
      final o = _at(ax + (bx - ax) * f, ay + (by - ay) * f, ah + (bh - ah) * f);
      if (o == null) {
        start = true;
        continue;
      }
      if (start) {
        line.moveTo(o.dx, o.dy);
        start = false;
      } else {
        line.lineTo(o.dx, o.dy);
      }
      if ((i + (g._clock * 28).floor()) % 5 == 0) _flare(c, o, 10, tint, .94);
    }
    _lit(c, line, tint, (cam.hgt * .008).clamp(2.6, 6.0), .95);
  }

  // One warning for the most imminent guided volley. Keep the middle clear
  // and only show a threat while the shot is still closing on this pilot.
  void _incoming(Canvas c, Racer me, double w, double h) {
    if (me.cloakTimer > 0 || me.aegisShatter > 0) return;
    Shot? nearest;
    var eta = .82;
    for (final s in g.sim.shots) {
      if (!s.active ||
          !s.homing ||
          s.target != me.index ||
          s.owner == me.index) {
        continue;
      }
      final gap = me.y - s.y, closing = s.vy - me.vy;
      if (gap <= 0 || closing <= 0) continue;
      final seconds = gap / closing;
      if (seconds < eta && seconds < s.life - s.age) {
        eta = seconds;
        nearest = s;
      }
    }
    if (nearest == null) return;
    final direction = ((nearest.x - me.x) / 140).clamp(-1.0, 1.0);
    final tint = me.shielded
        ? PowerUpFx.glow(PowerUp.forceAegis)
        : const Color(0xffff5140);
    final size = (h * .035).clamp(10.0, 22.0);
    c.save();
    c.translate(w * .5 + direction * w * .16, h * .811);
    c.rotate(-direction * .7);
    final chevrons = Path();
    for (final dy in [0.0, .6]) {
      chevrons.moveTo(-size, size * dy);
      chevrons.lineTo(0, size * (dy + .45));
      chevrons.lineTo(size, size * dy);
    }
    c.drawPath(
      chevrons,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0xb9001727),
    );
    _lit(c, chevrons, tint, 3.4, .72 + .28 * math.sin(g._clock * 22));
    c.restore();
  }

  void combatOverlay(Canvas c) {
    final me = g.sim.viewPilot;
    if (me == null || me.finished || g.sim.phase != RacePhase.racing) return;
    final w = g.size.x, h = g.size.y;
    if (_surging(me)) {
      final tint = PowerUpFx.glow(PowerUp.slipwarpSurge);
      final strength = (me.surgeTimer / .38).clamp(0.0, 1.0);
      final lines = Path();
      final origin = Offset(w * .5, h * .49);
      for (var i = 0; i < 34; i++) {
        final t = (g._clock * (1.65 + hash01(i, 1)) + hash01(i, 3)) % 1;
        final axis = Offset(
          (i.isEven ? -1 : 1) * w * .56,
          h * (hash01(i, 6) - .5) * 1.64,
        );
        final a = origin + axis * (.42 + t * .68);
        final b = a + axis * (.03 + .15 * t);
        lines.moveTo(a.dx, a.dy);
        lines.lineTo(b.dx, b.dy);
      }
      _lit(c, lines, tint, h * .003, .47 * strength);
    }
    _incoming(c, me, w, h);
    final feedback = _feedback;
    final age = g._clock - feedback.born;
    if (age >= .94 || feedback.label == null) return;
    final text = feedback.label!;
    final power = feedback.power!;
    final tint = PowerUpFx.glow(power);
    final a = ((.94 - age) / .19).clamp(0.0, 1.0);
    final pop = Curves.easeOutBack.transform((age / .17).clamp(0.0, 1.0));
    c.save();
    c.translate(w * .5, h * .92 + (1 - pop) * 9);
    final s = (h / 440).clamp(.82, 1.35) * (.88 + .12 * pop);
    c.scale(s);
    final box = Rect.fromCenter(
      center: Offset.zero,
      width: text.width + 54,
      height: 32,
    );
    final pill = RRect.fromRectAndRadius(box, const Radius.circular(16));
    c.drawRRect(pill, Paint()..color = Color.fromRGBO(2, 17, 31, .88 * a));
    c.drawRRect(
      pill,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = tint.withValues(alpha: a * .94),
    );
    c.drawImageRect(
      CombatMarks.image(power),
      const Rect.fromLTWH(0, 0, 160, 160),
      Rect.fromLTWH(box.left + 5, -13, 26, 26),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, a),
    );
    if (a < 1) {
      c.saveLayer(box, Paint()..color = Color.fromRGBO(255, 255, 255, a));
    }
    text.paint(c, Offset(box.left + 36, -text.height * .5));
    if (a < 1) c.restore();
    c.restore();
  }
}
