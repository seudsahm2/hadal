import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import '../sim/race_entities.dart';
import 'powerup_fx.dart';
import 'ship_model.dart';

/// A close pass uses live meshes. The distant LOD and the inventory share
/// a static render of the same device, so all three views agree.
class PickupRelic {
  static final _cam = ModelCam()
    ..x = 0
    ..y = -175
    ..h = 22
    ..focal = 285
    ..cx = 0
    ..horizon = -36
    ..near = 1;
  static final _icons = <PowerUp, ui.Image>{};
  static ui.Image? icon(PowerUp p) {
    if (PowerUpFx.model(p, PowerUpPart.core) == null) return null;
    return _icons.putIfAbsent(p, () {
      final rec = ui.PictureRecorder();
      final cv = Canvas(rec)..translate(80, 80);
      render(cv, p, 0);
      final pic = rec.endRecording();
      final image = pic.toImageSync(160, 160);
      pic.dispose();
      return image;
    });
  }

  static void render(Canvas cv, PowerUp p, double turn) {
    final core = PowerUpFx.model(p, PowerUpPart.core);
    if (core == null) return;
    final (yaw, pitch, size) = switch (p) {
      PowerUp.apexTrident => (.70, .36, 48.0),
      PowerUp.stingerSwarm => (2.42, .16, 44.0),
      PowerUp.helixNova => (.28, .21, 42.0),
      PowerUp.forceAegis => (.1, .0, 47.0),
      PowerUp.anchorVortex => (-.28, .08, 52.0),
      PowerUp.slipwarpSurge => (.96, .44, 46.0),
      PowerUp.sonarDisruptor => (.47, .22, 50.0),
      PowerUp.pulsenetHook => (-.31, .26, 50.0),
    };
    PowerUpFx.draw(
      cv,
      _cam,
      core,
      x: 0,
      y: 0,
      h: 0,
      radius: size,
      yaw: yaw + turn * .44,
      pitch: pitch + .08 * turn,
      roll: .12 * turn,
      flash: .085,
      glowAlpha: p == PowerUp.forceAegis ? .42 : 1.1,
    );
    if (p == PowerUp.forceAegis) _shield(cv, .28 + .53 * turn);
  }

  // The original device is an energy sphere. Set a convex, bevelled
  // plate into the field. Its individual facets rotate around the boss.
  static void _shield(Canvas cv, double yaw) {
    const rim = <Offset>[
      Offset(0, -60),
      Offset(29, -48),
      Offset(51, -43),
      Offset(49, 2),
      Offset(39, 27),
      Offset(23, 46),
      Offset(0, 63),
      Offset(-23, 46),
      Offset(-39, 27),
      Offset(-49, 2),
      Offset(-51, -43),
      Offset(-29, -48),
    ];
    final co = math.cos(yaw), si = math.sin(yaw);
    Offset point(Offset a, double scale, double z) {
      final k = 240 / (240 + a.dx * scale * si - z * co);
      return Offset((a.dx * scale * co + z * si) * k, a.dy * scale * k);
    }

    final paint = Paint()..strokeJoin = StrokeJoin.round;
    void face(Offset a, Offset b, Offset c, Offset d, Color color) {
      final q = Path()..addPolygon([a, b, c, d], true);
      cv.drawPath(
        q,
        paint
          ..color = color
          ..style = PaintingStyle.fill,
      );
      cv.drawPath(
        q,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }

    const rings = [
      (1.0, -14.0),
      (1.0, 0.0),
      (.91, 6.0),
      (.76, 7.0),
      (.71, 4.0),
      (.25, 21.0),
      (0.0, 29.0),
    ];
    const tones = [
      0xff6b3817,
      0xffffdc8f,
      0xffdf8630,
      0xff56361f,
      0xff175876,
      0xfffda837,
    ];
    for (var j = 0; j < tones.length; j++) {
      final (r, z) = rings[j];
      final (r2, z2) = rings[j + 1];
      for (var i = 0; i < rim.length; i++) {
        final a = rim[i], b = rim[(i + 1) % rim.length];
        final l = (.49 - .32 * math.sin(yaw + a.dx * .023) - a.dy * .004).clamp(
          0.0,
          1.0,
        );
        final tone = Color.lerp(
          Color.lerp(const Color(0xff06192c), Color(tones[j]), .55 + l * .45),
          const Color(0xfffff9e2),
          math.pow(l, 4) * .79,
        )!;
        face(
          point(a, r, z),
          point(b, r, z),
          point(b, r2, z2),
          point(a, r2, z2),
          tone,
        );
      }
    }
    final o = point(Offset.zero, 1, 30);
    cv.drawCircle(
      o,
      6,
      paint
        ..style = PaintingStyle.fill
        ..color = const Color(0xfffff8d0),
    );
  }
}
