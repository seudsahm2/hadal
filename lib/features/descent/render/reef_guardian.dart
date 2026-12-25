part of 'descent_game.dart';

// The animal is built once in head-local coordinates. +x points back into the
// reef, -y is the camera-facing flank. Two independently hinged jaws share
// an origin at the operculum. Only the tail bends with the current.
class _ReefGuardian {
  final _points = <(double, double, double, int, int)>[];
  final _uv = <double>[], _faces = <int>[];
  late final _screen = Float32List(_points.length * 2);
  late final _tex = Float32List.fromList(_uv);
  late final _depth = Float32List(_points.length);
  late final _tint = Int32List(_points.length);
  late final _indices = Uint16List(_faces.length);
  late final _next = Int32List(_faces.length ~/ 3);
  final _head = Int32List(512);
  final _affine = Float64List(12);
  final _shine = Paint();
  static const teal = 0xff518990,
      jade = 0xff6fa998,
      blue = 0xff235365,
      deep = 0xff0f2733,
      ivory = 0xffffe2b3,
      wine = 0xff561c2c,
      gum = 0xffbd6756,
      pearl = 0xffe2c798;
  int _joint = 0;

  /// From the front of the jaws to where the neck starts to bend.
  static const headLength = 160.0;

  int point(double x, double y, double h, int rgb, [double? u, double? v]) {
    _points.add((x, y, h, _joint, rgb));
    _uv.add(u ?? 3);
    _uv.add(v ?? 3);
    return _points.length - 1;
  }

  void connect(int i, int stride) {
    _faces.addAll([i - stride - 1, i - stride, i, i - stride - 1, i, i - 1]);
  }

  static int mix(int a, int b, double k) {
    int channel(int shift) {
      final from = (a >> shift) & 255;
      return (from + (((b >> shift) & 255) - from) * k).round().clamp(0, 255);
    }

    return 0xff000000 | (channel(16) << 16) | (channel(8) << 8) | channel(0);
  }

  // Cross-sections have distinct dorsal and ventral curvature. Dense
  // sections near the lips keep the gums attached throughout the snap.
  void body(
    List<(double, double, double, double, double)> rows,
    int top,
    int base, {
    int n = 18,
    bool skin = true,
    bool palate = false,
  }) {
    var first = true;
    for (final (x, y, z, w, h) in rows) {
      for (var i = 0; i <= n; i++) {
        final a = i * math.pi * 2 / n;
        final sy = math.cos(a), sh = math.sin(a);
        final light = .57 + .34 * sh - .16 * sy;
        var rgb = mix(base, top, ((sh + .67) * .93).clamp(0.0, 1.0));
        if (palate && sh * (_joint == 1 ? 1 : -1) < -.51) rgb = wine;
        rgb = mix(0xff041626, rgb, light.clamp(.35, 1.0));
        if (skin && sh > .6) rgb = mix(rgb, 0xffbcfffb, (sh - .6) * .64);
        final p = point(
          x,
          y + w * sy,
          z + sh * h,
          rgb,
          skin ? x * 4.2 : null,
          skin ? a * 230 : null,
        );
        if (!first && i > 0) connect(p, n + 1);
      }
      first = false;
    }
  }

  // Swept round section for curved teeth, tendrils, gill covers and bony ridges.
  void cord(
    List<(double, double, double, double)> path,
    int a,
    int b, {
    int n = 6,
  }) {
    for (var j = 0; j < path.length; j++) {
      final (x, y, h, r) = path[j];
      final prev = path[j == 0 ? 0 : j - 1],
          next = path[j + 1 == path.length ? j : j + 1];
      final dx = next.$1 - prev.$1, dh = next.$3 - prev.$3;
      final len = math.sqrt(dx * dx + dh * dh) + 1e-8;
      final pigment = mix(a, b, j / (path.length - 1));
      for (var k = 0; k <= n; k++) {
        final angle = k * math.pi * 2 / n;
        final c = math.cos(angle), s = math.sin(angle);
        final i = point(
          x + r * c * dh / len,
          y + r * s,
          h - r * c * dx / len,
          mix(0xff101725, pigment, .72 - .26 * s - .13 * c * dx / len),
        );
        if (k > 0 && j > 0) connect(i, n + 1);
      }
    }
  }

