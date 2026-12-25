part of 'descent_game.dart';

// Race presentation only. Author future ships at the fleet's normalised
// model length so they inherit the same scale as the existing eight.
const double _shelfHullScale = 1.6;

// Sunlit Vortex Shelf. Geometry is authored in track coordinates, then
// transformed once per section. Only the visible sections stay resident.
class _ShelfBatch {
  final List<double> xyz = [], uv = [];
  final List<int> rgb = [], triangles = [];
  late final screen = Float32List(rgb.length * 2);
  late final tint = Int32List(rgb.length);
  late final tex = Float32List.fromList(uv);
  late final indices = Uint16List(triangles.length);
  int closedFaces = 0;
  late final world = Float64List(xyz.length);

  void point(double x, double y, double h, double u, double v, int c) {
    xyz.add(x);
    xyz.add(y);
    xyz.add(h);
    uv.add(u);
    uv.add(v);
    rgb.add(c);
  }

  void face(int a, int b, int c, int d) {
    triangles.addAll([a, b, c, c, b, d]);
  }

  void freeze(CourseCurve curve, [TrenchTrack? track]) {
    for (var i = 0; i < xyz.length; i += 3) {
      curve.at(xyz[i + 1]);
      var x = xyz[i], h = xyz[i + 2];
      if (track != null) {
        final s = xyz[i + 1], l = track.leftAt(s), r = track.rightAt(s);
        final offset = (l + r) * .5 - TrenchTrack.center, w = (r - l) * .5;
        final d = x.abs();
        x = offset + x.sign * (d < 380 ? d * w / 380 : w + (d - 380) * .89);
        final rise = track.floorAt(s) - 32;
        h = rise + h * (track.ceilAt(s) - rise + 44) / 384;
      }
      final dx = x * curve.cb - h * curve.sb;
      world[i] = curve.wx + dx * curve.tz;
      world[i + 1] = curve.e + h * curve.cb + x * curve.sb;
      world[i + 2] = curve.wz - dx * curve.tx;
    }
    xyz.clear();
  }

  // Geometry near the eye lies outside the flight corridor. Project it
  // onto the near plane to keep the floor continuous up to the bottom edge.
  void draw(
    Canvas cv,
    Cam3D c,
    Paint paint, [
    double du = 0,
    double dv = 0,
    double range = 2530,
    double opacity = 1,
  ]) {
    if (rgb.isEmpty) return;
    for (int i = 0, k = 0, j = 0; i < rgb.length; i++, k += 3, j += 2) {
      final x = world[k] - c.camWX, z = world[k + 2] - c.camWZ;
      final d = x * c.fwdX + z * c.fwdZ;
      final s = c.focal / math.max(18.0, d);
      screen[j] = c.cx + (x * c.rightX + z * c.rightZ) * s + c.shakeX;
      screen[j + 1] =
          c.horizon +
          c.pitch * c.focal +
          (c.camWY - world[k + 1]) * s +
          c.shakeY;
      final a = ((range - d) / (range * .57)).clamp(0.0, 1.0);
      tint[i] =
          (rgb[i] & 0xffffff) |
          (((rgb[i] >>> 24) * opacity * a * a * (3 - 2 * a)).round() << 24);
      if (du != 0 || dv != 0) {
        tex[j] = uv[j] + du;
        tex[j + 1] = uv[j + 1] + dv;
      }
    }
    // Cull before uploading. The interior faces of closed cliff columns
    // and large near-plane triangles otherwise fill the phone several times.
    var count = 0;
    final right = c.w * 1.16,
        bottom = c.hgt * 1.24,
        left = -c.w * 0.16,
        top = -c.hgt * 0.24;
    for (var j = 0; j < triangles.length; j += 3) {
      final a = triangles[j], b = triangles[j + 1], e = triangles[j + 2];
      if (((tint[a] | tint[b] | tint[e]) & 0xff000000)==0) continue;
      final ax = screen[2 * a], bx = screen[2 * b], ex = screen[2 * e];
      if (ax < left && bx < left && ex < left ||
          ax > right && bx > right && ex > right) {
        continue;
      }
      final ay = screen[2 * a + 1],
          by = screen[2 * b + 1],
          ey = screen[2 * e + 1];
      if (ay < top && by < top && ey < top ||
          ay > bottom && by > bottom && ey > bottom) {
        continue;
      }
      if (j < closedFaces && (bx - ax) * (ey - ay) > (by - ay) * (ex - ax)) {
        continue;
      }
      indices[count++] = a;
      indices[count++] = b;
      indices[count++] = e;
    }
    if (count == 0) return;
    final verts = ui.Vertices.raw(
      ui.VertexMode.triangles,
      screen,
      textureCoordinates: tex,
      colors: tint,
      indices: Uint16List.sublistView(indices, 0, count),
    );
    cv.drawVertices(verts, BlendMode.modulate, paint);
    verts.dispose();
  }
}

class _ShelfSection {
  final stone = _ShelfBatch(),
      sand = _ShelfBatch(),
      surf = _ShelfBatch(),
      light = _ShelfBatch(),
      metal = _ShelfBatch(),
      reef = _ShelfBatch();
  final double y;
  late final random = math.Random((y.toInt() % 41200) + 7169);
  double rand() => random.nextDouble();

  /// Continuous rock beside the corridor.
  static bool walled(double p) =>
      p >= 2700 && p <= 8100 ||
      p >= 10500 && p <= 15300 ||
      p >= 20900 && p <= 22700 ||
      p >= 25900 && p <= 27700 ||
      p >= 30700 && p <= 37500;
  static int lit(int col, double f) {
    int ch(int n) => (((col >> n) & 255) * f).round().clamp(0, 255);
    return 0xff000000 | (ch(16) << 16) | (ch(8) << 8) | ch(0);
  }

