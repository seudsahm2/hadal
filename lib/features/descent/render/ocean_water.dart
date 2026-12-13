// The v3 master ocean water volume (tools/bake_ocean_water.py) drawn in the
// race: Snell's window ceiling, volumetric god rays, caustic light on the
// seabed, depth veils, three layers of marine snow and rising bubbles.
//
// The designer tile (160 x 96 x 54 m) is chained along the course. Each layer
// is one textured, additive drawVertices call; vertices are mapped through
// the course curve like everything else, so the water bends with the track.
// Biome presets (tint, depth, god-ray strength, Snell's window, heat
// shimmer) come from the pack's integration manifest.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

import 'ship_model.dart' show TrackProjector;

/// One Beer-Lambert biome preset (ocean_water_integration_manifest.json).
class WaterPreset {
  const WaterPreset(this.name, this.r, this.g, this.b, this.depth, this.snell, this.godrays, [this.heat = 0]);
  final String name;
  final double r, g, b;

  /// 0 sunlit shallows .. 1 abyssal trench.
  final double depth;
  final bool snell;
  final double godrays;
  final double heat;

  static const List<WaterPreset> tiers = [
    WaterPreset('Sunlit Vortex Shelf', 0.16, 0.78, 0.86, 0.15, true, 0.42),
    WaterPreset('Volcanic Helix', 0.22, 0.42, 0.48, 0.45, false, 0.18, 0.65),
    WaterPreset('Spire Colonnade & Cascade', 0.18, 0.68, 0.84, 0.25, true, 0.38),
    WaterPreset('Cryogenic Frost-Shelf', 0.24, 0.74, 0.98, 0.40, true, 0.34),
    WaterPreset('Ancient Leviathan Graveyard', 0.14, 0.56, 0.68, 0.55, true, 0.30),
    WaterPreset('Midnight Void Slalom', 0.05, 0.22, 0.38, 0.92, false, 0.04),
    WaterPreset('Toxic Tanglewood Abyss', 0.10, 0.54, 0.44, 0.70, false, 0.16),
    WaterPreset('Magma-Rift Core & Lantern', 0.18, 0.26, 0.38, 0.85, false, 0.12, 0.85),
  ];

  /// Volcanic Helix as raced: the manifest's teal-grey tint turned the
  /// structures' molten seams olive under the absorption pass, so the
  /// volcanic ocean grades warm and smoky instead (the lava is the light).
  static const WaterPreset volcanic = WaterPreset('Volcanic Helix', 0.40, 0.29, 0.23, 0.45, false, 0.10, 0.65);

  /// Smoothly blended preset (biome transitions).
  static WaterPreset lerp(WaterPreset a, WaterPreset b, double t) => WaterPreset(
        b.name,
        a.r + (b.r - a.r) * t,
        a.g + (b.g - a.g) * t,
        a.b + (b.b - a.b) * t,
        a.depth + (b.depth - a.depth) * t,
        t < 0.5 ? a.snell : b.snell,
        a.godrays + (b.godrays - a.godrays) * t,
        a.heat + (b.heat - a.heat) * t,
      );
}

class _Layer {
  _Layer(this.name, this.pos, this.uv, this.idx, this.image, this.er, this.eg, this.eb, this.alpha)
      : out = Float32List(pos.length ~/ 3 * 2),
        tuv = Float32List(uv.length),
        col = Int32List(pos.length ~/ 3),
        ok = Uint8List(pos.length ~/ 3),
        tri = Uint16List(idx.length),
        paint = ui.Paint()
          ..blendMode = ui.BlendMode.plus
          ..filterQuality = ui.FilterQuality.low
          ..shader = ui.ImageShader(image, ui.TileMode.repeated, ui.TileMode.repeated,
              Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
  final String name;
  final Float32List pos; // model metres (x, y, z)
  final Float32List uv; // texture pixels
  final Uint16List idx;
  final ui.Image image;
  final double er, eg, eb, alpha;
  final Float32List out;
  final Float32List tuv;
  final Int32List col;
  final Uint8List ok;
  final Uint16List tri;
  final ui.Paint paint;
  bool get quads => name.startsWith('snow') || name == 'bubbles';
}

class OceanWater {
  OceanWater._(this._layers);

  static OceanWater? _instance;
  static Future<OceanWater>? _loading;
  static OceanWater? get instance => enabled ? _instance : null;

  /// Debug / A-B switch.
  static bool enabled = true;

