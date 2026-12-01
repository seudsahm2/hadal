import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:hadal/features/descent/render/descent_palette.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';

double hash01(int a, int b) {
  var h = (a * 374761393 + b * 668265263) & 0xFFFFFFFF;
  h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
  return ((h ^ (h >> 16)) & 0xFFFFFFFF) / 4294967296.0;
}

/// Loads painted assets at the size they are drawn and bakes the trench.
///
/// Trench geometry is baked once per 512 px chunk into a `ui.Picture` that
/// fills rock with the seamless basalt texture (HADAL v2 §6, §9).
class DescentArt {
  DescentArt._();

  static const double chunkHeight = 512.0;

  /// World px covered by one repeat of the basalt texture.
  static const double rockTileWorld = 190.0;

  final Map<String, ui.Image> pods = {};
  final Map<String, ui.Image> fauna = {};
  late final ui.Image mine;
  late final ui.Image glow;
  late final ui.Image rock;
  late final ui.Image backdrop;
  late final ui.Image crystal;
  late final ui.Image cache;
  late final ui.Image jelly;
  late final ui.Image vent;
  late final ui.Image kelp;
  late final ui.Image eel;
  late final ui.Image stingray;
  final Map<WeaponType, ui.Image> weapons = {};

  late final Paint rockPaint = Paint()
    ..filterQuality = FilterQuality.medium
    ..shader = ImageShader(
      rock,
      TileMode.repeated,
      TileMode.repeated,
      _scaleMatrix(rockTileWorld / rock.width),
    );

  static Float64List _scaleMatrix(double s, [double tx = 0, double ty = 0]) =>
      Float64List.fromList([s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, tx, ty, 0, 1]);

  static Future<ui.Image> loadAsset(String file, int width) async {
    final data = await rootBundle.load('assets/images/$file');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: width,
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  static const List<String> faunaNames = [
    'bg_sperm_whale',
    'bg_sperm_whale_b',
    'bg_hammerhead_shark',
    'bg_giant_oarfish',
    'bg_colossal_squid',
    'bg_abyssal_anglerfish',
  ];

  static Future<DescentArt> load() async {
    final art = DescentArt._();
    final files = <String>{for (final s in ShipSpec.all) s.sprite};
    for (final f in files) {
      art.pods[f] = await loadAsset(f, 128);
    }
    for (final f in faunaNames) {
      art.fauna[f] = await loadAsset('$f.png', 256);
    }
    art.mine = await loadAsset('emp_mine.png', 96);
    art.rock = await loadAsset('rock_basalt_tile.png', 512);
    art.backdrop = await loadAsset('bg_trench_backdrop.png', 360);
    art.crystal = await loadAsset('lumen_crystal.png', 96);
    art.cache = await loadAsset('supply_cache.png', 112);
    art.jelly = await loadAsset('glass_jelly.png', 144);
    art.vent = await loadAsset('thermal_vent.png', 256);
    art.kelp = await loadAsset('ent_bioluminescent_kelp.png', 256);
    art.eel = await loadAsset('ent_electric_gulper.png', 128);
    art.stingray = await loadAsset('ent_electric_stingray.png', 224);
    for (final w in WeaponType.values) {
      // Swarm bolts use the single-bolt sprite in flight (fan art is the icon).
      final file = w == WeaponType.bioluminescentSwarm ? 'proj_bioluminescent_swarm.png' : w.asset;
      final width = switch (w) {
        WeaponType.abyssalRailLance || WeaponType.cryoWakeCutter => 384,
        WeaponType.hydroShockNova => 256,
        _ => 64,
      };
      art.weapons[w] = await loadAsset(file, width);
    }
    art.glow = _bakeGlow();
    return art;
  }

  static ui.Image _bakeGlow() {
    const s = 64.0;
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final paint = Paint()
      ..shader = ui.Gradient.radial(
        const Offset(s / 2, s / 2),
        s / 2,
        const [
          Color(0xFFFFFFFF),
          Color(0x88FFFFFF),
          Color(0x22FFFFFF),
          Color(0x00FFFFFF),
        ],
        const [0.0, 0.25, 0.6, 1.0],
      );
    c.drawRect(const Rect.fromLTWH(0, 0, s, s), paint);
    return rec.endRecording().toImageSync(s.toInt(), s.toInt());
  }

  void dispose() {
    for (final i in [...pods.values, ...fauna.values]) {
      i.dispose();
    }
    for (final i in [...weapons.values, mine, glow, rock, backdrop, crystal, cache, jelly, vent, kelp, eel, stingray]) {
      i.dispose();
    }
  }

  // ------------------------------------------------------------ wall chunks

  /// Smooth organic edge through `pts` (quadratic through midpoints).
  static void _smooth(Path p, List<Offset> pts, {required bool move}) {
    if (pts.isEmpty) return;
    if (move) {
      p.moveTo(pts[0].dx, pts[0].dy);
    } else {
      p.lineTo(pts[0].dx, pts[0].dy);
    }
    for (var i = 1; i < pts.length - 1; i++) {
      final m = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2);
      p.quadraticBezierTo(pts[i].dx, pts[i].dy, m.dx, m.dy);
    }
    p.lineTo(pts.last.dx, pts.last.dy);
  }