  // Directional exposure and pale bounce under the limestone bridges.
  static double sun(double s) {
    final p = s % 41200;
    double shade(double start, double end, double ramp) =>
        ((p - start) / ramp).clamp(0.0, 1.0) *
        ((end - p) / ramp).clamp(0.0, 1.0);
    final open =
        1 -
        .69 * shade(3020, 5150, 560) -
        .96 * shade(6040, 7820, 430) -
        .70 * shade(12500, 13700, 380) -
        .81 * shade(17200, 18800, 630) -
        .30 * shade(22000, 27400, 900);
    final depth = (1 - (p - 34900).abs() / 5400).clamp(0.0, 1.0);
    return open * (1 - 0.8 * depth);
  }

  // Tapered polygon rings. Each level has height, radius scale, x offset.
  void form(
    double x,
    double y,
    double h,
    double rx,
    double ry,
    List<(double, double, double)> profile,
    int color, {
    int sides = 8,
    double rough = 0,
    double angle = 0,
  }) {
    final start = stone.rgb.length;
    final phase = rand() * 6.28;
    final v0 = rand() * 512;
    for (var j = 0; j < profile.length; j++) {
      final (height, scale, shift) = profile[j];
      for (var i = 0; i <= sides; i++) {
        final a = i * 2 * math.pi / sides + angle;
        final nx = math.cos(a), ny = math.sin(a);
        final r =
            scale *
            (1 +
                rough *
                    (math.sin(3 * a + phase + j * 0.7) +
                        0.46 * math.cos(5 * a - phase)));
        final xx = x + rx * r * nx + shift, yy = y + ry * r * ny;
        final zz = h + height + rough * rx * 0.24 * math.sin(a * 4 + phase + j);
        final diff = (0.57 - 0.26 * nx - 0.14 * ny + 0.22 * j / profile.length);
        final ao = j == 0 ? 0.51 : (j == profile.length - 1 ? 1.22 : 1.0);
        final shade = (diff * ao * (0.72 + 0.28 * sun(yy))).clamp(0.22, 1.4);
        stone.point(
          xx,
          yy,
          zz,
          i / sides * rx * 6 + phase * 60,
          v0 - zz * 1.12,
          lit(color, shade),
        );
        if (i > 0 && j > 0) {
          final k = start + j * (sides + 1) + i;
          stone.face(k - sides - 2, k - sides - 1, k - 1, k);
        }
      }
    }
  }

  void column(double x, double s, double h, double r) {
    const bevel = math.pi / 4;
    form(
      x,
      s,
      -12,
      r * 1.75,
      r * 1.75,
      [(0, 1, 0), (40, 1, 0), (46, 0.82, 0), (56, 0.82, 0), (58, 0, 0)],
      0xff94c7be,
      sides: 4,
      angle: bevel,
    );
    form(
      x,
      s,
      40,
      r,
      r,
      [
        (0, 1.14, 0),
        (12, 1.14, 0),
        (20, 0.94, 0),
        (h - 44, 0.76, 0),
        (h - 35, 1.1, 0),
        (h - 16, 1.12, 0),
        (h - 9, 1.5, 0),
        (h + 5, 1.5, 0),
        (h + 5, 0, 0),
      ],
      0xffc9dfc8,
      sides: 10,
    );
    for (final z in [65.0, h - 4]) {
      form(x, s, z, r * 1.13, r * 1.13, [
        (0, 1, 0),
        (6, 1, 0),
        (8, 0.6, 0),
      ], 0xff71a298);
    }
  }

