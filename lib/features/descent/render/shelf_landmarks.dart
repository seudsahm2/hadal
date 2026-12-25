part of 'descent_game.dart';

typedef _SitePoint = (double, double, double);

/// Geometry in local track coordinates. Each 200-unit section owns its
/// scenery, so the renderer streams it in the same order as the floor.
extension _SunlitSites on _ShelfSection {
  void _quad(
    _ShelfBatch b,
    _SitePoint a,
    _SitePoint c,
    _SitePoint d,
    _SitePoint e,
    int color, [
    double u = 120,
    double v = 80,
  ]) {
    final k = b.rgb.length;
    b.point(a.$1, a.$2, a.$3, 0, 0, color);
    b.point(c.$1, c.$2, c.$3, u, 0, color);
    b.point(d.$1, d.$2, d.$3, 0, v, color);
    b.point(e.$1, e.$2, e.$3, u, v, color);
    b.face(k, k + 1, k + 2, k + 3);
  }

  void _slab(
    double x,
    double s,
    double z,
    double width,
    double depth,
    double height,
    int color, {
    bool steel = false,
  }) {
    final b = steel ? metal : stone;
    final l = x - width / 2,
        r = x + width / 2,
        f = s - depth / 2,
        k = s + depth / 2,
        h = z + height;
    final dark = _ShelfSection.lit(color, .53);
    _quad(b, (l, k, z), (r, k, z), (l, f, z), (r, f, z), dark, width, depth);
    _quad(
      b,
      (l, k, h),
      (r, k, h),
      (l, f, h),
      (r, f, h),
      _ShelfSection.lit(color, 1.25),
      width,
      depth,
    );
    _quad(
      b,
      (l, k, h),
      (l, f, h),
      (l, k, z),
      (l, f, z),
      _ShelfSection.lit(color, .77),
      depth,
      height,
    );
    _quad(b, (r, k, h), (r, f, h), (r, k, z), (r, f, z), dark, depth, height);
    _quad(b, (l, f, h), (r, f, h), (l, f, z), (r, f, z), color, width, height);
  }

  void _spire(double x, double s, double h, double r) {
    final lean = (rand() - .5) * 54;
    form(
      x,
      s,
      -24,
      r,
      r * 1.25,
      [
        (0, 1.16, 0),
        (h * .13, .87, 0),
        (h * .19, .90, 0),
        (h * .32, .68, lean),
        (h * .64, .62, lean),
        (h * .74, .50, lean - 12),
        (h * .82, .68, lean),
        (h * .91, .53, lean),
        (h, .36, lean + 12),
        (h + 17, 0, lean),
      ],
      0xff538888,
      sides: 9,
      rough: .18,
    );
    for (final t in [.19, .81, .96]) {
      final m = x + lean + (x > 0 ? -1 : 1) * r * .43;
      form(
        m,
        s - 14,
        h * t - 28,
        r * .41,
        r * .63,
        [(0, .71, 0), (12, 1, 0), (18, .81, 0), (29, 0, 0)],
        0xff83b572,
        rough: .21,
        sides: 7,
      );
    }
  }

