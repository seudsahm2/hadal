import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import '../sim/race_entities.dart';
import '../sim/ship_spec.dart';
import 'powerup_fx.dart';
import 'pickup_relic.dart';

/// A single front-facing insignia per actual action. Rasterize once so even
/// a bank of pickups takes one textured quad per symbol on the phone.
class CombatMarks {
  static final _images = <Enum, ui.Image>{};
  static ui.Image image(Enum action) {
    if(action is PowerUp && action!=PowerUp.slipwarpSurge){
      final relic=PickupRelic.icon(action);
      if(relic!=null)return relic;
    }
    return _images.putIfAbsent(action, () {
      final recorder = ui.PictureRecorder();
      final cv = Canvas(recorder)
        ..translate(80, 80)
        ..scale(1.5);
      _Engraving(
        cv,
        action is PowerUp ? PowerUpFx.glow(action) : const Color(0xff59efce),
      ).draw(action);
      final picture = recorder.endRecording();
      final result = picture.toImageSync(160, 160);
      picture.dispose();
      return result;
    });
  }
}

class _Engraving {
  _Engraving(this.cv, this.tint);
  final Canvas cv;
  final Color tint;
  static const ink = Color(0xff031424), white = Color(0xfff3ffff);
  final p = Paint()
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Path poly(List<double> xy) {
    final q = Path()..moveTo(xy[0], xy[1]);
    for (var i = 2; i < xy.length; i += 2) {
      q.lineTo(xy[i], xy[i + 1]);
    }
    return q..close();
  }

  void stroke(Path q, Color color, double w) {
    cv.drawPath(
      q,
      p
        ..shader = null
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w,
    );
  }

  void line(Path q, [double width = 6]) {
    stroke(q, ink, width + 5);
    stroke(q, tint, width);
    stroke(q, white, width * .38);
  }

  void plate(Path q) {
    final b = q.getBounds();
    // A dark extrusion and two specular cuts survive the 34 px HUD size.
    final edge = q.shift(const Offset(0, 3));
    stroke(edge, ink, 9);
    stroke(edge, Color.lerp(tint, ink, .6)!, 5);
    stroke(q, ink, 7);
    cv.drawPath(
      q,
      p
        ..style = PaintingStyle.fill
        ..color = white
        ..shader = ui.Gradient.linear(
          b.topLeft,
          b.bottomCenter,
          [white, tint, Color.lerp(tint, ink, .54)!, tint, white],
          const [0, .44, .48, .89, 1],
        ),
    );
    stroke(q, white, 2.4);
    cv.save();
    cv.clipPath(q);
    cv.drawPath(
      poly([
        b.left,
        b.top,
        b.center.dx,
        b.top,
        b.left + b.width * .26,
        b.bottom,
        b.left,
        b.bottom,
      ]),
      p
        ..style = PaintingStyle.fill
        ..color = const Color(0x52ffffff),
    );
    cv.restore();
  }

  void dot(double x, double y, double r) {
    final o = Offset(x, y);
    cv.drawCircle(
      o,
      r + 2,
      p
        ..shader = null
        ..style = PaintingStyle.fill
        ..color = ink,
    );
    cv.drawCircle(o, r, p..color = tint);
    cv.drawCircle(o, r * .54, p..color = white);
  }

  void rocket(double x, double y, double rot, double scale) {
    cv.save();
    cv.translate(x, y);
    cv.rotate(rot);
    cv.scale(scale);
    plate(
      poly([
        0,
        -43,
        10,
        -24,
        10,
        5,
        18,
        23,
        8,
        20,
        0,
        25,
        -8,
        20,
        -18,
        23,
        -10,
        5,
        -10,
        -24,
      ]),
    );
    line(
      Path()
        ..moveTo(0, 28)
        ..lineTo(0, 42),
      7,
    );
    stroke(
      Path()
        ..moveTo(-8, -11)
        ..lineTo(8, -11),
      ink,
      5,
    );
    cv.restore();
  }