  _ShelfSection(
    this.y,
    CourseCurve curve,
    TrenchTrack track,
    List<Predator> guardians,
  ) {
    final p = (y + 100) % 41200;
    final ruins = p > 10300 && p < 15500;
    final station = p > 15800 && p < 19700;
    final rift = p > 19500 && p < 30200;
    final eye = p > 31900 && p < 37400;
    // Continuous rippled shelf, fading to blue along the sides.
    for (var j = 0; j <= 4; j++) {
      final s = y + j * 50, local = s % 41200;
      for (var i = 0; i <= 16; i++) {
        final x = (i - 8) * 82.0;
        final edge = (x.abs() / 610).clamp(0.0, 1.0);
        final wave =
            math.sin(x * 0.016 + local * 0.013) +
            math.cos(x * 0.012 - local * 0.027);
        final floor = wave * 4 + edge * edge * 17 - 9;
        final dune = math.sin(local / 191 + x / 62 + wave * 0.23);
        final l = sun(s + 0.15 * x);
        final pool =
            (0.81 +
            0.21 * math.sin(x * 0.01 + s * 0.007) +
            0.11 * wave +
            0.095 * dune);
        final brightness = (1 - edge * edge * 0.86) * (0.52 + l * 0.46) * pool;
        final pigment = Color.lerp(
          const Color(0xff125774),
          const Color(0xff8ec7c2),
          l,
        )!.toARGB32();
        sand.point(x, s, floor, x * 1.2, s * 1.2, lit(pigment, brightness));
        light.point(
          x,
          s,
          floor,
          x * 1.46,
          s * 1.46,
          ((l * brightness * 145).round() << 24) | 0xffffff,
        );
        if (i > 0 && j > 0) {
          final k = j * 17 + i;
          sand.face(k - 18, k - 17, k - 1, k);
          light.face(k - 18, k - 17, k - 1, k);
        }
      }
    }
    for (var j = 0; j <= 2; j++) {
      for (var i = 0; i <= 8; i++) {
        final s = y + j * 100;
        surf.point(
          (i - 4) * 660.0,
          s,
          640 + 12 * math.sin(i + s / 166),
          i * 480,
          s * 0.92,
          0xff7dd4f8,
        );
        if (i * j > 0) {
          final k = j * 9 + i;
          surf.face(k - 10, k - 9, k - 1, k);
        }
      }
    }
    for (final side in [-1.0, 1.0]) {
      final crest = 0.5 + 0.5 * math.sin(p / 440 + side * 1.4);
      final cliff = p > 3000 && p < 5200;
      final height = cliff
          ? 315 + crest * 420
          : 86 + crest * (station ? 85 : 222);
      final col = eye
          ? 0xff335d78
          : rift
          ? 0xff45838b
          : 0xff719f98;
      // Distant silhouettes, overlapping blocks, grain-sized foreshore.
      form(
        side * (965 + rand() * 170),
        y + 122,
        -115,
        345,
        310,
        [
          (0, 1, 0),
          (height, 0.78, 42 * side),
          (height * 1.6, 0.44, 0),
          (height * 1.73, 0, 0),
        ],
        0xff458896,
        rough: 0.18,
      );
      final radius = 110 + rand() * 78;
      final base =
          side *
          (385 + radius * 1.38 + 140 * rand() + (rift && side < 0 ? 440 : 0));
      if (!rift && !station && !ruins && !eye) {
        form(
          base,
          y + 95,
          -60,
          radius,
          205,
          [
            (0, 1.1, 0),
            (height * 0.17, 0.94, 0),
            (height * 0.32, 0.84, side * 48),
            (height * 0.4, 1.03, side * 28),
            (height * 0.62, 0.96, side * 35),
            (height * 0.74, 0.76, 0),
            (height, 0.62, side * 48),
            (height + 30, 0, side * 40),
          ],
          col,
          rough: 0.16,
          sides: 9,
        );
      }
      if (ruins && (p==10700 || p==13100)) {
        final intact = rand() > .33;
        final x = side * (508 + rand() * 85);
        final h = intact ? 342 + rand() * 26 : 92 + rand() * 68;
        column(x, y + 100, h, 54);
        if (intact) _slab(x, y + 100, h + 47, 162, 207, 25, 0xff95b9aa);
      }
      if (rift && rand() > .25) {
        final h = 155 + rand() * 426;
        final r = 81 + rand() * 45;
        final x = side * (410 + 1.55 * r + rand() * 290);
        _spire(x, y + 84, h, r);
        if (rand() > .44) _spire(x + side * 280, y + 140, h * 1.25, r * .79);
      }
      for (var i = 0; i < 6; i++) {
        final size = 10 + rand() * 44;
        form(
          side * (375 + size * 1.4 + rand() * 60),
          y + rand() * 200,
          -8,
          size,
          size * 1.24,
          [(0, 1, 0), (size, 0.85, 0), (size * 1.5, 0, 0)],
          i % 3 == 0 ? 0xff8aaf75 : 0xff91a998,
          sides: 5,
          rough: 0.2,
        );
      }
    }
    stone.closedFaces = stone.triangles.length;
    _landmark(p);
    for (final d in guardians) {
      if (d is! ReefDragon) continue;
      final den = guardianDen(track, d);
      if (den.cave && (den.y / 200).floor() * 200 == y) _den(den.y, d.side);
    }
    for (final b in [sand, light, stone, surf, metal]) {
      b.freeze(curve, b == surf ? null : track);
    }
    if ((p - TrenchTrack.forkY).abs() < 650) {
      // Same quadratic crest used for hull and shot contact.
      for (var row = 4; row >= 0; row--) {
        final s = y + row * 50;
        for (var col = 0; col <= 10; col++) {
          final x = (col - 5) * 19.4;
          final h = track.finTop(TrenchTrack.center + x, s);
          final k = reef.rgb.length;
          reef.point(
            x,
            s,
            h - 4,
            x * 2,
            s * 1.3,
            lit(
              h > 153 ? 0xff96bf86 : 0xff447e84,
              .69 + .28 * math.cos(col + row * .4),
            ),
          );
          if (col > 0 && row < 4) reef.face(k - 12, k - 11, k - 1, k);
        }
      }
      reef.freeze(curve);
    }
  }
}

class _ShelfOcean {
  static Future<_ShelfOcean>? _loaded;
  static Future<_ShelfOcean> load() => _loaded ??= Future.wait([
    for (final name in ['karst', 'sand', 'light', 'surface', 'scales'])
      DescentGame._loadImage('assets/ocean/shelf_$name.webp'),
  ]).then(_ShelfOcean.new);