  void _landmark(double p) {
    if (p > 39000 || p < 1850) _circuitDock(p);
    // Continuous bank up to the collision envelope. A broken pale lip
    // catches light at the inside of each turn.
    if (_ShelfSection.walled(p)) {
      for (final side in [-1.0, 1.0]) {
        final natural = p < 9700 || p > 20100;
        final bands = p > 15500
            ? 1
            : p > 9600
            ? 2
            : 4;
        for (var i = 0; i < bands; i++) {
          final z = i * 93.0 - 15;
          if (!natural && i == bands - 1) {
            _slab(side * 417, y + 100, z + 89, 81, 199, 13, 0xff99bdac);
            _slab(side * 460, y + 100, z + 103, 132, 183, 9, 0xff637976);
          }
          _SitePoint edge(double s, int n) {
            final u = math.sin(s * .009 + n * 2.7 + side);
            return (
              side * (381 + (natural ? (1 + u) * 22 : 4)),
              s,
              z + (n - i) * 93,
            );
          }

          _quad(
            stone,
            edge(y, i + 1),
            edge(y + 200, i + 1),
            edge(y, i),
            edge(y + 200, i),
            _ShelfSection.lit(
              natural ? 0xff53858a : 0xff6b9292,
              .6 + rand() * .41,
            ),
            250,
            130,
          );
        }
      }
    }
    // The rift is open to the sun along a broken slot far above the route.
    if (p >= 3100 && p < 5100) {
      for (final side in [-1.0, 1.0]) {
        final bias = math.cos(p * .005) * 49;
        final x = side * (615 + rand() * 35);
        final tip = side * (-280 - rand() * 105) + bias;
        form(
          x,
          y + 100,
          -30,
          162,
          204,
          [
            (0, 1, 0),
            (100, .84, 0),
            (212, .94, 0),
            (346, .82, 0),
            (410, .88, 0),
            (457, .92, -60 * side),
            (507, .74, tip * .63),
            (579, .7, tip),
            (685, .79, tip),
            (762, .35, tip),
            (785, 0, tip),
          ],
          0xff659292,
          sides: 10,
          rough: .12,
        );
      }
    }
    // Connected vaulted limestone tunnel with a lit opening at either end.
    if (p >= 6300 && p <= 7500) _vault(p);
    if (p == 10700 || p == 15100) {
      for (final side in [-1.0, 1.0]) {
        for (var step = 0; step < 10; step++) {
          _slab(
            side * (462 + step * 19),
            y + 100,
            -10,
            104,
            184,
            21 + step * 15,
            0xff9ac8b9,
          );
        }
      }
    }
    if (p == 13100) _aqueduct();
    if (p == 18100) _vessel();
    if (p == 17900 || p == 18500) _crawler(p == 17900 ? 1 : -1);
    if (p == 22100 || p == 26700) {
      for (final side in [-1.0, 1.0]) {
        _spire(589 * side, y + 95, 594, 128);
        _spire(482 * side, y + 40, 276, 53);
      }
    }
    if (p >= 33500 && p <= 37100) _skeleton(p);
  }

  /// The cave a guardian waits in, just outside the corridor: a hole in one
  /// tall rock with boulders fallen around it. Built from the back forward.
  void _den(double s, double side) {
    void rock(
      double x,
      double depth,
      double r,
      double h,
      int color, {
      double base = -26,
      double lean = 0,
    }) => form(
      side * x,
      s + depth,
      base,
      r,
      r * .8,
      [
        (0, 1.08, 0),
        (h * .28, .96, 0),
        (h * .5, 1, side * lean * .4),
        (h * .72, .8, side * lean),
        (h * .9, .5, side * lean),
        (h, 0, side * lean),
      ],
      color,
      rough: .2,
      sides: 9,
    );
    rock(605, 130, 185, 372, 0xff436f76, lean: 26);
    _quad(
      stone,
      (side * 396, s + 2, 170),
      (side * 566, s + 2, 196),
      (side * 396, s + 2, -26),
      (side * 566, s + 2, -26),
      0xff020a0f,
    );
    rock(592, -4, 47, 236, 0xff4f7f83, lean: 8);
    rock(400, 4, 24, 212, 0xff4f7f83, lean: 12);
    // Slabs that broke off over the entrance and at its foot.
    rock(466, 0, 66, 78, 0xff5c8c88, base: 148, lean: -8);
    rock(544, -2, 62, 88, 0xff527f82, base: 160, lean: 10);
    rock(566, -46, 40, 58, 0xff6d9a86);
    rock(424, -34, 24, 34, 0xff6d9a86);
  }

