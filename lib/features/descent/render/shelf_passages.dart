part of 'descent_game.dart';

/// A small, depth-sorted set piece. The central profile is the collision
/// section. The outer rings flare away from the opening on both sides.
class _PassageMesh {
  final ShelfPassage pass;
  final double y;
  final stone = _ShelfBatch(),
      details = _ShelfBatch(),
      shade = _ShelfBatch(),
      scree = _ShelfBatch();
  late final math.Random random = math.Random(6149 + pass.index * 417);
  late final double cx = pass.x - TrenchTrack.center;
  late final double radius = pass.half;
  late final double depth = pass.depth;
  late final double bed;
  _PassageMesh(this.pass, this.y, CourseCurve curve, TrenchTrack track) {
    bed = track.floorAt(y) - 32;
    if (pass.kind == PassageKind.arch) {
      _bridge(track);
      for (final sign in [-1.0, 1.0]) {
        final toe = cx + sign * radius;
        // Embedded ledges and rubble stay outside the navigable outline.
        for (var j = 0; j < 7; j++) {
          final r = 16 + random.nextDouble() * 33;
          final x = toe + sign * (r + 9 + j * 22);
          _outcrop(
            x,
            y - depth + random.nextDouble() * 31,
            bed - 6 + random.nextDouble() * 12,
            r,
          );
        }
        _shadow(toe + sign * 68, 161, 185);
      }
      _shadow(cx, radius * 1.35, 158);
    } else if (pass.split) {
      _pillar(cx, radius, 395, true);
    } else if (pass.kind != PassageKind.arcade) {
      _crossing(track);
    } else {
      for (final side in [-1.0, 1.0]) {
        final edge =
            (side < 0 ? track.leftAt(y) : track.rightAt(y)) -
            TrenchTrack.center;
        final width = (edge - cx).abs() - radius;
        final count = math.max(1, (width / 95).ceil());
        final r = math.max(34.0, width / (2 * count) + 3);
        for (var n = count - 1; n >= 0; n--) {
          final x = cx + side * (radius + r + n * (2 * r - 6));
          _pillar(x, r, 347 + random.nextDouble() * 64, pass.index >= 10);
        }
      }
    }
    if (pass.cue.isEmpty) {
      for (final side in [-1.0, 1.0]) {
        final dir = pass.split ? side : -side;
        final x = cx + side * radius;
        // Recessed reflective guide in the stone. The point faces open water.
        for (final h in [76.0, 104.0]) {
          for (final sign in [-1.0, 1.0]) {
            final k = details.rgb.length;
            for (final s in [0.0, 1.0]) {
              for (final w in [0.0, 1.0]) {
                details.point(
                  x - dir * (9 + 14 * s + 6 * w),
                  y - depth - 9,
                  h + sign * s * 12 + bed,
                  0,
                  0,
                  w == 0 ? 0xffaffff3 : 0xff3ccbbb,
                );
              }
            }
            details.face(k, k + 1, k + 2, k + 3);
          }
        }
      }
    }
    scree.closedFaces = scree.triangles.length;
    shade.freeze(curve);
    scree.freeze(curve);
    stone.freeze(curve);
    details.freeze(curve);
  }

  void _shadow(double x, double width, double length) {
    final k = shade.rgb.length;
    shade.point(x, y, bed + 1, 0, 0, 0xb5062029);
    for (var i = 0; i <= 12; i++) {
      final a = i * math.pi / 6;
      shade.point(
        x + width * math.cos(a),
        y + math.sin(a) * length,
        bed + 1,
        0,
        0,
        0x00051e22,
      );
      if (i > 0) shade.triangles.addAll([k, k + i, k + i + 1]);
    }
  }

  void _outcrop(double x, double s, double h, double r) {
    final phase = random.nextDouble() * 5;
    for (var j = 0; j < 4; j++) {
      for (var i = 0; i <= 7; i++) {
        final a = i * math.pi * 2 / 7;
        final size =
            r *
            const [.6, 1.0, .71, 0.0][j] *
            (1 + .22 * math.sin(phase + 3 * a + j));
        final k = scree.rgb.length;
        final u = math.cos(a) * size, v = math.sin(a) * size;
        final hh =
            h +
            r * (const [-.92, -.14, .41, .53][j] + .14 * math.cos(a + phase));
        scree.point(
          x + u,
          s + v * .74,
          hh,
          phase * 90 + i * r * .59,
          320 - hh * 1.35,
          _ShelfSection.lit(
            j < 2 ? 0xff618990 : 0xff719582,
            .51 + .19 * j - .17 * math.cos(a),
          ),
        );
        if (j > 0 && i > 0) scree.face(k - 9, k - 8, k - 1, k);
      }
    }
  }