  _ShelfOcean(List<ui.Image> images) {
    for (final image in images) {
      final m = Float64List(16)
        ..[0] = 1
        ..[5] = 1
        ..[10] = 1
        ..[15] = 1;
      paints.add(
        Paint()
          ..isAntiAlias = false
          ..shader = ui.ImageShader(
            image,
            TileMode.repeated,
            TileMode.repeated,
            m,
            filterQuality: FilterQuality.low,
          ),
      );
    }
    paints[2].blendMode = BlendMode.plus;
    // Reuse the porous limestone texture for pitted steel. Baked once.
    final rec=ui.PictureRecorder();
    final cv=Canvas(rec);
    cv.drawColor(const Color(0xffe8ebed),BlendMode.src);
    final karst=images.first;
    cv.drawImageRect(karst,Rect.fromLTWH(0,0,karst.width.toDouble(),karst.height.toDouble()),
        const Rect.fromLTWH(0,0,512,512),Paint()..color=const Color(0xaaffffff));
    final scratches=Paint();
    final rng=math.Random(2901);
    for(var i=0;i<900;i++) {
      final x=rng.nextDouble()*512,y=rng.nextDouble()*512;
      scratches.color=i%5==0?const Color(0x48dfffff):const Color(0x2f071823);
      scratches.strokeWidth=.7+rng.nextDouble()*2;
      cv.drawLine(Offset(x,y),Offset(x+rng.nextDouble()*2,y+rng.nextDouble()*32),scratches);
    }
    cv.drawRect(const Rect.fromLTWH(0,0,4,4),scratches..color=const Color(0xffffffff));
    final pic=rec.endRecording();
    final sheet=pic.toImageSync(512,512);
    pic.dispose();
    final uv=Float64List(16)..[0]=1..[5]=1..[10]=1..[15]=1;
    patina=Paint()..isAntiAlias=false..shader=ui.ImageShader(sheet,
        TileMode.repeated,TileMode.repeated,uv,filterQuality:FilterQuality.low);
    sheet.dispose();
  }
  late final Paint patina;
  final paints = <Paint>[];
  final _plain = Paint()..color = const Color(0xffffffff);
  final sections = <int, _ShelfSection>{};
  final passages = <double, _PassageMesh>{};
  final paint = Paint();
  void background(
    Canvas canvas,
    Cam3D c,
    double time,
    double load,
    TrenchTrack track,
    List<Predator> guardians,
  ) {
    final rect = Rect.fromLTRB(
      -c.w * 0.2,
      -c.hgt * 0.25,
      c.w * 1.2,
      c.hgt * 1.25,
    );
    final sun = _ShelfSection.sun(c.y);
    final top = Color.lerp(
      const Color(0xff104777),
      const Color(0xff87eff0),
      sun,
    )!;
    paint
      ..color = const Color(0xffffffff)
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.linear(
        Offset(0, -c.hgt * 0.14),
        Offset(0, c.hgt * 0.9),
        [
          top,
          const Color(0xff287e99),
          const Color(0xff0c4967),
          const Color(0xff062239),
        ],
        [0, 0.37, 0.64, 1],
      );
    canvas.drawRect(rect, paint);
    paint.shader = null;
    // This range affects the backdrop only. Passages and combat objects
    // are independently projected against the full gameplay distance.
    final range = 2530 - 690 * load;
    final lo = (c.y / 200).floor(), hi = lo + (range / 200).ceil();
    passages.removeWhere((y, _) => y < c.y - 20 || y > c.y + 2800);
    sections.removeWhere((key, _) => key < lo - 1 || key > hi + 1);
    for (var i = hi; i >= lo; i--) {
      final m = sections.putIfAbsent(
        i,
        () => _ShelfSection(i * 200.0, c.curve, track, guardians),
      );
      if (load < 0.85) {
        m.surf.draw(canvas, c, paints[3], time * 14, time * 6, range);
      }
    }
    // Sunbeams diminish behind overhangs. Their source tracks world yaw.
    final sx = c.cx + c.w * 0.35 * math.cos(c.heading);
    final source = Offset(sx, c.hgt * 0.012);
    paint.shader = ui.Gradient.radial(
      source,
      c.hgt * 0.86,
      [
        Color.fromRGBO(225, 255, 248, sun * 0.9),
        Color.fromRGBO(121, 247, 255, sun * 0.24),
        const Color(0x0034b9d2),
      ],
      const [0, 0.34, 1],
    );
    canvas.drawRect(rect, paint);
    for (var i = 0; i < 11; i += load > 0.5 ? 2 : 1) {
      final x =
          sx + (i - 5) * c.w * 0.093 + math.sin(time * 0.24 + i) * c.w * 0.025;
      final w = c.w * (0.012 + 0.036 * hash01(i, 37));
      final end = x - c.w * 0.29;
      final edge = Offset(c.hgt * 0.76, x - end);
      final slope = edge * (w / edge.distance);
      paint.shader = ui.Gradient.linear(
        Offset(x, 0) - slope,
        Offset(x, 0) + slope,
        [
          const Color(0x00afffff),
          Color.fromRGBO(184, 253, 255, (0.09 + hash01(i, 47) * 0.18) * sun),
          const Color(0x00afffff),
        ],
        const [0, 0.5, 1],
      );
      canvas.drawPath(
        Path()
          ..moveTo(x + w, -10)
          ..lineTo(x - w, -10)
          ..lineTo(end - w * 2, c.hgt * 0.76)
          ..lineTo(end + w * 2, c.hgt * 0.76)
          ..close(),
        paint,
      );
    }
    paint.shader = null;
    for (var i = hi; i >= lo; i--) {
      final m = sections[i]!;
      m.sand.draw(canvas, c, paints[1], 0, 0, range);
      if (i - lo < 8 - load * 5) {
        m.light.draw(
          canvas,
          c,
          paints[2],
          time * 18,
          math.sin(time * 0.62) * 32,
          range,
        );
      }
      m.stone.draw(canvas, c, paints[0], 0, 0, range);
      if (m.reef.rgb.isNotEmpty && (load<.9 || i-lo<7)) {
        m.reef.draw(canvas,c,paints[0],0,0,load<.9?range:1320.0);
      }
      if (m.metal.rgb.isNotEmpty) m.metal.draw(canvas, c, _plain, 0, 0, range);
      if (i - lo < 7 - load * 3) {
        for (final side in const [-1, 1]) {
          final seed = (i * 2 + (side == 1 ? 1 : 0)) % 412;
          final local = track.local(m.y);
          if (local < 1850 || local > 39000 || hash01(seed, 28) < .28) continue;
          final s = m.y + 30 + hash01(seed, 41) * 130;
          if (!c.project(
                (side < 0 ? track.leftAt(s) : track.rightAt(s)) +
                    side * (10 + hash01(seed, 17) * 26),
                s,
                track.floorAt(s) - 36,
              ) ||
              c.dz < 100) {
            continue;
          }
          final scale = c.ps * (58 + hash01(seed, 32) * 135);
          if (c.px < -scale || c.px > c.w + scale) continue;
          canvas.save();
          canvas.translate(c.px, c.py);
          canvas.scale(scale);
          _garden.draw(
            canvas,
            seed,
            time,
            ((1300 - load * 540 - c.dz) / 430).clamp(0.0, 1.0),
          );
          canvas.restore();
        }
      }
    }
    // The bright water column scatters light across the distant terrain.
    final horizon = (c.horizon + c.pitch * c.focal).clamp(0.0, c.hgt);
    paint.shader = ui.Gradient.radial(
      Offset(c.cx, horizon),
      c.w * .56,
      [
        Color.fromRGBO(64, 179, 206, .13 + .19 * sun),
        Color.fromRGBO(5, 60, 94, .12),
        const Color(0x4700182b),
      ],
      const [0, .53, 1],
    );
    canvas.drawRect(rect, paint);
    // Scattered blue fill and a soft shaft above the foreground.
    paint.shader = ui.Gradient.linear(Offset(sx, 0), Offset(sx, c.hgt * 0.84), [
      Color.fromRGBO(29, 143, 168, 0.17 + 0.08 * sun),
      const Color(0x05033653),
    ]);
    canvas.drawRect(rect, paint);
    paint.shader = null;
  }