  void eye(double side) {
    // Convex cornea over a recessed iris with radial chromatophores.
    final rings = [
      (18.5, 51.0, blue),
      (16.0, 56.5, jade),
      (14.5, 59.0, deep),
      (12.0, 60.0, 0xff020910),
      (10.5, 60.9, 0xff935021),
      (8.9, 61.4, 0xfff9bd57),
      (5.6, 62.2, 0xffffde7e),
      (5.1, 62.3, 0xff090c14),
      (0.0, 62.7, 0xff03090f),
    ];
    for (var j = 0; j < rings.length; j++) {
      final (r, d, col) = rings[j];
      for (var k = 0; k <= 32; k++) {
        final a = k * math.pi / 16;
        final pigment = j == 5 || j == 6
            ? mix(col, 0xff682315, .34 * math.sin(13 * a + j * .4).abs())
            : col;
        final x = 55 + .85 * r * math.cos(a), h = 43 + .7 * r * math.sin(a);
        final i = point(
          x,
          (d + 4.3) * side,
          h,
          mix(
            pigment,
            0xffe7fffe,
            .43 *
                math.exp(
                  -math.pow((h - 48) / 2.5, 2) - math.pow((x - 58) / 7.6, 2),
                ),
          ),
        );
        if (k > 0 && j > 0) connect(i, 33);
      }
    }
    cord(
      [
        (49.5, side * 67.6, 47.0, .1),
        (51, side * 67.6, 47.7, 1.76),
        (53, side * 67.6, 48.4, .1),
      ],
      0xffffffff,
      0xffcbffff,
    );
  }