  /// World units per metre (1 m ≈ 9.4 units, see the balance doc).
  static const double k = 9.4;

  /// The preset being drawn is a hot ocean (volcanic / magma).
  bool _warm = false;
  static const double tileM = 160, floorM = -4, heightM = 54;
  static double get tileLength => tileM * k;

  final List<_Layer> _layers;

  static Future<OceanWater> load() => _loading ??= _load().then((w) => _instance = w);

  static Future<OceanWater> _load() async {
    final meta = jsonDecode(await rootBundle.loadString('assets/ocean_water/water_layers.json')) as Map<String, dynamic>;
    final bin = (await rootBundle.load('assets/ocean_water/water_layers.bin')).buffer;
    final images = <String, ui.Image>{};
    final layers = <_Layer>[];
    for (final l in (meta['layers'] as List).cast<Map<String, dynamic>>()) {
      final tex = l['texture'] as String;
      if (!images.containsKey(tex)) {
        final data = await rootBundle.load('assets/ocean_water/$tex');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        images[tex] = (await codec.getNextFrame()).image;
      }
      final img = images[tex]!;
      List<int> span(String key) => (l[key] as List).cast<int>();
      final p = span('pos'), u = span('uv'), ix = span('idx');
      final uv = Float32List.fromList(Float32List.view(bin, u[0], u[1] ~/ 4));
      for (var i = 0; i < uv.length; i += 2) {
        uv[i] *= img.width;
        uv[i + 1] *= img.height;
      }
      final e = (l['emissive'] as List).cast<num>();
      layers.add(_Layer(
        l['name'] as String,
        Float32List.fromList(Float32List.view(bin, p[0], p[1] ~/ 4)),
        uv,
        Uint16List.fromList(Uint16List.view(bin, ix[0], ix[1] ~/ 2)),
        img,
        e[0].toDouble(),
        e[1].toDouble(),
        e[2].toDouble(),
        (l['alpha'] as num).toDouble(),
      ));
    }
    return OceanWater._(layers);
  }

  /// Layer brightness for a preset (additive: kept subtle, the lens shader
  /// adds the rest).
  double _gain(String name, WaterPreset p, double t) => switch (name) {
        'snell' => p.snell ? 1.1 * (1 - p.depth * 0.6) : 0.0,
        'godrays' => 3.2 * p.godrays * (0.8 + 0.2 * math.sin(t * 0.7)),
        'caustics' => 1.1 * (1 - p.depth * 0.8) * (0.8 + 0.2 * math.sin(t * 1.3)),
        'veils' => 0.35 + 0.25 * p.depth,
        'snow_near' => 0.95,
        'snow_mid' => 0.75,
        'snow_far' => 0.55,
        'bubbles' => 0.85,
        _ => 0.4,
      };

  /// Draws [groups] (`back`: ceiling, rays, veils · `floor`: caustics ·
  /// `front`: snow, bubbles) for the tiles in view from the camera.
  void draw(
    ui.Canvas canvas,
    TrackProjector cam, {
    required double camY,
    required double centerX,
    required double time,
    required WaterPreset preset,
    required Set<String> groups,
    required double drawDist,
    required double Function(double y) floorAt,
    required double fogDist,
  }) {
    final len = tileLength;
    final first = ((camY - 200) / len).floor();
    final last = ((camY + drawDist * 0.9) / len).floor();
    _warm = preset.heat >= 0.5;
    // Normalised biome tint (light colour), never fully dark.
    final mx = math.max(preset.r, math.max(preset.g, preset.b));
    final tr = 0.35 + 0.65 * preset.r / mx, tg = 0.35 + 0.65 * preset.g / mx, tb = 0.35 + 0.65 * preset.b / mx;
    for (final l in _layers) {
      final group = switch (l.name) {
        'caustics' => 'floor',
        'snell' || 'godrays' || 'veils' => 'back',
        _ => 'front',
      };
      if (!groups.contains(group)) continue;
      final gain = _gain(l.name, preset, time) * l.alpha;
      if (gain <= 0.01) continue;
      for (var tile = first; tile <= last; tile++) {
        // Phone budget: atmosphere for the camera's tile and the next one,
        // particles only in the camera's tile (fog hides the rest).
        if (tile > first + (group == 'front' ? 0 : 1)) break;
        _drawLayer(canvas, cam, l, tile * len, centerX, time, gain, tr, tg, tb, floorAt, fogDist);
      }
    }
  }