  void draw(Enum action) {
    switch (action) {
      case PowerUp.forceAegis:
        plate(
          Path()
            ..moveTo(0, -44)
            ..lineTo(38, -29)
            ..quadraticBezierTo(40, 23, 0, 45)
            ..quadraticBezierTo(-40, 23, -38, -29)
            ..close(),
        );
        stroke(
          Path()
            ..moveTo(0, -32)
            ..lineTo(26, -21)
            ..quadraticBezierTo(25, 13, 0, 31)
            ..quadraticBezierTo(-25, 13, -26, -21)
            ..close(),
          ink,
          5,
        );
        stroke(
          Path()
            ..moveTo(0, -26)
            ..lineTo(0, 24),
          white,
          5,
        );
      case PowerUp.apexTrident:
        cv.rotate(.46);
        cv.scale(.94);
        plate(
          poly([
            0,
            -48,
            13,
            -23,
            5,
            -26,
            5,
            2,
            21,
            -7,
            23,
            -20,
            15,
            -18,
            31,
            -36,
            37,
            -9,
            30,
            -13,
            28,
            1,
            6,
            14,
            5,
            44,
            -5,
            44,
            -6,
            14,
            -28,
            1,
            -30,
            -13,
            -37,
            -9,
            -31,
            -36,
            -15,
            -18,
            -23,
            -20,
            -21,
            -7,
            -5,
            2,
            -5,
            -26,
            -13,
            -23,
          ]),
        );
        dot(0, 8, 6);
      case PowerUp.stingerSwarm:
        for (final d in [-1.0, 1.0]) {
          rocket(27 * d, 5, d * .43, .74);
        }
        rocket(0, -4, 0, 1);
      case PowerUp.helixNova:
        final rays = Path();
        for (var i = 0; i < 16; i++) {
          final a = i * math.pi / 8, r = i.isEven ? 46.0 : 20.0;
          final x = r * math.cos(a), y = r * math.sin(a);
          if (i == 0) {
            rays.moveTo(x, y);
          } else {
            rays.lineTo(x, y);
          }
        }
        plate(rays..close());
        cv.save();
        cv.rotate(-.44);
        line(
          Path()..addArc(const Rect.fromLTRB(-45, -13, 45, 13), -.3, 3.74),
          5,
        );
        cv.restore();
        dot(0, 0, 13);
      case PowerUp.anchorVortex:
        cv.rotate(-.17);
        for (final side in [-1.0, 1.0]) {
          line(
            Path()
              ..moveTo(44 * side, -3)
              ..quadraticBezierTo(48 * side, -24, 24 * side, -25),
            4,
          );
        }
        plate(
          poly([
            -5,
            -26,
            5,
            -26,
            5,
            -14,
            21,
            -14,
            21,
            -6,
            5,
            -6,
            5,
            26,
            23,
            13,
            16,
            9,
            40,
            1,
            35,
            26,
            30,
            20,
            0,
            44,
            -30,
            20,
            -35,
            26,
            -40,
            1,
            -16,
            9,
            -23,
            13,
            -5,
            26,
            -5,
            -6,
            -21,
            -6,
            -21,
            -14,
            -5,
            -14,
          ]),
        );
        line(
          Path()..addOval(
            Rect.fromCircle(center: const Offset(0, -32), radius: 10),
          ),
          7,
        );
      case PowerUp.slipwarpSurge:
        cv.rotate(.33);
        cv.scale(.9);
        for (final d in [-1.0, 1.0]) {
          line(
            Path()
              ..moveTo(d * 14, 34)
              ..lineTo(d * 14, 48),
            6,
          );
        }
        for (final y in [20.0, -14.0]) {
          plate(
            poly([
              0,
              y - 26,
              35,
              y + 1,
              35,
              y + 20,
              0,
              y - 3,
              -35,
              y + 20,
              -35,
              y + 1,
            ]),
          );
        }
      case PowerUp.sonarDisruptor:
        for (final side in [0.0, math.pi]) {
          for (final r in [26.0, 42.0]) {
            line(
              Path()..addArc(
                Rect.fromCircle(center: Offset.zero, radius: r),
                side - .68,
                1.36,
              ),
              6,
            );
          }
        }
        plate(poly([12, -39, -18, 6, -3, 6, -12, 39, 18, -6, 3, -6]));
      case PowerUp.pulsenetHook:
        cv.rotate(.46);
        line(
          Path()
            ..moveTo(11, -26)
            ..lineTo(11, 10)
            ..cubicTo(11, 49, -40, 45, -33, 6),
          12,
        );
        plate(poly([-43, 9, -34, -19, -15, 6, -31, 2]));
        line(
          Path()..addOval(
            Rect.fromCircle(center: const Offset(11, -32), radius: 11),
          ),
          7,
        );
      case ShipSpecial.magWinch:
        cv.rotate(.66);
        line(
          Path()
            ..moveTo(0, 18)
            ..lineTo(0, -26),
          6,
        );
        plate(poly([0, -48, 23, -10, 0, -20, -23, -10]));
        plate(
          Path()
            ..addOval(Rect.fromCircle(center: const Offset(0, 22), radius: 21)),
        );
        dot(0, 22, 10);
        line(
          Path()
            ..moveTo(18, 22)
            ..lineTo(33, 22),
          6,
        );
      case ShipSpecial.acousticGhost:
        plate(
          Path()
            ..moveTo(-34, 36)
            ..lineTo(-31, -7)
            ..cubicTo(-29, -54, 29, -54, 31, -7)
            ..lineTo(34, 36)
            ..lineTo(15, 23)
            ..lineTo(0, 39)
            ..lineTo(-15, 23)
            ..close(),
        );
        for (final d in [-1.0, 1.0]) {
          stroke(
            Path()
              ..moveTo(d * 9, 0)
              ..lineTo(d * 18, -7),
            ink,
            9,
          );
        }
      case ShipSpecial.flakCurtain:
        for (final d in [-1.0, 0.0, 1.0]) {
          cv.save();
          cv.rotate(.72 * d);
          line(
            Path()
              ..moveTo(0, -2)
              ..lineTo(0, -18),
            5,
          );
          dot(0, -34, 9);
          cv.restore();
        }
        plate(poly([-39, 31, -21, 5, 21, 5, 39, 31, 24, 25, 0, 40, -24, 25]));
        line(
          Path()
            ..moveTo(-12, 18)
            ..lineTo(12, 18),
          5,
        );
      case ShipSpecial.sonarConcussion:
        for (final r in [30.0, 49.0, 68.0]) {
          line(
            Path()..addArc(
              Rect.fromCircle(center: const Offset(0, 30), radius: r),
              -2.19,
              1.24,
            ),
            8,
          );
        }
        dot(0, 26, 12);
      case ShipSpecial.shkvalSalvo:
        for (final d in [-1.0, 1.0]) {
          rocket(31 * d, 10, d * .18, .65);
          rocket(11 * d, -7, d * .08, .85);
        }
      case ShipSpecial.zeroDragWarp:
        line(Path()..addOval(const Rect.fromLTRB(-39, -20, 39, 27)), 6);
        plate(poly([0, -44, 25, 31, 0, 14, -25, 31]));
        line(
          Path()
            ..moveTo(0, 24)
            ..lineTo(0, 43),
          6,
        );
      case ShipSpecial.empMaelstrom:
        for (var i = 0; i < 4; i++) {
          line(
            Path()..addArc(
              Rect.fromCircle(center: Offset.zero, radius: 38),
              .18,
              1.15,
            ),
            6,
          );
          cv.rotate(math.pi / 2);
        }
        plate(poly([11, -30, -22, 6, -5, 6, -10, 30, 22, -6, 6, -6]));
      case ShipSpecial.vortexCharge:
        for (var i = 0; i < 3; i++) {
          line(
            Path()
              ..moveTo(0, 0)
              ..cubicTo(46, -12, 35, -42, 0, -41),
            9,
          );
          cv.rotate(math.pi * 2 / 3);
        }
        dot(0, 0, 13);
      default:
        throw ArgumentError.value(action);
    }
  }
}
