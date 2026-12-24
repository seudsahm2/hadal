part of 'descent_game.dart';

// Local x is measured from the opening, z from its centre along the race.
// Mesh batches are cached for the duration of the approach.
extension _ShelfCrossings on _PassageMesh {
  static const steel = 0xff476977,
      ink = 0xff142e39,
      frost = 0xff9ec3c3,
      rust = 0xffad5133,
      signal = 0xffffad53,
      mint = 0xff76ffe4;

  void _face(
    double x0,
    double h0,
    double x1,
    double h1,
    double x2,
    double h2,
    double x3,
    double h3,
    double z,
    int color, {
    double? back,
    double light = 1,
  }) {
    final k = details.rgb.length;
    final dark = _ShelfSection.lit(color, light);
    final kUV = color == signal || color == mint ? 0.0 : 1.53;
    void put(double x, double h, double at, int c) {
      details.point(
        cx + x,
        y + at,
        math.max(bed - 3, h),
        2 + (x + .65 * at) * kUV,
        2 + (450 - h) * kUV,
        c,
      );
    }

    put(x0, h0, z, color);
    put(x1, h1, z, color);
    put(x2, h2, back ?? z, dark);
    put(x3, h3, back ?? z, dark);
    details.face(k, k + 1, k + 2, k + 3);
  }

  void _plate(
    double x1,
    double x2,
    double low,
    double high,
    double z,
    int color, {
    double slope = 0,
    double light = .61,
  }) {
    _face(
      x1,
      high + x1 * slope,
      x2,
      high + x2 * slope,
      x1,
      low + x1 * slope,
      x2,
      low + x2 * slope,
      z,
      color,
      light: light,
    );
  }

  // Stepped flanges, deeply inset seams and bolts have real parallax.
  void _spar(double x, double h0, double h1, double z, double w) {
    _face(
      x - w,
      h0,
      x - w,
      h1,
      x - w,
      h0,
      x - w,
      h1,
      z,
      ink,
      back: z - 16,
      light: 1.6,
    );
    _face(
      x + w,
      h0,
      x + w,
      h1,
      x + w,
      h0,
      x + w,
      h1,
      z,
      ink,
      back: z - 16,
      light: 1.6,
    );
    _plate(x - w, x + w, h0, h1, z - 16, steel);
    _plate(x - w, x - w + 3, h0, h1, z - 17, frost);
    _plate(x + w - 3, x + w, h0, h1, z - 17, ink);
    for (var y = h0 + 15; y < h1 - 9; y += 38) {
      _plate(x - 2.7, x + 2.7, y, y + 5, z - 18, frost, light: .45);
    }
  }