  // Moored timing structure at the shared start/finish plane. Panels
  // and the sequenced lamps are painted separately in race order.
  void _circuitDock(double p) {
    const steel = 0xff233c50,
        enamel = 0xff80b6bf,
        black = 0xff0a2134,
        white = 0xffd9f9f0,
        ice = 0xff5ef8dc,
        coral = 0xffff7044;
    void box(
      double x,
      double at,
      double z,
      double w,
      double d,
      double h,
      int c,
    ) => _slab(x, at, z, w, d, h, c, steel: true);
    final s = y + 100;
    for (final side in [-1.0, 1.0]) {
      // Runway light strips, low breakwater and alternating marshal stations.
      final x = side * 398;
      box(x, s, -18, 32, 201, 59, steel);
      box(x, s, 41, 33, 193, 5, enamel);
      box(x, s, 46, 13, 144, 4, ice);
      if (p.toInt() % 400 == 100) {
        box(side * 460, s, -12, 118, 117, 75, black);
        box(side * 460, s, 60, 93, 104, 42, steel);
        box(side * 447, s, 97, 78, 101, 8, coral);
        box(side * 443, s, 105, 27, 45, 115, enamel);
        box(side * 443, s, 218, 36, 53, 12, white);
        box(side * 443, s, 231, 26, 39, 16, ice);
        box(side * 443, s, 246, 9, 9, 56, black);
      }
      // Forward chevrons set into the sand beside each racing lane.
      for (final dx in [251.0, 285.0]) {
        final u = side * dx;
        _quad(
          metal,
          (u - 9, s - 53, 4),
          (u + 9, s - 53, 4),
          (u - side * 25, s + 25, 4),
          (u - side * 7, s + 25, 4),
          dx == 251 ? ice : enamel,
        );
      }
    }
    if (p >= 1050 && p < 1700 || p > 39800 && p < 40700) {
      // Braced outriggers and a floating strip of lit observation windows.
      for (final side in [-1.0, 1.0]) {
        box(side * 620, s, 146, 164, 201, 87, black);
        box(side * 620, s, 226, 177, 201, 9, enamel);
        box(side * 620, s, 149, 185, 201, 7, steel);
        for (var j = 0; j < 4; j++) {
          box(
            side * 536,
            s - 75 + j * 50,
            169,
            8,
            40,
            35,
            j == 2 ? enamel : 0xff5fb7c0,
          );
        }
        _quad(
          metal,
          (side * 585, s, 150),
          (side * 622, s, 150),
          (side * 459, s, 62),
          (side * 482, s, 62),
          steel,
        );
      }
    }
    if (p != 900) return;
    final line = y + 50;
    for (final side in [-1.0, 1.0]) {
      final x = side * 428;
      box(x, line, -28, 123, 154, 90, black);
      for (var j = 0; j < 3; j++) {
        box(x, line - 80, 11 + j * 12.0, 95, 7, 5, steel);
      }
      box(x, line, 57, 112, 142, 27, coral);
      box(x, line, 84, 88, 108, 363, steel);
      box(x - side * 38, line, 74, 13, 121, 370, enamel);
      box(x - side * 45, line - 63, 86, 7, 8, 264, ice);
      for (var i = 0; i < 5; i++) {
        box(x, line - 61, 111 + 46.0 * i, 56, 13, 29, black);
        box(x, line - 70, 114 + 46.0 * i, 42, 6, 4, white);
      }
      box(x, line, 345, 126, 127, 68, black);
      box(x, line, 408, 128, 136, 13, coral);
      box(x, line, 420, 104, 106, 42, steel);
      box(x, line, 460, 76, 76, 9, white);
      box(x, line, 468, 15, 20, 70, black);
      box(x, line, 534, 20, 24, 9, coral);
      _quad(
        metal,
        (x, line - 67, 319),
        (x, line - 67, 353),
        (side * 295, line - 67, 391),
        (side * 295, line - 67, 420),
        enamel,
      );
    }
    box(0, line, 363, 788, 91, 85, black);
    box(0, line, 448, 820, 98, 8, enamel);
    box(0, line, 355, 780, 97, 9, steel);
    box(0, line - 51, 363, 756, 8, 5, ice);
    for (var j = 0; j < 16; j++) {
      final x = -383 + j * 48.0;
      final z = j.isEven ? 455.0 : 481.0;
      _quad(
        metal,
        (x, line - 29, z),
        (x + 9, line - 29, z),
        (x + 47, line - 29, 936 - z),
        (x + 56, line - 29, 936 - z),
        enamel,
      );
    }
    box(0, line, 480, 807, 31, 6, steel);
    // Two alternating rows are exactly on the timing line.
    for (var j = 0; j < 32; j++) {
      for (var k = 0; k < 2; k++) {
        final x = -380 + j * 23.75, at = line + (k - 1) * 23.75;
        _quad(
          metal,
          (x, at, 6),
          (x + 23.75, at, 6),
          (x, at + 23.75, 6),
          (x + 23.75, at + 23.75, 6),
          (j + k).isEven ? white : black,
        );
      }
    }
  }