  /// Soft contact shadow cast by rock onto the water (layered, no blur cost).
  static void _contactShadow(Canvas c, Path edge) {
    for (final (w, a) in const [(30.0, 0.07), (18.0, 0.09), (8.0, 0.12)]) {
      c.drawPath(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeJoin = StrokeJoin.round
          ..color = Color.fromRGBO(0, 0, 0, a),
      );
    }
  }

  ui.Picture buildWallChunk(TrenchTrack t, int ci) {
    final top = ci * chunkHeight;
    final bottom = top + chunkHeight;
    final y0 = top - 60;
    final y1 = bottom + 60;
    final rec = PictureRecorder();
    final c = Canvas(rec);
    c.clipRect(Rect.fromLTRB(-80, top, 470, bottom));
    final pal = ZonePalette.at((top + chunkHeight / 2) / t.finishY);

    final i0 = (y0 / TrenchTrack.rowStep).floor().clamp(0, t.left.length - 1);
    final i1 = (y1 / TrenchTrack.rowStep).ceil().clamp(0, t.left.length - 1);

    _drawWall(c, t.left, i0, i1, pal, side: -1);
    _drawWall(c, t.right, i0, i1, pal, side: 1);

    var start = -1;
    for (var i = i0; i <= i1 + 1; i++) {
      final has = i <= i1 && t.islandHalf[i] > 0.5;
      if (has && start < 0) start = i;
      if (!has && start >= 0) {
        _drawIsland(c, t, start, i - 1, pal);
        start = -1;
      }
    }

    for (final p in t.pillars) {
      if (p.y < y0 - 60 || p.y > y1 + 60) continue;
      drawRock(c, p.x, p.y, p.r, p.shapeSeed, pal);
    }
    return rec.endRecording();
  }