  void _drawLayer(ui.Canvas canvas, TrackProjector cam, _Layer l, double y0, double centerX, double t, double gain,
      double tr, double tg, double tb, double Function(double y) floorAt, double fogDist) {
    _project(cam, l, y0, centerX, t, gain, tr, tg, tb, floorAt, fogDist, l.out, l.col, l.ok, l.tuv);
    // Keep triangles whose three vertices projected.
    final idx = l.idx, tri = l.tri, ok = l.ok;
    var m = 0;
    for (var i = 0; i < idx.length; i += 3) {
      final a = idx[i], b = idx[i + 1], c = idx[i + 2];
      if (ok[a] == 0 || ok[b] == 0 || ok[c] == 0) continue;
      tri[m++] = a;
      tri[m++] = b;
      tri[m++] = c;
    }
    _emit(canvas, l, l.out, l.tuv, l.col, tri, m);
  }

  void _emit(ui.Canvas canvas, _Layer l, Float32List out, Float32List tuv, Int32List col, Uint16List tri, int m) {
    if (m == 0) return;
    final verts = ui.Vertices.raw(ui.VertexMode.triangles, out,
        textureCoordinates: tuv, colors: col, indices: Uint16List.sublistView(tri, 0, m));
    canvas.drawVertices(verts, ui.BlendMode.modulate, l.paint);
    verts.dispose();
  }

  void _project(TrackProjector cam, _Layer l, double y0, double centerX, double t, double gain, double tr, double tg,
      double tb, double Function(double y) floorAt, double fogDist, Float32List out, Int32List col, Uint8List ok,
      Float32List tuv) {
    final pos = l.pos;
    final n = pos.length ~/ 3;
    final base = floorAt(y0 + tileLength / 2);
    // Per-layer motion: snow sinks and sways, bubbles rise (wrapping in the
    // tile's water column), caustics scroll.
    final quads = l.quads;
    final rise = switch (l.name) {
      'bubbles' => 1.6,
      'snow_near' => -0.35,
      'snow_mid' => -0.22,
      'snow_far' => -0.12,
      _ => 0.0,
    };
    // Hot oceans: the pack's cyan light reads as ash and ember glow instead
    // (cyan over molten rock turned it olive).
    final er = _warm ? 0.95 : l.er, eg = _warm ? 0.70 : l.eg, eb = _warm ? 0.48 : l.eb;
    final cr = (er * tr * gain * 255).clamp(0.0, 255.0);
    final cg = (eg * tg * gain * 255).clamp(0.0, 255.0);
    final cb = (eb * tb * gain * 255).clamp(0.0, 255.0);
    var shiftH = 0.0;
    for (var v = 0; v < n; v++) {
      final mxm = pos[v * 3], mym = pos[v * 3 + 1], mzm = pos[v * 3 + 2];
      if (quads && v % 4 == 0 && rise != 0) {
        // Same wrap for the whole quad (no stretched particles at the seam).
        final h0 = mym - floorM + rise * t;
        final wrapped = ((h0 % (heightM - 6)) + (heightM - 6)) % (heightM - 6);
        shiftH = wrapped - (mym - floorM);
      }
      final sway = quads ? math.sin(t * 0.6 + mzm * 0.15) * 0.6 : 0.0;
      final x = centerX + (mxm + sway) * k;
      final y = y0 + mzm * k;
      var h = (mym - floorM + (quads ? shiftH : 0)) * k + base;
      if (l.name == 'caustics') h = (mym - floorM) * k * 0.2 + floorAt(y) + 3;
      if (!cam.project(x, y, h)) {
        ok[v] = 0;
        continue;
      }
      ok[v] = 1;
      out[v * 2] = cam.px;
      out[v * 2 + 1] = cam.py;
      // Fade with distance (fog) and very close to the lens (no smears).
      final dz = cam.dz;
      final f = (1 - dz / fogDist).clamp(0.0, 1.0) * ((dz - 30) / 120).clamp(0.0, 1.0);
      col[v] = 0xFF000000 | ((cr * f).round() << 16) | ((cg * f).round() << 8) | (cb * f).round();
    }
    // UVs (caustics scroll with the current).
    final uv = l.uv;
    if (l.name == 'caustics') {
      final du = t * 9.0, dv = t * 6.0;
      for (var i = 0; i < uv.length; i += 2) {
        tuv[i] = uv[i] + du;
        tuv[i + 1] = uv[i + 1] + dv;
      }
    } else {
      tuv.setAll(0, uv);
    }
  }