  void _bridge(TrenchTrack track) {
    // Continuous arch intrados, with broken shelves above and sediment
    // accumulating at the feet. UVs follow the rock across each fracture.
    const n = 16;
    final profile = <(double, double)>[];
    for (var j = 0; j <= 6; j++) {
      profile.add((-radius, -22 + (pass.top - 40) * j / 6));
    }
    for (var j = 1; j < n; j++) {
      final u = 2 * j / n - 1;
      profile.add((u * radius, pass.roof(pass.x + radius * u)));
    }
    for (var j = 6; j >= 0; j--) {
      profile.add((radius, -22 + (pass.top - 40) * j / 6));
    }
    final tint = pass.index >= 10 ? 0xff68949d : 0xff74a4ac;
    final seed = random.nextDouble() * 9;
    final width = profile.length;
    for (var row = 0; row < 8; row++) {
      for (var i = 0; i < width; i++) {
        final (x, h) = profile[i];
        final u = i / (width - 1);
        final bump = math.sin(seed + u * 14) * 12 + math.sin(u * 39 + seed) * 8;
        final wall = (x / radius).clamp(-1.0, 1.0);
        final up = (1 - wall.abs() * .8).clamp(0.0, 1.0);
        final d = const [22.0, 0.0, 9.0, 26.0, 67.0, 109.0, 156.0, 194.0][row];
        final offset =
            d + (row == 1 ? 0.0 : bump * .48 + random.nextDouble() * 9);
        final edge = wall < 0 ? track.leftAt(y) : track.rightAt(y);
        final apron = math.max(0.0, (edge - pass.x).abs() - radius - 124);
        final xx = x + wall * (offset + apron * math.max(0.0, (row - 3) / 4));
        final toe = (i == 0 || i == width - 1);
        final hh = toe
            ? bed - 35
            : h +
                  up * offset +
                  (row > 2 ? bump * 1.2 + random.nextDouble() * 18 : 0);
        final yy =
            const [1.0, .12, -.53, -.94, -.85, -.61, -.19, .59][row] * depth +
            (row == 1 ? 0 : random.nextDouble() * 21 - 10);
        final light = const [.49, .36, .48, .74, .8, .97, 1.11, .77][row];
        final f =
            light *
            (.95 - wall * .15 + random.nextDouble() * .23) *
            (.52 + .48 * ((hh - bed) / 138).clamp(0.0, 1.0));
        final k = stone.rgb.length;
        stone.point(
          cx + xx,
          y + yy,
          hh,
          xx * 2.05 + u * 152 + yy * .58,
          560 - hh * 1.8 + yy * .58,
          _ShelfSection.lit(tint, f),
        );
        if (row > 0 && i > 0) stone.face(k - width - 1, k - width, k - 1, k);
      }
    }
  }

  void _pillar(double x, double radius, double height, bool basalt) {
    final sides = basalt ? 10 : 16;
    final phase = random.nextDouble() * 6.28;
    final rows = basalt
        ? const <(double, double)>[
            (0, 1.04),
            (.13, .99),
            (.22, .94),
            (.38, 1),
            (.52, .94),
            (.68, .99),
            (.84, .95),
            (.98, .93),
            (1, 0),
          ]
        : const <(double, double)>[
            (0, 1),
            (.115, 1),
            (.13, .92),
            (.16, .92),
            (.17, .86),
            (.63, .85),
            (.65, .91),
            (.67, .85),
            (.84, .84),
            (.85, .93),
            (.9, .94),
            (.91, 1),
            (1, 1),
            (1, 0),
          ];
    final tint = basalt ? 0xff5a8a92 : 0xff99c1b8;
    _shadow(x, radius * 2.2, depth * 2.1);
    for (var i = 0; i < (basalt ? 5 : 2); i++) {
      _outcrop(
        x + radius * (random.nextDouble() - .5),
        y - depth * .77,
        i < 2 ? bed - 5 : height * (.18 + .16 * i),
        radius * (.33 + random.nextDouble() * .34),
      );
    }
    for (var j = 0; j < rows.length; j++) {
      final (level, scale) = rows[j];
      for (var i = 0; i <= sides; i++) {
        final a = i * math.pi * 2 / sides;
        final nx = math.cos(a), ny = math.sin(a);
        final bulge = basalt
            ? .063 * math.sin(3 * a + phase + j * .6)
            : i.isEven
            ? .025
            : -.025;
        final r = scale * (1 + bulge);
        final h =
            bed -
            16 +
            level * height +
            (basalt ? 10 * math.sin(a * 4 + phase + j) : 0);
        final f =
            (.79 - .35 * nx - .13 * ny + .16 * level) *
            (j == 0
                ? .44
                : !basalt && [2, 4, 7, 9].contains(j)
                ? .62
                : 1.0);
        final k = stone.rgb.length;
        stone.point(
          x + nx * radius * r,
          y + ny * depth * r,
          h,
          phase * 74 + radius * 5 * i / sides,
          531 - h * 1.7,
          _ShelfSection.lit(tint, f),
        );
        if (i > 0 && j > 0) stone.face(k - sides - 2, k - sides - 1, k - 1, k);
      }
    }
    stone.closedFaces = stone.triangles.length;
  }

  void draw(Canvas canvas, Cam3D camera, _ShelfOcean ocean) {
    final z = y - camera.y;
    // Let the chase camera follow the hull through the gate without
    // flashing the back of the stone across the whole display.
    final fade = ((z - 80) / 115).clamp(0.0, 1.0);
    if (fade <= 0) return;
    shade.draw(canvas, camera, ocean._plain, 0, 0, 2010, fade);
    stone.draw(canvas, camera, ocean.paints[0], 0, 0, 2460, fade);
    details.draw(
      canvas,
      camera,
      pass.cue.isEmpty ? ocean._plain : ocean.patina,
      0,
      0,
      2260,
      fade,
    );
    scree.draw(canvas, camera, ocean.paints[0], 0, 0, 1980, fade);
  }
}