  void _drawWall(Canvas c, Float64List edge, int i0, int i1, ZonePalette pal, {required int side}) {
    const outer = 70.0;
    final w = TrenchTrack.center * 2;
    final pts = [
      for (var i = i0; i <= i1; i++) Offset(edge[i], i * TrenchTrack.rowStep),
    ];
    final edgePath = Path();
    _smooth(edgePath, pts, move: true);
    final body = Path()..moveTo(side < 0 ? -outer : w + outer, pts.first.dy);
    _smooth(body, pts, move: false);
    body
      ..lineTo(side < 0 ? -outer : w + outer, pts.last.dy)
      ..close();

    _contactShadow(c, edgePath);
    c.drawPath(body, rockPaint);

    // Depth shading: rock recedes into darkness away from the channel.
    var maxEdge = side < 0 ? 0.0 : w;
    for (final p in pts) {
      maxEdge = side < 0 ? math.max(maxEdge, p.dx) : math.min(maxEdge, p.dx);
    }
    final from = side < 0 ? 0.0 : w;
    c.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(from, 0),
          Offset(maxEdge, 0),
          [
            pal.wallDeep.withValues(alpha: 0.94),
            pal.wallDeep.withValues(alpha: 0.55),
            pal.wallFill.withValues(alpha: 0.18),
          ],
          const [0.0, 0.55, 1.0],
        ),
    );

    // Wet-rock highlight where the water light grazes the edge.
    c.drawPath(
      edgePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeJoin = StrokeJoin.round
        ..color = pal.rim.withValues(alpha: 0.07),
    );
    c.drawPath(
      edgePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round
        ..color = pal.rim.withValues(alpha: 0.22),
    );

    // Sparse bioluminescent lichen.
    final pts2 = <double>[];
    for (var i = i0; i <= i1; i++) {
      final h = hash01(i, side + 7);
      if (h > 0.16) continue;
      final depth = 4 + hash01(i, 11) * 26;
      pts2.addAll([edge[i] + side * depth, i * TrenchTrack.rowStep + hash01(5, i) * TrenchTrack.rowStep]);
    }
    final dots = Float32List.fromList(pts2);
    c.drawRawPoints(
      PointMode.points,
      dots,
      Paint()
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = pal.lichen.withValues(alpha: 0.14),
    );
    c.drawRawPoints(
      PointMode.points,
      dots,
      Paint()
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = pal.lichen.withValues(alpha: 0.8),
    );
  }

  void _drawIsland(Canvas c, TrenchTrack t, int a, int b, ZonePalette pal) {
    final leftPts = <Offset>[Offset(t.islandCx[a], a * TrenchTrack.rowStep - 8)];
    final rightPts = <Offset>[];
    for (var i = a; i <= b; i++) {
      final y = i * TrenchTrack.rowStep;
      leftPts.add(Offset(t.islandCx[i] - t.islandHalf[i], y));
      rightPts.add(Offset(t.islandCx[i] + t.islandHalf[i], y));
    }
    leftPts.add(Offset(t.islandCx[b], b * TrenchTrack.rowStep + 8));
    final body = Path();
    _smooth(body, leftPts, move: true);
    _smooth(body, rightPts.reversed.toList(), move: false);
    body.close();

    // Shade using the WHOLE island span so chunk borders never show a seam.
    final ya = a * TrenchTrack.rowStep;
    final span = t.islands.firstWhere(
      (isl) => ya >= isl.y0 - TrenchTrack.rowStep && ya <= isl.y1 + TrenchTrack.rowStep,
      orElse: () => IslandSpan(ya, b * TrenchTrack.rowStep, t.islandCx[a], 60),
    );
    final cy = (span.y0 + span.y1) / 2;
    final cx = span.cx;
    final halfLen = (span.y1 - span.y0) * 0.5;
    _contactShadow(c, body);
    c.drawPath(body, rockPaint);
    // Raised spine is lit, flanks fall into shadow.
    c.save();
    c.translate(cx, cy);
    c.scale(1, math.max(1.0, halfLen / 70));
    c.translate(-cx, -cy);
    c.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(cx, cy),
          80,
          [
            pal.wallFill.withValues(alpha: 0.05),
            pal.wallDeep.withValues(alpha: 0.35),
            pal.wallDeep.withValues(alpha: 0.65),
          ],
          const [0.0, 0.55, 1.0],
        ),
    );
    c.restore();
    c.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = pal.rim.withValues(alpha: 0.22),
    );
  }

  static Path rockPath(double x, double y, double r, int seed, {double stretch = 1.15}) {
    const n = 14;
    final pts = <Offset>[];
    for (var k = 0; k < n; k++) {
      final a = k / n * math.pi * 2;
      final rr = r * (0.82 + 0.3 * hash01(seed & 0xFFFF, k));
      pts.add(Offset(x + math.cos(a) * rr, y + math.sin(a) * rr * stretch));
    }
    final path = Path();
    final first = Offset((pts[0].dx + pts[n - 1].dx) / 2, (pts[0].dy + pts[n - 1].dy) / 2);
    path.moveTo(first.dx, first.dy);
    for (var k = 0; k < n; k++) {
      final p = pts[k];
      final q = pts[(k + 1) % n];
      path.quadraticBezierTo(p.dx, p.dy, (p.dx + q.dx) / 2, (p.dy + q.dy) / 2);
    }
    return path..close();
  }

  /// Textured boulder / pillar seen from above, lit from the upper left.
  void drawRock(Canvas c, double x, double y, double r, int seed, ZonePalette pal) {
    final path = rockPath(x, y, r, seed);
    c.drawOval(
      Rect.fromCenter(center: Offset(x + r * 0.35, y + r * 0.55), width: r * 2.6, height: r * 2.8),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(x + r * 0.35, y + r * 0.55),
          r * 1.4,
          [const Color(0x66000000), const Color(0x00000000)],
        ),
    );
    c.drawPath(path, rockPaint);
    c.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(x - r * 0.35, y - r * 0.4),
          r * 1.5,
          [
            Color.lerp(pal.rim, const Color(0xFFFFFFFF), 0.3)!.withValues(alpha: 0.30),
            pal.wallFill.withValues(alpha: 0.05),
            pal.wallDeep.withValues(alpha: 0.6),
          ],
          const [0.0, 0.45, 1.0],
        ),
    );
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = pal.rim.withValues(alpha: 0.4),
    );
  }
}