  void _crossing(TrenchTrack track) {
    _shadow(cx, radius * 1.65, depth + 86);
    final left = track.leftAt(y) - pass.x - 72,
        right = track.rightAt(y) - pass.x + 72;
    final z = -depth;
    // Recessed inner return faces on all vertical cut edges.
    for (final s in [-1.0, 1.0]) {
      final x = s * radius;
      final h = math.min(339.0, pass.roof(pass.x + x));
      _face(
        x,
        bed - 12,
        x,
        h,
        x,
        bed - 12,
        x,
        h,
        depth,
        ink,
        back: z,
        light: 1.75,
      );
      final edge = s < 0 ? left : right;
      for (
        var dx = 48.0;
        dx < edge.abs() - radius + 40;
        dx += 37 + random.nextDouble() * 51
      ) {
        final r = 20 + random.nextDouble() * 24;
        _outcrop(
          cx + x + s * dx,
          y - depth - 8,
          bed - 6 + random.nextDouble() * 10,
          r,
        );
      }
    }
    switch (pass.kind) {
      case PassageKind.wreck:
        const lean = .26;
        final top = pass.top;
        _face(
          -radius,
          top - radius * lean,
          radius,
          top + radius * lean,
          -radius,
          top - radius * lean,
          radius,
          top + radius * lean,
          depth,
          ink,
          back: z,
          light: 1.6,
        );
        // A torn ferry hull. Upper deck and deck lights carry the same list.
        for (final s in [-1.0, 1.0]) {
          final end = s < 0 ? left : right;
          final cut = radius * s;
          _plate(end, cut, bed - 20, top + lean * cut, z, rust);
          _plate(end, cut, 18, top, z, rust, slope: lean);
          for (var j = 0; j < 6; j++) {
            final h = top - j * 40;
            _plate(end, cut, h - 4, h, z - 1, ink, slope: lean);
          }
          for (var x = radius + 9; x < end.abs(); x += 52) {
            _spar(x * s, bed - 11, top + lean * x * s, z - 3, 8);
            for (var i = 0; i < 4; i++) {
              final u = (x + 11) * s;
              final h = top + lean * u - 31 - i * 40;
              _plate(u, u + 27 * s, h - 6, h, z - 4, ink);
              _plate(u, u + 27 * s, h, h + 2, z - 5, frost);
            }
          }
          _plate(cut, cut + 14 * s, -85, top, z - 5, frost, slope: lean);
          _plate(
            cut,
            cut + 5 * s,
            67 - cut * lean,
            158 - cut * lean,
            z - 6,
            mint,
            slope: lean,
          );
        }
        _plate(left, right, top, top + 85, z, steel, slope: lean);
        _plate(left, right, top + 68, top + 83, z - 3, frost, slope: lean);
        _plate(left, right, top + 89, top + 93, z - 9, ink, slope: lean);
        _plate(left, right, top + 105, top + 108, z - 9, frost, slope: lean);
        for (var p = left; p < right; p += 30) {
          _plate(p, p + 3, top + 80, top + 106, z - 8, frost, slope: lean);
        }
        _plate(left, right, top, top + 7, z - 3, signal, slope: lean);
        for (var x = left + 14; x < right - 37; x += 44) {
          _plate(x, x + 29, top + 23, top + 54, z - 3, ink, slope: lean);
          _plate(
            x + 3,
            x + 27,
            top + 26,
            top + 31,
            z - 4,
            random.nextInt(4) == 0 ? signal : steel,
            slope: lean,
          );
        }
      case PassageKind.lift:
        final top = pass.sill(pass.x);
        _face(
          -radius,
          top,
          radius,
          top,
          -radius,
          top,
          radius,
          top,
          depth,
          steel,
          back: z,
          light: 1.4,
        );
        // Three reinforced high-pressure conduits. Convex shading on each.
        for (var j = 0; j < 3; j++) {
          final h = top - 38 * j;
          _plate(left, right, h - 39, h, z, ink);
          _plate(
            left,
            right,
            h - 32,
            h - 3,
            z - 3,
            j == 2 ? steel : rust,
            light: .39,
          );
          _plate(
            left,
            right,
            h - 11,
            h - 7,
            z - 4,
            j == 2 ? frost : 0xffd67947,
          );
          for (var x = left + 33; x < right; x += 84) {
            _plate(x, x + 11, h - 36, h, z - 6, frost, light: .33);
          }
        }
        _plate(-radius, radius, top - 6, top, z - 9, mint);
        for (final s in [-1.0, 1.0]) {
          _plate(s * radius, s < 0 ? left : right, -16, 356, z, ink);
          for (var i = 0; i < 7; i++) {
            final x = s * (radius + 11 + 42 * i);
            if (x < left || x > right) continue;
            _plate(x - 17, x + 17, 0, 355, z - 2, steel);
            for (var j = 0; j < 5; j++) {
              _plate(x - 20, x + 20, 32 + j * 61, 42 + j * 61, z - 3, frost);
            }
          }
        }
        for (final x in [-56.0, 0.0, 56.0]) {
          _face(x - 19, 63, x, 83, x - 19, 51, x, 71, z - 11, signal);
          _face(x, 83, x + 19, 63, x, 71, x + 19, 51, z - 11, signal);
        }
      case PassageKind.crane:
        final h = pass.top;
        _face(
          -radius,
          h,
          radius,
          h,
          -radius,
          h,
          radius,
          h,
          depth,
          ink,
          back: z,
          light: 1.8,
        );
        for (final s in [-1.0, 1.0]) {
          final edge = s < 0 ? left : right;
          final x = s * radius;
          _plate(x, edge, bed - 19, 365, z, ink);
          for (var w = radius + 26; w < edge.abs() - 14; w += 68) {
            _plate(s * w, s * (w + 53), bed, 335, z - 1, steel, light: .48);
            _spar(s * w, bed - 8, 349, z, 9);
          }
          for (var j = 0; j < 4; j++) {
            final a = j * 90.0;
            _plate(x, edge, a, a + 8, z - 2, frost);
            _face(x, a + 8, edge, a + 85, x, a + 19, edge, a + 96, z - 2, ink);
          }
          _plate(x, x + s * 13, -10, 365, z - 7, rust);
          _plate(x, x + s * 5, 58, 136, z - 8, mint);
        }
        _plate(-radius, radius, h + 98, 360, z + 40, ink);
        _plate(-radius, radius, h + 146, 362, z + 33, steel);
        for (final x in [-117.0, -104.0, 104.0, 117.0]) {
          _plate(x, x + 5, h + 86, 359, z - 7, frost);
        }
        _plate(-radius, radius, h, h + 103, z, rust);
        for (var x = -radius + 8; x < radius - 5; x += 15) {
          _plate(x, x + 6, h + 7, h + 97, z - 1, 0xff783934);
          _plate(x, x + 2, h + 7, h + 97, z - 2, 0xffeb8650);
        }
        _plate(-radius, radius, h + 3, h + 12, z - 3, ink);
        for (var x = -radius + 5; x < radius - 15; x += 21) {
          _face(
            x,
            h + 3,
            x + 10,
            h + 3,
            x + 6,
            h + 12,
            x + 16,
            h + 12,
            z - 4,
            signal,
          );
        }
        _plate(-45, 45, h + 22, h + 87, z - 4, ink);
        _face(-29, h + 73, 0, h + 48, -29, h + 57, 0, h + 32, z - 5, mint);
        _face(0, h + 48, 29, h + 73, 0, h + 32, 29, h + 57, z - 5, mint);
      case PassageKind.iris:
        // The ribbed intake extends into the water, so the bore remains
        // readable from an off-centre approach.
        for (final s in [-1.0, 1.0]) {
          final edge = s < 0 ? left : right;
          _plate(s * radius, edge, -12, 313, z + 8, ink);
          for (var u = radius; u < edge.abs(); u += 56) {
            _plate(s * u, s * (u + 49), -16, 300, z + 4, steel);
            for (var k = 0; k < 8; k++) {
              _plate(
                s * u,
                s * (u + 50),
                k * 38 + 5,
                k * 38 + 13,
                z + 1,
                frost,
                light: .35,
              );
            }
            _spar(s * u, -5, 320, z - 3, 7);
          }
        }
        const count = 36;
        for (var i = 0; i < count; i++) {
          final a = i * 2 * math.pi / count, b = (i + 1) * 2 * math.pi / count;
          final u = radius * math.cos(a), v = 118 * math.sin(a);
          final w = radius * math.cos(b), q = 118 * math.sin(b);
          void rim(double r, double t, double at, int color) {
            _face(
              u * r,
              153 + v * r,
              w * r,
              153 + q * r,
              u * t,
              153 + v * t,
              w * t,
              153 + q * t,
              at,
              color,
              light: .74,
            );
          }

          _face(
            u,
            153 + v,
            w,
            153 + q,
            u,
            153 + v,
            w,
            153 + q,
            depth,
            ink,
            back: z,
            light: i.isEven ? 2.2 : 1.45,
          );
          rim(1.36, 1.83, z + 4, i.isEven ? 0xff274757 : ink);
          rim(1.46, 1.62, z + 2, i % 3 == 0 ? 0xffa17850 : steel);
          rim(1.66, 1.73, z + 1, i % 3 == 0 ? 0xffbc663c : 0xff467582);
          rim(1.76, 1.8, z, frost);
          rim(1.18, 1.36, z, i % 3 == 0 ? frost : steel);
          rim(1.045, 1.18, z - 4, i.isEven ? ink : steel);
          rim(1, 1.045, z - 5, i % 6 == 0 ? signal : mint);
          if (i.isEven) rim(1.24, 1.29, z - 7, ink);
        }
      case PassageKind.jaws:
        for (final s in [-1.0, 1.0]) {
          final x = s * radius;
          final edge = s < 0 ? left : right;
          _plate(x, edge, -25, 240, z + 44, 0xff20373b);
          for (var u = radius + 64; u < edge.abs() + 32; u += 112) {
            for (var i = 0; i < 4; i++) {
              _outcrop(
                cx + s * (u + i * 11),
                y - depth + 15,
                bed + i * 78,
                74 + random.nextDouble() * 22,
              );
            }
          }
          _outcrop(cx + s * 192, y - depth - 20, bed + 270, 76);
          _outcrop(cx + s * 159, y - depth - 19, bed + 310, 56);
        }
        // Fossilised enamel follows the same curved profile as the opening.
        for (var j = 0; j < 18; j++) {
          final x = radius * (j / 9 - 1), xx = radius * ((j + 1) / 9 - 1);
          final mid = (x + xx) * .5;
          for (final up in [-1.0, 1.0]) {
            double rim(double dx) =>
                up > 0 ? pass.roof(pass.x + dx) : pass.sill(pass.x + dx);
            final a = rim(x), b = rim(xx), tip = rim(mid);
            final fang = up * (j.isEven ? 33 : 19 + random.nextDouble() * 10);
            _face(
              x,
              a + fang,
              xx,
              b + fang,
              x,
              a + up * 87,
              xx,
              b + up * 87,
              z + 7,
              0xff525e5a,
            );
            _face(
              x,
              a + fang,
              xx,
              b + fang,
              mid - 1,
              tip,
              mid + 1,
              tip,
              z,
              0xffcdd9b8,
              light: 1.15,
            );
            _face(
              mid,
              a + fang,
              xx,
              b + fang,
              mid,
              tip,
              mid + 1,
              tip,
              z - 1,
              0xff839b91,
            );
            _face(
              x,
              a + fang,
              xx,
              b + fang,
              x,
              a + up * 57,
              xx,
              b + up * 57,
              z - 3,
              0xff98b29d,
              light: .56,
            );
          }
        }
      default:
        break;
    }
  }
}