  // Pressurized bubble columns at the last crossing. Emit only along
  // the banks and keep the centre unobstructed for a close finish.
  void finishJets(Canvas cv, Cam3D c, RaceSim sim) {
    final finish = sim.track.finishY;
    if (finish - c.y > 2240 || c.y - finish > 1320) return;
    final t = sim.time;
    paint
      ..shader = null
      ..style = PaintingStyle.stroke;
    for (final side in [-1.0, 1.0]) {
      for (var bank = 0; bank < 4; bank++) {
        final at = finish - 530 + bank * 420;
        if (at < c.y + 195 || at > c.y + 2090) continue;
        final fade = ((2090 - at + c.y) / 820).clamp(0.0, 1.0);
        final color = side > 0
            ? const Color(0xffffc887)
            : const Color(0xff94fff1);
        for (var i = 0; i < 19; i++) {
          final u = (i * .618 + t * .88 + bank * .31) % 1;
          final x =
              TrenchTrack.center +
              side * (337 - 56 * u * u + math.sin(i * 73 + u * 5) * u * 33);
          if (!c.project(x, at + u * 37 * math.cos(i * 21), 17 + u * 374)) {
            continue;
          }
          final r = (1.7 + 3.9 * hash01(i, 11)) * c.ps;
          final o = Offset(c.px, c.py);
          paint
            ..strokeWidth = math.max(.8, r * .28)
            ..color = color.withValues(alpha: .78 * (1 - u) * fade);
          cv.drawCircle(o, r, paint);
          cv.drawArc(
            Rect.fromCircle(center: o, radius: r * .68),
            3.4,
            1.3,
            false,
            paint,
          );
        }
      }
    }
    paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xffffffff);
  }

  final _signs = <String, TextPainter>{};
  void timing(Canvas cv, Cam3D c, double y, RaceSim sim) {
    if (!c.project(TrenchTrack.center, y - 54, 407) ||
        c.dz < 155 ||
        c.dz > 2300) {
      return;
    }
    final anchor = Offset(c.px, c.py);
    final scale = c.ps;
    if (anchor.dy + 82 * scale < 0) return;
    final label = sim.track.gateLabel(y);
    final grid = sim.phase == RacePhase.countdown;
    final finish = label == 'FINISH';
    final accent = finish ? const Color(0xffffb557) : const Color(0xff6affdd);
    const white = Color(0xffedffff), dark = Color(0xff041625);
    final tp = _signs.putIfAbsent(
      label,
      () => TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: white,
            fontFamily: 'Roboto',
            fontSize: label.length > 6 ? 42 : 51,
            fontWeight: FontWeight.w900,
            letterSpacing: 6,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
    // The board follows the bank and perspective of the front crossmember.
    if (!c.project(TrenchTrack.center + 320, y - 54, 407)) return;
    final axis = Offset(c.px, c.py) - anchor;
    final dx = axis.distance / 320;
    cv.save();
    cv.translate(anchor.dx, anchor.dy);
    cv.rotate(math.atan2(axis.dy, axis.dx));
    cv.scale(dx, scale);
    paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = dark;
    cv.drawRect(const Rect.fromLTRB(-355, -38, 355, 38), paint);
    for (final side in const [-1, 1]) {
      for (var i = 0; i < 7; i++) {
        for (var j = 0; j < 4; j++) {
          if ((i + j).isEven) continue;
          cv.drawRect(
            Rect.fromCenter(
              center: Offset(side * (231.0 + 16 * i), -24 + 16.0 * j),
              width: 16,
              height: 16,
            ),
            paint..color = finish ? white : accent,
          );
        }
      }
      for (var i = 0; i < 3; i++) {
        final x = side * (178.0 + i * 14);
        cv.drawPath(
          Path()
            ..moveTo(x, -25)
            ..relativeLineTo(-side * 12.0, 25)
            ..relativeLineTo(side * 12.0, 25),
          paint
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..color = accent,
        );
      }
      paint.style = PaintingStyle.fill;
    }
    tp.paint(cv, Offset(-tp.width / 2, -tp.height / 2));
    cv.drawRect(const Rect.fromLTRB(-102, 34, 102, 76), paint..color = dark);
    for (var j = 0; j < 5; j++) {
      final at = Offset((j - 2) * 39.0, 55);
      final on =
          !grid ||
          j <
              1 +
                  ((DescentTuning.countdownSeconds - sim.countdown) *
                          4 /
                          DescentTuning.countdownSeconds)
                      .round();
      final signal = grid ? const Color(0xffff5147) : accent;
      if (on) {
        paint
          ..color = white
          ..shader = ui.Gradient.radial(at, 34, [
            signal,
            signal.withValues(alpha: 0),
          ]);
        cv.drawCircle(at, 34, paint);
      }
      cv.drawCircle(
        at,
        12,
        paint
          ..shader = null
          ..color = on ? signal : const Color(0xff283843),
      );
      if (on) cv.drawCircle(at - const Offset(2, 2), 6, paint..color = white);
    }
    cv.restore();
    paint
      ..color = white
      ..style = PaintingStyle.fill;
  }

  void boostLine(Canvas cv, Cam3D c, double y, BoostRing ring, double from, double time) {
    if (y < from + 12 ||
        !c.project(ring.x, y, ring.h) ||
        c.dz > 1580) {
      return;
    }
    final k = ((1580 - c.dz) / 590).clamp(0.0, 1.0);
    cv.save();
    cv.translate(c.px, c.py);
    cv.scale(c.ps);
    final pulse = math.sin(time * 5) * .5 + .5;
    for (final side in [-1.0, 1.0]) {
      final chevron = Path();
      for (var j = 0; j < 2; j++) {
        final x = side * (ring.radius + 8 + 15 * j);
        chevron
          ..moveTo(x, -43)
          ..lineTo(x - 15 * side, 0)
          ..lineTo(x, 43);
      }
      paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..color = Color.fromRGBO(5, 62, 78, k * .72)
        ..strokeWidth = 9;
      cv.drawPath(chevron, paint);
      cv.drawPath(
        chevron,
        paint
          ..strokeWidth = 4
          ..color = Color.fromRGBO(101, 255, 213, k * (.73 + .27 * pulse)),
      );
    }
    cv.restore();
    paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xffffffff);
  }

  // New organisms and salvage signals use the same locations as simulation.
  bool environment(Canvas cv, Cam3D c, _Drawable d, RaceSim sim) {
    final track = sim.track, t = sim.time;
    final i = d.index;
    double x, h, r;
    final kind = d.kind;
    switch (kind) {
      case _Trench3D.kCrystal:
        final q = track.crystals[i];
        if ((q.grazedMask & (1 << (sim.viewPilot?.index ?? 7))) != 0) return true;
        x = q.tipX;
        h = math.max(18.0, q.h);
        r = 14;
      case _Trench3D.kOrb:
        final q = sim.orbs[i];
        x = q.x;
        h = q.h;
        r = 12;
      case _Trench3D.kUrchin:
        final q = track.urchins[i];
        x = q.x;
        h = q.h;
        r = 16;
        if (!sim.urchinReady(i)) return true;
      case _Trench3D.kDrone:
        final q = sim.drones[i];
        x = q.xAt(t);
        h = q.h;
        r = 22;
      case _Trench3D.kKelp:
        final q = track.reefs[i];
        x = q.x;
        h = 0;
        r = q.height;
      case _Trench3D.kJelly:
        final q = track.jellies[i];
        x = q.xAt(t);
        h = q.hAt(t);
        r = 23;
      case _Trench3D.kPatrol:
        final q = track.patrols[i];
        x = q.xAt(t);
        h = q.hAt(t);
        r = q.radius;
      default:
        return false;
    }
    if (!c.project(x, d.y, h) || c.dz < 110) return true;
    // Avoid recording paths, gradients and sprites entirely outside the
    // camera. Allow for screen roll, hit zoom and pulsing pickup halos.
    final scale = r * c.ps;
    final pad = 3*scale;
    if (c.px < -c.w*.24-pad || c.px > c.w*1.24+pad ||
        c.py < -c.hgt*.4-pad || c.py > c.hgt*1.4+pad) {return true;}
    final at = Offset(c.px, c.py);
    cv.save();
    cv.translate(at.dx, at.dy);
    cv.scale(scale);
    paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = const Color(0xffffffff);
    if (kind == _Trench3D.kJelly) {
      _medusa.draw(cv, t, i, scale);
    } else if (kind == _Trench3D.kKelp) {
      _garden.draw(cv, i, t, ((1230 - c.dz) / 590).clamp(0.0, 1.0));
    } else if (kind == _Trench3D.kPatrol) {
      cv.scale(track.patrols[i].dirAt(t), 1);
      final f = 0.65 * math.sin(t * 4);
      paint.color = const Color(0xff123346);
      cv.drawPath(
        Path()
          ..moveTo(-3, f)
          ..quadraticBezierTo(-1, -0.55, 0, -0.38)
          ..quadraticBezierTo(1, -0.24, 1.4, 0)
          ..quadraticBezierTo(0, 0.64, -3, f)
          ..moveTo(0, 0)
          ..lineTo(-1, -1 + f)
          ..lineTo(-1, 0)
          ..close(),
        paint,
      );
      cv.drawCircle(
        const Offset(0.7, -0.1),
        0.09,
        paint..color = const Color(0xffff9672),
      );
    } else if (kind == _Trench3D.kCrystal || kind == _Trench3D.kOrb) {
      final pulse = math.sin(t * 3.4 + i * 1.6);
      cv.translate(0, pulse * .12);
      cv.scale(1 + pulse * .06);
      cv.drawImageRect(
        kind == _Trench3D.kOrb ? _echo : _lumen,
        const Rect.fromLTWH(0, 0, 160, 160),
        const Rect.fromLTRB(-2, -2, 2, 2),
        _sprite,
      );
    } else {
      const color = Color(0xffff706e);
      paint.shader = ui.Gradient.radial(Offset.zero, 1.8, [
        color,
        color.withValues(alpha: 0),
      ]);
      cv.drawCircle(Offset.zero, 1.8, paint);
      paint
        ..shader = null
        ..color = const Color(0xff10263b);
      cv.rotate(t * 0.6);
      for (int k = 0; k < 10; k++) {
        cv.rotate(math.pi * 2 / 10);
        cv.drawPath(
          Path()
            ..moveTo(-0.28, 0)
            ..lineTo(0.06, -1.24)
            ..lineTo(0.22, 0)
            ..close(),
          paint,
        );
      }
      cv.drawCircle(Offset.zero, 0.42, paint..color = color);
    }
    cv.restore();
    paint
      ..shader = null
      ..style = PaintingStyle.fill
      ..color = const Color(0xffffffff);
    return true;
  }

  void currents(Canvas cv, Cam3D c, TrenchTrack track, double t,{bool compact=false}) {
    paint
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final flow in track.currents) {
      final shift = c.y + track.gap(c.y, flow.y0) - flow.y0;
      if (flow.y1 + shift < c.y || flow.y0 + shift > c.y + 1800) continue;
      for (var i = 0; i < 36; i+=compact?2:1) {
        final s =
            shift +
            flow.y0 +
            (flow.y1 - flow.y0) * ((i * 0.618 + t * 0.52) % 1);
        if (s < c.y + 150 || s > c.y + 1800) continue;
        final x = flow.xAt(s - shift) + math.sin(i * 53) * 28,
            h = flow.hAt(s - shift) + math.cos(i * 71) * 22;
        if (!c.project(x, s, h)) continue;
        final a = Offset(c.px, c.py);
        if (c.project(x, s + 56, h)) {
          paint
            ..color = const Color(0x998cfcea)
            ..strokeWidth = c.ps * 1.7;
          cv.drawLine(a, Offset(c.px, c.py), paint);
        }
      }
    }
    paint.style = PaintingStyle.fill;
  }

  final _medusa = _CrownJelly();
  final _sprite = Paint()..filterQuality = FilterQuality.low;
  late final _lumen = _pearl(const Color(0xff4affd6));
  late final _echo = _pearl(const Color(0xffbb8bff));
  final _garden = _KelpGarden();

  static ui.Image _pearl(Color color) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..translate(80, 80);
    final p = Paint();
    const white = Color(0xffffffff);
    c.drawCircle(
      Offset.zero,
      80,
      p
        ..shader = ui.Gradient.radial(
          Offset.zero,
          80,
          [color, color.withValues(alpha: .42), color.withValues(alpha: 0)],
          const [0, .35, 1],
        ),
    );
    final drop = Path()
      ..moveTo(0, -48)
      ..cubicTo(8, -28, 30, -14, 30, 6)
      ..cubicTo(30, 49, -30, 49, -30, 6)
      ..cubicTo(-30, -14, -8, -28, 0, -48);
    c.drawPath(
      drop,
      p
        ..shader = ui.Gradient.radial(
          const Offset(-9, -15),
          55,
          [
            white,
            color,
            const Color(0xff05608a),
            const Color(0xff13295d),
            color,
            white,
          ],
          const [0, .23, .53, .67, .87, 1],
        ),
    );
    c.drawPath(
      drop,
      p
        ..shader = null
        ..style = PaintingStyle.stroke
        ..color = white
        ..strokeWidth = 2.4,
    );
    c.drawOval(
      const Rect.fromLTRB(-16, -16, -3, -6),
      p..style = PaintingStyle.fill,
    );
    c.drawPath(
      Path()
        ..moveTo(0, -12)
        ..lineTo(5, 3)
        ..lineTo(16, 7)
        ..lineTo(5, 11)
        ..lineTo(0, 26)
        ..lineTo(-5, 11)
        ..lineTo(-16, 7)
        ..lineTo(-5, 3)
        ..close(),
      p,
    );
    c.drawCircle(const Offset(26, -24), 4, p);
    c.drawCircle(const Offset(-25, 35), 2.8, p);
    final pic = recorder.endRecording();
    final img = pic.toImageSync(160, 160);
    pic.dispose();
    return img;
  }

  void supply(
    Canvas cv,
    Cam3D c,
    double x,
    double y,
    double h,
    double time,
    PowerUp power,
    double load,
  ) {
    if (!c.project(x, y, h) || c.dz > 1720) return;
    final alpha = ((1720 - c.dz) / 630).clamp(0.0, 1.0);
    final r = math.min(c.hgt * .092, math.max(c.hgt * .025, 42 * c.ps));
    final tint = PowerUpFx.glow(power);
    final phase = time * 2.15 + y * .031;
    final live = ((1040 - load * 395 - c.dz) / 260).clamp(0.0, 1.0);
    cv.save();
    cv.translate(c.px, c.py);
    cv.scale(r / 80 * (power==PowerUp.slipwarpSurge ? 1.0 : alpha));
    paint
      ..style = PaintingStyle.fill
      ..color = Color.fromRGBO(255, 255, 255, alpha)
      ..shader = ui.Gradient.radial(
        Offset.zero,
        124,
        [
          const Color(0xc6071b32),
          const Color(0x99062234),
          tint.withValues(alpha: .31),
          tint.withValues(alpha: 0),
        ],
        const [0, .38, .58, 1],
      );
    cv.drawCircle(Offset.zero, 124, paint);
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    if (power!=PowerUp.slipwarpSurge) {
      // The deep edge and surface reflections stay fixed as the payload turns.
      final lens = Rect.fromCircle(center:Offset.zero,radius:77);
      final glass=Paint()..shader=ui.Gradient.radial(Offset.zero,77,[
        const Color(0x44041d34),const Color(0x88031c35),
        tint.withValues(alpha:.55),const Color(0xdddbffff)
      ],const [0,.74,.965,1]);
      cv.drawCircle(Offset.zero,77,glass);
      if(live>.05 && PickupRelic.icon(power)!=null){
        cv.save();
        cv.translate(0,3*math.sin(phase));
        cv.scale(.89);
        PickupRelic.render(cv,power,.85*math.sin(phase)*live);
        cv.restore();
      }else{
        cv.drawImageRect(CombatMarks.image(power),const Rect.fromLTWH(0,0,160,160),
          const Rect.fromLTRB(-71,-71,71,71),_sprite..color=Color.fromRGBO(255,255,255,alpha));
        _sprite.color=const Color(0xffffffff);
      }
      glass..shader=null..color=const Color(0xaaffffff)..strokeCap=StrokeCap.round
        ..strokeWidth=5..style=PaintingStyle.stroke;
      cv.drawArc(lens.deflate(8),3.79,.83,false,glass);
      cv.drawArc(lens.deflate(6),.42,.64,false,glass..strokeWidth=2);
      for(var i=0;i<4;i++){
        final f=(phase*.36+i*.25)%1;
        cv.drawCircle(Offset(62+10*math.sin(8*f+i),48-f*148),2+4*f,
          glass..strokeWidth=1.4..color=Color.fromRGBO(218,255,255,1-f));
      }
      cv.restore();
      paint..style=PaintingStyle.fill..color=const Color(0xffffffff);
      return;
    }
    // Light from the collector coil falls away beneath the device.
    const ring = Rect.fromLTRB(-54, 65, 54, 85);
    for (var i = 0; i < 3; i++) {
      cv.drawArc(
        ring,
        phase + i * math.pi * 2 / 3,
        1.48,
        false,
        paint..color = tint.withValues(alpha: alpha * .82),
      );
    }
    for (var i = 0; i < 6; i++) {
      final f = (phase * .28 + i * .37) % 1;
      cv.drawCircle(
        Offset(math.cos(i * 4 + f) * 57, 76 - f * 134),
        1.8,
        paint
          ..style = PaintingStyle.fill
          ..color = tint.withValues(alpha: alpha * (1 - f)),
      );
    }
    cv.translate(0, -6 + 5 * math.sin(phase) * live);
    cv.rotate(.075 * math.sin(phase * .8) * live);
    cv.drawImageRect(
      CombatMarks.image(power),
      const Rect.fromLTWH(0, 0, 160, 160),
      const Rect.fromLTRB(-75, -75, 75, 75),
      _sprite..color = Color.fromRGBO(255, 255, 255, alpha),
    );
    _sprite.color = const Color(0xffffffff);
    cv.restore();
    paint
      ..style = PaintingStyle.fill
      ..color = const Color(0xffffffff);
  }

  // Dense trail at each outlet, expanding into a low contrast wake.
  void wake(
    Canvas cv,
    Cam3D cam,
    Float32List history,
    int count,
    Racer ship,
    double t, {bool compact=false}
  ) {
    final thrust = (ship.vy / 1200).clamp(0.0, 1.0);
    if (thrust < 0.1) return;
    paint
      ..shader = null
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final f in const [0.32, 0.68]) {
      Offset? prev;
      for (var i = 0; i < count; i+=compact?2:1) {
        final j = 6 * i, k = i / count;
        final x = history[j] * (1 - f) + history[j + 3] * f;
        final h = history[j + 2] * (1 - f) + history[j + 5] * f;
        if (!cam.project(x, history[j + 1] - 24 * _shelfHullScale, h + 13 * k)) break;
        final p = Offset(cam.px, cam.py);
        if (prev != null) {
          final a = (1 - k) * (ship.boosting ? 0.32 : 0.16) * thrust;
          paint
            ..strokeWidth = (7 + 21 * k) * cam.ps
            ..color = Color.fromRGBO(138, 238, 248, a * 0.52);
          cv.drawLine(prev, p, paint);
          paint
            ..strokeWidth = 2 * cam.ps
            ..color = Color.fromRGBO(198, 255, 255, a);
          cv.drawLine(prev, p, paint);
          for (var b = 0; b < 4; b+=compact?2:1) {
            final q = Offset.lerp(prev, p, b / 4)!;
            final phase = i * 47.1 + b * 24.7 + t * 4;
            final r = (2 + k * 13) * cam.ps;
            paint.strokeWidth = 0.46 * cam.ps;
            cv.drawCircle(
              q + Offset(math.cos(phase) * r, math.sin(phase * 1.3) * r),
              cam.ps * (0.34 + b * 0.22),
              paint,
            );
          }
        }
        prev = p;
      }
    }
    paint.style = PaintingStyle.fill;
  }

  final guardian = _ReefGuardian();
  final _water = _GuardianWater();
  void den(Canvas cv, Cam3D c, TrenchTrack track, ReefDragon d, double t, double load) =>
      _water.around(cv, c, guardianDen(track, d), d, t, load);
  void predator(Canvas cv, Cam3D c, TrenchTrack track, Predator p, double t, double load) {
    if (p is! ReefDragon) return;
    final den = guardianDen(track, p);
    _water.wake(cv, c, p, t, load);
    guardian.draw(cv, c, p, t, paints[4], cave: den.cave ? den.x : null);
    _water.bite(cv, c, p, t, load);
  }
}