  _ReefGuardian() {
    // A tapered swimming trunk and forked tail trail the broad cheek.
    final rows = <(double, double, double, double, double)>[];
    for (var j = 0; j <= 35; j++) {
      final x = 88.0 + j * 13;
      final t = j / 35;
      final r =
          (.18 + .82 * (j / 5).clamp(0, 1)) *
          (77 - 68 * t * t + 7 * math.sin(12 * t));
      rows.add((x, 0.0, math.sin(t * 7) * t * 18, r, r * .95));
    }
    body(rows, teal, pearl, n: 22);
    // Paired swept pectorals have a ribbed membrane and a trailing tip.
    for (final side in [-1.0, 1.0]) {
      for (var j = 0; j <= 12; j++) {
        final u = j / 12;
        for (var i = 0; i <= 7; i++) {
          final v = i / 7;
          final x = 151.0 + 132 * v + u * (78 + 54 * v);
          final span =
              55 + u * (62 + 44 * math.sin(math.pi * v)) * (1 - .38 * v);
          final z = -13 + u * (14 - 58 * v) + math.sin(math.pi * u) * 12;
          final k = point(
            x,
            side * span,
            z,
            mix(j.isOdd ? deep : teal, i == 0 ? ivory : jade, .21 + .65 * u),
            x * 2,
            span * 3,
          );
          if (j > 0 && i > 0) connect(k, 8);
        }
      }
      for (var j = 0; j <= 8; j++) {
        for (var i = 0; i <= 4; i++) {
          final v = i / 4, f = j / 8;
          final x = 481 + f * 95 + 62 * v;
          final k = point(
            x,
            3 * math.sin(f * 3.14),
            side * v * (72 - 33 * f) + 5,
            mix(blue, pearl, v * .7),
            x * 2,
            v * 237,
          );
          if (j > 0 && i > 0) connect(k, 5);
        }
      }
    }
    // Fluted dorsal sail. Translucent amber between swept rays.
    var prevRow = 0;
    for (var j = 4; j < 32; j++) {
      final start = _points.length;
      final (x, y, h, _, r) = rows[j];
      final length = (.65 + .35 * math.cos(j * .6)) * (1 - (j - 4) / 36);
      final top = length * (j.isEven ? 60 : 45);
      for (var i = 0; i <= 4; i++) {
        final t = i / 4;
        final k = point(
          x + top * t * (.35 + .51 * t),
          y,
          h + r - 8 + t * top,
          mix(j.isEven ? deep : blue, j.isEven ? 0xffffcb77 : 0xffb65730, t),
          x * 2,
          t * 155,
        );
        if (i > 0 && j > 4) connect(k, start - prevRow);
      }
      prevRow = start;
      if (j.isEven) {
        cord(
          [
            (x, y, h + r - 10, 4),
            (x + top * .33, y, h + r + top * .48, 2.3),
            (x + top * .9, y, h + r + top - 5, .05),
          ],
          jade,
          ivory,
        );
      }
    }
    for (final side in [-1.0, 1.0]) {
      for (var j = 5; j < 32; j++) {
        final (x, y, h, w, r) = rows[j];
        final z = h + r * .18 + 6 * math.sin(j * .83);
        final d = y + side * (w * .976 + 1);
        cord(
          [
            (x - 2.7, d, z, .1),
            (x, d, z, 1.25 + 1.5 * math.sin(j * 2.4).abs()),
            (x + 3.7, d, z + 1, .1),
          ],
          0xffa4fff5,
          0xff32b5bf,
          n: 4,
        );
      }
      for (var i = 0; i < 4; i++) {
        final x = 145.0 + 12 * i;
        final d = side * (78.0 - i * 1.3);
        // Recessed opercular slits with a thin mineralised leading edge.
        for (final rim in [false, true]) {
          final sweep = <(double, double, double, double)>[];
          for (var j = 0; j <= 13; j++) {
            final f = j / 13;
            final bulge = math.sin(math.pi * f);
            final offset = 15 * bulge - 14 * math.pow(1 - f, 2);
            sweep.add((
              x + offset - (rim ? 3 : 0),
              d * (.52 + .47 * bulge) + (rim ? 1 : 0) * side,
              (52 - 98 * f) * (1 - i * .065),
              .06 + (rim ? 1.5 : 3.3) * bulge,
            ));
          }
          cord(sweep, rim ? teal : deep, rim ? 0xff89aa97 : 0xff0e2230);
        }
      }
    }
    // Mobile maxilla, orbital ridge and recessed nostrils.
    _joint = 1;
    body(
      [
        (-49, 0, 16, .3, .3),
        (-46, 0, 17, 13, 10),
        (-37, 0, 20, 24, 15),
        (-23, 0, 23, 33, 17),
        (-9, 0, 23, 38, 18),
        (5, 0, 24, 42, 19),
        (21, 0, 27, 48, 21),
        (37, 0, 32, 56, 27),
        (57, 0, 34, 61, 32),
        (76, 0, 34, 67, 36),
        (94, 0, 30, 71, 42),
        (111, 0, 24, 72, 47),
        (133, 0, 19, 75, 50),
        (155, 0, 15, 67, 44),
        (176, 0, 12, 35, 26),
      ],
      jade,
      pearl,
      palate: true,
      n: 22,
    );
    for (final side in [-1.0, 1.0]) {
      eye(side);
      cord(
        [
          (17, side * 40, 39, .1),
          (39, side * 52, 54, 5.4),
          (64, side * 54, 61, 4),
          (96, side * 48, 68, 4),
          (144, side * 48, 94, .2),
        ],
        teal,
        ivory,
      );
      cord(
        [
          (-34, side * 16, 26, 1),
          (-28, side * 22, 30, 4),
          (-21, side * 25, 32, .1),
        ],
        deep,
        blue,
      );
      cord(
        [
          (-12, side * 22, 35, 2),
          (-7, side * 28, 46, 2.7),
          (7, side * 34, 53, 1.6),
          (21, side * 35, 56, .15),
        ],
        teal,
        pearl,
      );
      for (var i = 0; i < 7; i++) {
        final x = 68 + i * 8.0;
        cord(
          [
            (x, side * (61 + i * 1.3), 26, .1),
            (x + 2, side * (62 + i * 1.3), 24, 1.72),
            (x + 4, side * (62 + i * 1.3), 24, .1),
          ],
          ivory,
          0xff7febde,
          n: 4,
        );
      }
    }
    _joint = 2;
    body(
      [
        (-42, 0, -12, .3, .3),
        (-38, 0, -14, 14, 10),
        (-24, 0, -16, 26, 12),
        (-6, 0, -18, 34, 14),
        (16, 0, -20, 42, 17),
        (41, 0, -23, 49, 19),
        (65, 0, -24, 54, 21),
        (89, 0, -25, 61, 23),
        (116, 0, -26, 67, 28),
        (139, 0, -25, 68, 33),
        (163, 0, -24, 56, 27),
      ],
      teal,
      ivory,
      palate: true,
    );
    body(
      [
        for (var j=0; j<=21; j++)
          (-22.0+j*7,0,-5.5+j*.34,2+41*math.sin(j*.078),2+j*.86),
      ],
      gum,
      wine,
      skin: false,
      n: 16,
    );
    // Curved, interlocking fangs in two rows, narrowing towards the hinge.
    for (final sign in [-1.0, 1.0]) {
      _joint = sign > 0 ? 1 : 2;
      for (final side in [-1.0, 1.0]) {
        final lip = <(double, double, double, double)>[];
        for (var j = 0; j < 17; j++) {
          final x = -37.0 + j * 9.3 + (sign < 0 ? 4 : 0);
          final d = side * (math.sqrt(x + 49) * 4.32 + (sign > 0 ? 1 : -2));
          final h = sign * (8 + 2 * math.sin(j * .57));
          lip.add((x, d, h, 4.4));
          final len =
              (j == 2 || j == 5
                  ? 34.0
                  : j % 3 == 0
                  ? 23.0
                  : 16.5) *
              (1 - j * .029);
          cord(
            [
              (x, d, h + sign * 2, 4.2),
              (x - .6, d, h - sign * len * .38, 2.9),
              (x + 1, d * .98, h - sign * len * .71, 1.5),
              (x + 5.7, d * .91, h - sign * len, .06),
            ],
            0xffb57754,
            0xfffffbea,
            n: 5,
          );
        }
        cord(lip, gum, 0xff722b27);
        if (sign < 0) {
          cord(
            [
              (-21, side * 21, -19, 2),
              (-17, side * 29, -42, 2.7),
              (4, side * 40, -56, 1.8),
              (34, side * 55, -56, 1),
              (56, side * 60, -64, .2),
            ],
            teal,
            0xff6cf4ed,
          );
        }
      }
    }
  }