  void _vault(double p) {
    // Sample the same boundary ring in both neighbours. Even the UVs agree.
    _SitePoint ring(double s, int i) {
      final t = i * math.pi / 24;
      final u = math.cos(t), v = math.sin(t);
      final n =
          math.sin(7 * t + s * .009) * 13 +
          math.sin(15 * t - s * .018) * 8 +
          math.cos(s * .022) * 8;
      final z = math.min(1.0, v * 2.55);
      return (u * (482 + n), s, -25 + 392 * z + 95 * v + n);
    }

    final start = stone.rgb.length;
    for (var row = 4; row >= 0; row--) {
      final s = y + 50 * row;
      for (var i = 0; i <= 24; i++) {
        final q = ring(s, i);
        final shade =
            .52 +
            .17 * math.cos(i * .7 + s * .014) +
            .12 * math.sin(i * 1.64 + s * .04) +
            .20 * _ShelfSection.sun(s);
        final col = _ShelfSection.lit(0xff588393, shade);
        final u = i < 3
            ? i * 175.0
            : i > 21
            ? 1800.0 + (i - 21) * 175
            : (i - 3) * 71.0 + 525;
        stone.point(q.$1, s, q.$3, u, s * 1.4, col);
        if (row < 4 && i > 0) {
          final k = start + (4 - row) * 25 + i;
          stone.face(k - 26, k - 25, k - 1, k);
        }
      }
    }
    if (p == 6300 || p == 7500) {
      final s = p == 6300 ? y : y + 200;
      _SitePoint outer(int i) {
        final q = ring(s, i);
        return (
          q.$1 * 1.45,
          s - 35 * math.sin(i * 2.37),
          q.$3 * 1.38 + 31 * math.sin(i * 1.5),
        );
      }

      for (var i = 0; i < 24; i++) {
        _quad(
          stone,
          outer(i),
          outer(i + 1),
          ring(s, i),
          ring(s, i + 1),
          _ShelfSection.lit(0xff82aba3, .62 + rand() * .48),
          100,
          242,
        );
      }
    }
  }

  void _aqueduct() {
    final s = y + 104;
    for (final side in [-1.0, 1.0]) {
      _slab(side * 523, s, -18, 207, 234, 336, 0xff668b85);
      column(side * 483, s - 94, 294, 51);
      _slab(side * 525, s, 324, 241, 256, 27, 0xffb3c9ae);
    }
    // Individual voussoirs, with the underside visible as the racer passes.
    _SitePoint block(double a, double r, double d) => (
      (420 + 88 * r) * math.cos(a),
      s + d,
      347 + (77 + 78 * r) * math.sin(a),
    );
    for (var j = 0; j < 23; j++) {
      final a = j * math.pi / 23, b = (j + 1) * math.pi / 23;
      final face = _ShelfSection.lit(0xffbad0b3, .69 + rand() * .26);
      final f = j == 11 ? -145.0 : -115.0 - rand() * 5;
      _quad(
        stone,
        block(a, 0, f),
        block(b, 0, f),
        block(a, 0, 115),
        block(b, 0, 115),
        0xff315662,
        80,
        228,
      );
      _quad(
        stone,
        block(a, 1, f),
        block(b, 1, f),
        block(a, 0, f),
        block(b, 0, f),
        face,
        65,
        89,
      );
    }
    _slab(0, s, 496, 1280, 255, 24, 0xff82a495);
    for (var j = -5; j <= 5; j++) {
      _slab(j * 117.0, s, 517, 38, 144, 98, 0xff70948d);
    }
    _slab(0, s, 615, 1280, 164, 26, 0xff92bab0);
    for (var j = -4; j <= 4; j++) {
      _slab(j * 141.0, s - 127, 502, 135, 15, 11, 0xffc3ceb3);
    }
  }

