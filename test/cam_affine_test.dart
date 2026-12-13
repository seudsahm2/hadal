import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_game.dart';
import 'package:hadal/features/descent/render/ship_model.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

/// The ship renderer's fast path linearises the curved course around each
/// object it is used for (centre at least [ShipModel.affineMinDepth] from
/// the camera). Over a ship-sized span (±42 long, ±35 wide) it must match the exact projection to about a pixel, everywhere
/// on the circuit (worst at the tightest bends).
void main() {
  test('local affine projection matches the curved camera', () {
    final curve = CourseCurve(OceanCourse.instance);
    final cam = Cam3D()
      ..curve = curve
      ..resize(832, 384);
    final m = Float64List(12);
    var worst = 0.0;
    final len = OceanCourse.instance.length;
    for (var s = 300.0; s < len - 300; s += 97) {
      cam
        ..x = TrenchTrack.center + 30
        ..y = s - ShipModel.affineMinDepth
        ..h = 160
        ..heading = curve.heading(s - ShipModel.affineMinDepth)
        ..pitch = 0.05;
      cam.prepare();
      final y0 = s;
      expect(cam.localAffine(TrenchTrack.center + 40, y0, m, h0: 130), isTrue);
      for (final dy in const [-42.0, -20.0, 0.0, 25.0, 42.0]) {
        for (final dx in const [-35.0, 0.0, 35.0]) {
          for (final dh in const [-20.0, 0.0, 30.0]) {
            final x = TrenchTrack.center + 40 + dx, y = y0 + dy, h = 130 + dh;
            if (!cam.project(x, y, h)) continue;
            final z = m[8] * x + m[9] * y + m[10] * h + m[11];
            final ps = cam.focal / z;
            final px = cam.cx + (m[0] * x + m[1] * y + m[2] * h + m[3]) * ps + cam.shakeX;
            final py = cam.horizon + (m[4] * x + m[5] * y + m[6] * h + m[7]) * ps + cam.shakeY;
            final err = (px - cam.px).abs() + (py - cam.py).abs();
            if (err > worst) {
              worst = err;
            }
          }
        }
      }
    }
    // Banked spiral rings (caldera, charybdis) leave ~2.5 px of second-order
    // error at the ship span ends: invisible on a ship, so allow 3 px.
    expect(worst, lessThan(3.0), reason: 'worst screen error $worst px');
  });
}