  /// [cave] is where the mouth of its den lies across the course. The body
  /// slides out of it and into the light. Null in open water.
  void draw(
    Canvas canvas,
    Cam3D c,
    ReefDragon d,
    double t,
    Paint scales, {
    double? cave,
  }) {
    if (!d.active || !c.project(d.eyeX, d.y, d.height)) return;
    final distance = c.dz;
    if (distance < 117) return;
    final clear = d.stunnedUntil - t;
    final lunge = d.extension(t);
    final age = t - d.strikeAt;
    final snap = age < 0
        ? 0.0
        : age < ReefDragon.strikeTime
        ? age / ReefDragon.strikeTime
        : (1 - (age - ReefDragon.strikeTime) / .36).clamp(0.0, 1.0);
    final open = lunge * (1 - snap) * (.96 + .04 * math.sin(6 * t));
    final ca = math.cos(.235 * open), sa = math.sin(.235 * open);
    final cb = math.cos(-.418 * open), sb = math.sin(-.418 * open);
    final x0 = d.eyeX;
    final z0 =
        d.height + 3 * math.sin(t * 4) - (clear > 0 ? 1 - lunge : 0) * 38;
    final alpha = d.fade * ((distance - 117) / 102).clamp(0.0, 1.0);
    final fog = ((distance - 520) / 1450).clamp(0.0, 1.0);
    final m = _affine;
    c.localAffine(x0, d.y, m, h0: z0);
    final ox = m[0] * x0 + m[1] * d.y + m[2] * z0 + m[3];
    final oy = m[4] * x0 + m[5] * d.y + m[6] * z0 + m[7];
    final oz = m[8] * x0 + m[9] * d.y + m[10] * z0 + m[11];
    final cx = c.cx + c.shakeX, cy = c.horizon + c.shakeY;
    // Align the head with its actual swim velocity, never the local pilot.
    final yaw = d.side * (.22 * math.cos(d.phase + d.age * 3.1) + .06);
    final sy = math.sin(yaw), coYaw = math.cos(yaw);
    final beat = d.age * 7.4 + d.phase;
    final aside = cave == null ? 0.0 : cave - x0;
    for (var i = 0; i < _points.length; i++) {
      final (x, y, h, j, rgb) = _points[i];
      var u = x, v = h;
      if (j != 0) {
        final co = j == 1 ? ca : cb, si = j == 1 ? sa : sb;
        u = 125 + (x - 125) * co + h * si;
        v = (125 - x) * si + h * co;
      } else if (x > 162) {
        v += math.sin(.021 * x - 4 * t) * (x - 162) * .06;
      }
      final along = u + 39;
      final flex = ((u - 94) / 490).clamp(0.0, 1.0);
      final sweep = 92 * flex * flex * math.sin(beat - flex * 6.8);
      // The head stays rigid. The body follows the line the head swam.
      final out = d.travel - math.max(0.0, along - headLength);
      final a =
          y * coYaw - along * sy + sweep + (aside == 0 ? 0 : aside * guardianAside(out));
      final b = along * coYaw + y * sy;
      if (y.abs() > 80) {
        v += math.sin(beat * .68 - flex * 2) * (y.abs() - 80) * .22;
      }
      final depth = oz + m[8] * a + m[9] * b + m[10] * v;
      _depth[i] = depth;
      final s = c.focal / math.max(20, depth);
      _screen[2 * i] = cx + (ox + m[0] * a + m[1] * b + m[2] * v) * s;
      _screen[2 * i + 1] = cy + (oy + m[4] * a + m[5] * b + m[6] * v) * s;
      var color = fog > 0 ? mix(rgb, 0xff1a6681, fog) : rgb;
      var seen = alpha;
      if (aside != 0 && out < 170) {
        color = mix(0xff06141c, color, (out / 170).clamp(0.0, 1.0));
        seen *= (out / 40).clamp(0.0, 1.0);
      }
      _tint[i] = (color & 0xffffff) | ((255 * seen).round() << 24);
    }
    // Back-to-front buckets keep the far teeth behind the tongue even
    // while the camera banks. Reuse the projection and index buffers.
    _head.fillRange(0, _head.length, -1);
    for (var i = 0; i < _faces.length; i += 3) {
      final a = _faces[i], b = _faces[i + 1], q = _faces[i + 2];
      if (_depth[a] < 20 || _depth[b] < 20 || _depth[q] < 20) continue;
      final key = ((_depth[a] + _depth[b] + _depth[q]) / 3 - oz + 157)
          .round()
          .clamp(0, 511);
      _next[i ~/ 3] = _head[key];
      _head[key] = i;
    }
    var count = 0;
    for (var k = 511; k >= 0; k--) {
      for (var i = _head[k]; i != -1; i = _next[i ~/ 3]) {
        _indices[count++] = _faces[i];
        _indices[count++] = _faces[i + 1];
        _indices[count++] = _faces[i + 2];
      }
    }
    if (count == 0) return;
    final verts = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _screen,
      colors: _tint,
      textureCoordinates: _tex,
      indices: Uint16List.sublistView(_indices, 0, count),
    );
    canvas.drawVertices(verts, BlendMode.modulate, scales);
    verts.dispose();
    final mouth = x0 - 62 * sy + aside * guardianAside(d.travel);
    if (clear > 0 || open < .25 || !c.project(mouth, d.y + 74, z0)) {
      return;
    }
    final at = Offset(c.px, c.py);
    final radius = c.ps * (31 + 3 * math.sin(14 * t) + 4 * d.hits) * open;
    _shine.shader = ui.Gradient.radial(
      at,
      radius,
      const [
        Color(0xfffff7c2),
        Color(0xffffad45),
        Color(0xc2f33818),
        Color(0x00f33214),
      ],
      const [0, .16, .43, 1],
    );
    canvas.drawCircle(at, radius, _shine);
  }
}