  // A research tender moored across the trench. No hoist line hangs into
  // the racing volume. The lamps are soft light volumes, never colliders.
  void _vessel() {
    final s = y + 81;
    void deck(
      double x,
      double z,
      double w,
      double h,
      int color, [
      double offset = 0,
      double depth = 160,
    ]) => _slab(x, s + offset, z, w, depth, h, color, steel: true);
    const navy = 0xff173346,
        teal = 0xff326273,
        white = 0xff8cafb4,
        rust = 0xffe37b43;
    for (final d in [-1.0, 1.0]) {
      deck(479 * d, 15, 6, 469, navy, 16, 6);
      deck(498 * d, 15, 3, 455, teal, 16, 6);
    }
    _quad(
      metal,
      (-516, s - 95, 467),
      (539, s - 95, 467),
      (-465, s - 52, 410),
      (404, s - 52, 410),
      navy,
    );
    _quad(
      metal,
      (-465, s - 52, 410),
      (404, s - 52, 410),
      (-465, s + 86, 410),
      (404, s + 86, 410),
      0xff091b2b,
    );
    _quad(
      metal,
      (-516, s - 95, 467),
      (539, s - 95, 467),
      (-539, s - 94, 527),
      (625, s - 94, 538),
      teal,
    );
    deck(22, 512, 1130, 10, rust, -96, 5);
    deck(-133, 528, 508, 40, white);
    deck(-220, 568, 322, 55, 0xffb6d6cd);
    deck(-236, 619, 344, 10, navy);
    deck(-223, 624, 13, 69, white);
    deck(-218, 666, 119, 5, navy);
    for (var j = 0; j < 10; j++) {
      deck(-358 + j * 30, 591, 23, 20, navy, -85, 14);
    }
    // Open deck rails, inspection hatches and a cable-stayed boom.
    for (final side in [-1.0, 1.0]) {
      final start = side < 0 ? -526.0 : 124.0;
      final n = side < 0 ? 5 : 16;
      deck(start + 13 * n, 552, 26.0 * n, 3, white, -91, 4);
      for (var i = 0; i <= n; i++) {
        deck(start + 26 * i, 528, 3, 26, white, -91, 4);
      }
    }
    for (var j = 0; j < 6; j++) {
      deck(-326 + j * 77, 537, 29, 27, teal, -84, 5);
      deck(-326 + j * 77, 551, 19, 8, navy, -88, 6);
    }
    _quad(
      metal,
      (230, s, 692),
      (230, s, 696),
      (468, s, 583),
      (468, s, 587),
      navy,
    );
    deck(230, 630, 6, 65, navy);
    for (var j = 0; j < 23; j++) {
      deck(-486 + j * 44, 485, 14, 13, navy, -98, 11);
    }
    deck(240, 528, 55, 112, rust);
    _quad(
      metal,
      (210, s, 619),
      (251, s, 646),
      (474, s, 560),
      (470, s, 587),
      rust,
    );
    deck(470, 529, 5, 38, navy);
    for (final x in [-365.0, -160.0, 160.0, 365.0]) {
      deck(x, 402, 51, 15, 0xffbaffff, -30, 40);
      for (var i = -4; i <= 4; i++) {
        final f = i / 4;
        final k = metal.rgb.length;
        final alpha = (170 * math.pow(1 - f.abs(), 1.6)).round();
        metal.point(x + f * 31, s - 55, 402, 0, 0, (alpha << 24) | 0xd8ffff);
        metal.point(
          x + f * 89,
          s - 55,
          303,
          0,
          0,
          ((alpha ~/ 3) << 24) | 0x9cefff,
        );
        metal.point(x + f * 232, s - 63, 8, 0, 0, 0x0018ecff);
        if (i > -4) {
          metal.face(k - 3, k - 2, k, k + 1);
          metal.face(k - 2, k - 1, k + 1, k + 2);
        }
      }
    }
  }

