import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hadal/features/descent/render/descent_palette.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';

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

  /// 3D chase-cam bakes.
  late final ui.Image rockBright;
  late final ui.Image pillar;
  late final ui.Image gateBanner;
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

  bool _shelfOnly = false;

  static Future<DescentArt> load({bool shelfOnly = false}) async {
    final art = DescentArt._();
    final files = <String>{for (final s in ShipSpec.all) s.sprite};
    for (final f in files) {
      art.pods[f] = await loadAsset(f, 128);
    }
    if (shelfOnly) {
      art._shelfOnly = true;
      art.glow = _bakeGlow();
      for (final w in WeaponType.values) {
        art.weapons[w] = await loadAsset(w == WeaponType.bioluminescentSwarm
            ? 'proj_bioluminescent_swarm.png' : w.asset, 64);
      }
      return art;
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
      final file = w == WeaponType.bioluminescentSwarm
          ? 'proj_bioluminescent_swarm.png'
          : w.asset;
      final width = switch (w) {
        WeaponType.hydroShockNova => 256,
        _ => 64,
      };
      art.weapons[w] = await loadAsset(file, width);
    }
    art.glow = _bakeGlow();
    art.rockBright = _bakeBrightRock(art.rock);
    art.pillar = _bakePillar(art.rock);
    art.gateBanner = _bakeBanner('THE DESCENT');
    return art;
  }

  /// Brightened, slightly teal basalt so vertex-colour fog has headroom.
  static ui.Image _bakeBrightRock(ui.Image rock) {
    final rec = PictureRecorder();
    final c = Canvas(rec);
    c.drawImage(
      rock,
      Offset.zero,
      Paint()
        ..colorFilter = const ColorFilter.matrix([
          2.0,
          0,
          0,
          0,
          14,
          0,
          2.15,
          0,
          0,
          20,
          0,
          0,
          2.3,
          0,
          26,
          0,
          0,
          0,
          1,
          0,
        ]),
    );
    return rec.endRecording().toImageSync(rock.width, rock.height);
  }

  /// Tall jagged basalt column (pillars, gate towers) with side shading.
  static ui.Image _bakePillar(ui.Image rock) {
    const w = 128.0, h = 400.0;
    final rec = PictureRecorder();
    final c = Canvas(rec);
    final path = Path()..moveTo(30, h);
    for (var k = 0; k <= 10; k++) {
      final y = h - k * h / 10;
      path.lineTo(16 + hash01(k, 3) * 18 + k * 1.6, y);
    }
    path.quadraticBezierTo(64, -14, 112 - 16, 6);
    for (var k = 10; k >= 0; k--) {
      final y = h - k * h / 10;
      path.lineTo(112 - hash01(k, 9) * 18 - k * 1.6, y);
    }
    path.close();
    c.drawPath(
      path,
      Paint()
        ..shader = ImageShader(
          rock,
          TileMode.repeated,
          TileMode.repeated,
          Float64List.fromList([
            0.45,
            0,
            0,
            0,
            0,
            0.45,
            0,
            0,
            0,
            0,
            1,
            0,
            0,
            0,
            0,
            1,
          ]),
        ),
    );
    c.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(w, 0),
          const [
            Color(0xCC02070C),
            Color(0x00000000),
            Color(0x22B8F4FF),
            Color(0xDD02070C),
          ],
          const [0.0, 0.35, 0.55, 1.0],
        ),
    );
    c.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 0),
          const Offset(0, h),
          const [Color(0x00000000), Color(0x88000000)],
        ),
    );
    c.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0x556FE3FF),
    );
    return rec.endRecording().toImageSync(w.toInt(), h.toInt());
  }

  static ui.Image _bakeBanner(String text) {
    final style = GoogleFonts.exo2(fontSize: 64, letterSpacing: 4, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic);
    final stroke = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8
            ..color = const Color(0xFF3B1F00),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final fill = TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(color: const Color(0xFFFFD25A)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rec = PictureRecorder();
    final c = Canvas(rec);
    stroke.paint(c, const Offset(8, 6));
    fill.paint(c, const Offset(8, 6));
    return rec.endRecording().toImageSync(
      (fill.width + 16).ceil(),
      (fill.height + 12).ceil(),
    );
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
    if (_shelfOnly) {
      for (final i in weapons.values) {
        i.dispose();
      }
      glow.dispose();
      return;
    }
    for (final i in [
      ...weapons.values,
      mine,
      glow,
      rock,
      backdrop,
      crystal,
      cache,
      jelly,
      vent,
      kelp,
      eel,
      stingray,
      rockBright,
      pillar,
      gateBanner,
    ]) {
      i.dispose();
    }
  }

  // ------------------------------------------------------------ wall chunks

  /// Smooth organic edge through `pts` (quadratic through midpoints).
  static Path rockPath(
    double x,
    double y,
    double r,
    int seed, {
    double stretch = 1.15,
  }) {
    const n = 14;
    final pts = <Offset>[];
    for (var k = 0; k < n; k++) {
      final a = k / n * math.pi * 2;
      final rr = r * (0.82 + 0.3 * hash01(seed & 0xFFFF, k));
      pts.add(Offset(x + math.cos(a) * rr, y + math.sin(a) * rr * stretch));
    }
    final path = Path();
    final first = Offset(
      (pts[0].dx + pts[n - 1].dx) / 2,
      (pts[0].dy + pts[n - 1].dy) / 2,
    );
    path.moveTo(first.dx, first.dy);
    for (var k = 0; k < n; k++) {
      final p = pts[k];
      final q = pts[(k + 1) % n];
      path.quadraticBezierTo(p.dx, p.dy, (p.dx + q.dx) / 2, (p.dy + q.dy) / 2);
    }
    return path..close();
  }

  /// Textured boulder / pillar seen from above, lit from the upper left.
  void drawRock(
    Canvas c,
    double x,
    double y,
    double r,
    int seed,
    ZonePalette pal,
  ) {
    final path = rockPath(x, y, r, seed);
    c.drawOval(
      Rect.fromCenter(
        center: Offset(x + r * 0.35, y + r * 0.55),
        width: r * 2.6,
        height: r * 2.8,
      ),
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
            Color.lerp(
              pal.rim,
              const Color(0xFFFFFFFF),
              0.3,
            )!.withValues(alpha: 0.30),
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