/// Laminaria, feather kelp and eelgrass. The branching silhouettes are baked
/// in layers, then drift about the holdfast at different rates.
class _KelpGarden {
  final _paint = Paint()..filterQuality = FilterQuality.low;
  late final _fronds = List.generate(6, _grow);
  void draw(Canvas c, int seed, double t, double opacity) {
    if (opacity <= 0) return;
    _paint.color = Color.fromRGBO(255, 255, 255, opacity);
    for (var j = 0; j < 2; j++) {
      c.save();
      c.rotate(.055 * math.sin(t * 1.24 + seed + j * 1.8));
      c.scale(j == 0 ? 1 : -.83, j == 0 ? 1 : .64);
      c.drawImageRect(
        _fronds[(seed + j * 2) % 6],
        const Rect.fromLTWH(0, 0, 240, 320),
        const Rect.fromLTRB(-.375, -1, .375, 0),
        _paint,
      );
      c.restore();
    }
  }

  ui.Image _grow(int seed) {
    final rec = ui.PictureRecorder();
    final cv = Canvas(rec)..translate(120, 318);
    final rnd = math.Random(5353 + seed);
    final p = Paint()..strokeCap = StrokeCap.round;
    final light = const [
      0xff8eaa58,
      0xff729960,
      0xff43896e,
      0xffc0984d,
      0xff779750,
      0xff579471,
    ][seed];
    const base = Color(0xff032f32);
    for (var i = 0; i < 10; i++) {
      final h = 100 + rnd.nextDouble() * 192;
      final lean = (rnd.nextDouble() - .5) * 138;
      final phase = rnd.nextDouble() * 6.28;
      final tint = Color.lerp(
        base,
        Color(light),
        .43 + rnd.nextDouble() * .57,
      )!;
      Offset stem(double t) => Offset(
        lean * (.15 + t * .85) +
            12 * math.sin(phase + t * 6) * t +
            9 * math.sin(phase + t * 3),
        -h * t,
      );
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = base;
      for (var j = 0; j < 20; j++) {
        final u = j / 20;
        final a = stem(u), b = stem(u + .05);
        cv.drawLine(a, b, p..color = Color.lerp(base, tint, u)!);
        if (j < 3) continue;
        final sign = j.isEven ? 1 : -1;
        final length = (17 + rnd.nextDouble() * 26) * math.sin(.43 + u * 2.64);
        final spread = length * sign * (seed.isEven ? .73 : .34);
        final z = length * (seed.isEven ? .65 : 1.25);
        final width = (seed.isEven ? 6 : 10) * sign;
        final tip = Offset(a.dx + spread, a.dy - z);
        final leaf = Path()
          ..moveTo(a.dx, a.dy)
          ..cubicTo(
            a.dx + width,
            a.dy - z * .63,
            tip.dx + width,
            tip.dy + z * .66,
            tip.dx,
            tip.dy,
          )
          ..cubicTo(
            tip.dx - width * 1.35,
            tip.dy + z * .6,
            a.dx - width * .34,
            a.dy - z * .88,
            a.dx,
            a.dy,
          );
        cv.drawPath(
          leaf,
          p
            ..style = PaintingStyle.fill
            ..color = Color.lerp(base, tint, .23 + u * .72)!,
        );
        cv.drawLine(
          a,
          Offset.lerp(a, tip, .75)!,
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = .85
            ..color = tint.withValues(alpha: .66),
        );
        p.strokeWidth = 2.6;
      }
    }
    final pic = rec.endRecording();
    final result = pic.toImageSync(240, 320);
    pic.dispose();
    return result;
  }
}