  void _crawler(double side) {
    final s = y + 80;
    void box(
      double x,
      double z,
      double w,
      double h,
      int color, [
      double front = 0,
      double deep = 119,
    ]) => _slab(side * x, s + front, z, w, deep, h, color, steel: true);
    const yellow = 0xffd58c40, gray = 0xff294455, black = 0xff0b2333;
    box(504, 36, 188, 29, gray);
    for (final pos in [449.0, 561.0]) {
      box(pos, -10, 63, 58, black, 0, 173);
      for (var k = 0; k < 5; k++) {
        box(pos, k * 11, 62, 5, gray, -88, 6);
      }
      box(pos, 68, 26, 10, 0xffaffffd, -69, 14);
    }
    box(520, 64, 112, 65, yellow);
    box(534, 91, 61, 30, black, -62, 11);
    box(535, 124, 81, 9, gray);
    for (var i = 0; i < 5; i++) {
      box(485 + i * 6, 96, 3, 20, black, -67, 4);
    }
    box(559, 129, 5, 41, gray);
    box(559, 170, 9, 6, 0xfffc8847);
    _quad(
      metal,
      (side * 432, s - 72, 71),
      (side * 456, s - 72, 71),
      (side * 482, s - 72, 193),
      (side * 506, s - 72, 193),
      yellow,
    );
    _quad(
      metal,
      (side * 482, s - 76, 193),
      (side * 503, s - 76, 183),
      (side * 597, s - 105, 96),
      (side * 608, s - 105, 73),
      gray,
    );
    box(492, 177, 22, 17, black, -82, 13);
    box(595, 68, 32, 20, yellow, -108, 20);
    box(587, 36, 6, 33, gray, -111, 6);
    box(603, 36, 6, 33, gray, -111, 6);
  }

  void _skeleton(double p) {
    final s = y + 100;
    final t = (p - 35300) / 1950;
    final spread = 1 - t * t;
    final apex = 421 + spread * 96;
    // A ridge of vertebrae with pairs of elliptical tapered ribs.
    form(
      0,
      s,
      apex,
      39,
      135,
      [(0, .5, 0), (14, 1, 0), (30, .81, 0), (41, 0, 0)],
      0xff96afa6,
      rough: .09,
    );
    form(
      0,
      s,
      apex - 15,
      77,
      61,
      [
        (0, 0, 0),
        (6, .52, 0),
        (21, 1, 0),
        (43, .78, 0),
        (68, .36, 0),
        (94, 0, 0),
      ],
      0xffb9c6ac,
      rough: .16,
    );
    if (p.toInt() % 400 == 300) return;
    for (final side in [-1.0, 1.0]) {
      final base = stone.rgb.length;
      for (var j = 0; j <= 18; j++) {
        final a = j / 18 * math.pi * .56;
        final r = 9 + 24 * math.cos(a) + 8 * math.pow(math.sin(a * 3), 4);
        for (var k = 0; k <= 6; k++) {
          final b = k * math.pi / 3;
          final h = apex + 13;
          final x = side * math.sin(a) * (456 + spread * 53 + r * math.cos(b));
          final z =
              295 +
              math.cos(a) * (h - 295 + r * math.cos(b)) -
              330 * math.pow(j / 18, 6);
          stone.point(
            x,
            s + math.sin(b) * r + (86 + 24 * side) * math.sin(a * 2),
            z,
            j * 35,
            k * 19,
            _ShelfSection.lit(
              0xffc3d5bc,
              .75 + .27 * math.cos(b) - .14 * math.sin(b),
            ),
          );
          if (j * k > 0) {
            final n = base + j * 7 + k;
            stone.face(n - 8, n - 7, n - 1, n);
          }
        }
      }
    }
  }
}