  // ------------------------------------------------ seabed caustics
  //
  // Drawn strip by strip inside the road pass (after each stretch of seabed,
  // before the objects standing on it), so rock and ships in front cover the
  // light instead of being painted over by it.

  late final _Layer? _caustics = _layers.where((l) => l.name == 'caustics').firstOrNull;
  late final (Uint16List, Float32List) _cSort = _sortCaustics();
  final List<(double, Float32List, Float32List, Int32List, Uint8List)> _cTiles = [];
  int _cTileN = 0;
  late final Uint16List _cTri = Uint16List(_cSort.$1.length);

  /// Caustic triangles sorted by centroid z (m along the tile).
  (Uint16List, Float32List) _sortCaustics() {
    final l = _caustics;
    if (l == null) return (Uint16List(0), Float32List(0));
    final n = l.idx.length ~/ 3;
    double cz(int t) =>
        (l.pos[l.idx[t * 3] * 3 + 2] + l.pos[l.idx[t * 3 + 1] * 3 + 2] + l.pos[l.idx[t * 3 + 2] * 3 + 2]) / 3;
    final order = List<int>.generate(n, (i) => i)..sort((a, b) => cz(a).compareTo(cz(b)));
    final out = Uint16List(l.idx.length);
    final zs = Float32List(n);
    for (var i = 0; i < n; i++) {
      final t = order[i];
      out[i * 3] = l.idx[t * 3];
      out[i * 3 + 1] = l.idx[t * 3 + 1];
      out[i * 3 + 2] = l.idx[t * 3 + 2];
      zs[i] = cz(t);
    }
    return (out, zs);
  }

  /// Projects the caustic sheets of the tiles in view (once per frame,
  /// before the road pass).
  void prepareFloor(
    TrackProjector cam, {
    required double camY,
    required double centerX,
    required double time,
    required WaterPreset preset,
    required double drawDist,
    required double Function(double y) floorAt,
    required double fogDist,
  }) {
    _cTileN = 0;
    final l = _caustics;
    if (l == null) return;
    final gain = _gain('caustics', preset, time) * l.alpha;
    if (gain <= 0.01) return;
    _warm = preset.heat >= 0.5;
    final mx = math.max(preset.r, math.max(preset.g, preset.b));
    final tr = 0.35 + 0.65 * preset.r / mx, tg = 0.35 + 0.65 * preset.g / mx, tb = 0.35 + 0.65 * preset.b / mx;
    final len = tileLength;
    final first = ((camY - 200) / len).floor();
    final last = ((camY + drawDist * 0.9) / len).floor();
    for (var tile = first; tile <= last && _cTileN < 2; tile++) {
      if (_cTiles.length <= _cTileN) {
        final nv = l.pos.length ~/ 3;
        _cTiles.add((0, Float32List(nv * 2), Float32List(nv * 2), Int32List(nv), Uint8List(nv)));
      }
      final b = _cTiles[_cTileN];
      _project(cam, l, tile * len, centerX, time, gain, tr, tg, tb, floorAt, fogDist, b.$2, b.$4, b.$5, b.$3);
      _cTiles[_cTileN] = (tile * len, b.$2, b.$3, b.$4, b.$5);
      _cTileN++;
    }
  }

  /// Draws the caustic triangles whose centroid lies in course range [ya, yb).
  void drawFloor(ui.Canvas canvas, double ya, double yb) {
    final l = _caustics;
    if (l == null || _cTileN == 0) return;
    final (sorted, zs) = _cSort;
    for (var i = 0; i < _cTileN; i++) {
      final (y0, out, tuv, col, ok) = _cTiles[i];
      final za = (ya - y0) / k, zb = (yb - y0) / k;
      if (zb < 0 || za > tileM) continue;
      var lo = 0, hi = zs.length;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (zs[mid] < za) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      var m = 0;
      for (var t = lo; t < zs.length && zs[t] < zb; t++) {
        final a = sorted[t * 3], b = sorted[t * 3 + 1], c = sorted[t * 3 + 2];
        if (ok[a] == 0 || ok[b] == 0 || ok[c] == 0) continue;
        _cTri[m++] = a;
        _cTri[m++] = b;
        _cTri[m++] = c;
      }
      _emit(canvas, l, out, tuv, col, _cTri, m);
    }
  }
}
