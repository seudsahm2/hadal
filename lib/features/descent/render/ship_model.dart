// Real-time 3D ship renderer for the glTF hull (assets/3d_models).
//
// A tiny software rasteriser front-end: glTF nodes are animated and transformed
// in Dart, lit per vertex, back-face culled, depth-sorted (bucket sort) and sent
// to the GPU as a single `drawVertices` call per ship. No platform 3D engine,
// no shaders, works on Skia and Impeller, ~6k vertices per ship.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

part 'painted_hull.dart';

/// Anything that can project a point in track space (x lateral, y along the
/// course, h altitude) to the screen. Results land in [px], [py], [ps]
/// (pixels per world unit) and [dz] (view depth).
abstract class TrackProjector {
  double get px;
  double get py;
  double get ps;
  double get dz;
  double get near;

  /// Camera position in the same track space (lighting / culling).
  double get camX;
  double get camY;
  double get camH;

  bool project(double x, double y, double h);

  /// Fast path for compact objects: an affine map from track space to
  /// camera space valid around track position [y0], written to [m] as three
  /// rows (X, Y, Z) of 4 coefficients. Screen = (cx + X·f/Z + shakeX,
  /// horizon + Y·f/Z + shakeY), depth Z. Returns false if unsupported.
  bool localAffine(double x0, double y0, Float64List m, {double h0 = 0});
  double get focal;
  double get cx;
  double get horizon;
  double get shakeX;
  double get shakeY;
}

/// Pinhole camera looking down +y (depth). Used by menu showcases.
class ModelCam implements TrackProjector {
  double x = 0;
  double y = 0;
  double h = 0;
  @override
  double focal = 500;
  @override
  double cx = 0;
  @override
  double horizon = 0;
  @override
  double shakeX = 0;
  @override
  double shakeY = 0;
  @override
  double near = 12;

  @override
  double px = 0;
  @override
  double py = 0;
  @override
  double ps = 0;
  @override
  double dz = 0;

  @override
  double get camX => x;
  @override
  double get camY => y;
  @override
  double get camH => h;

  @override
  bool localAffine(double x0, double y0, Float64List m, {double h0 = 0}) {
    // X = wx - x ; Y = h - wh ; Z = wy - y  (exact: no curve).
    m
      ..fillRange(0, 12, 0)
      ..[0] = 1
      ..[3] = -x
      ..[6] = -1
      ..[7] = h
      ..[9] = 1
      ..[11] = -y;
    return true;
  }

  @override
  bool project(double wx, double wy, double wh) {
    final d = wy - y;
    if (d < near) return false;
    dz = d;
    ps = focal / d;
    px = cx + (wx - x) * ps + shakeX;
    py = horizon + (h - wh) * ps + shakeY;
    return true;
  }
}

/// Where and how a ship sits in the world this frame.
class ShipPose {
  double x = 0;
  double y = 0;
  double h = 0;

  /// Nose toward +x (radians).
  double yaw = 0;

  /// Nose up (radians).
  double pitch = 0;

  /// Right wing down (radians).
  double roll = 0;

  /// World units per model unit.
  double scale = 6.5;

  /// Animation clock (seconds).
  double time = 0;
  bool boosting = false;
  bool firing = false;

  /// Extra stretch along the model's nose axis (tethers, trails).
  double stretchZ = 1;
}

/// Per-ship appearance.
class ShipLook {
  int accent = 0xFF6FE3FF;
  int hull = 0xFFC8D4E0;
  double alpha = 1;
  double flash = 0;
  int fog = 0xFF0A2030;
  double fogT = 0;
  bool silhouette = false;

  /// Cyan emissive parts take [accent] (team colour) - ships only.
  bool teamAccent = true;

  /// 0 everything lit (ships); 1 solid parts only; 2 designer `VFX_*`
  /// shells only, unlit and additive (glows, domes, whirlpools).
  int pass = 0;

  /// Brightness of the additive pass (stacked shells add up).
  double glowGain = 0.55;
}

class _Mat {
  _Mat(this.name);
  final String name;
  double r = 1, g = 1, b = 1, a = 1;
  double er = 0, eg = 0, eb = 0;
  bool textured = false;
  bool blend = false;
  bool doubleSided = false;
  // Small coplanar panels may request a sort offset in local model units.
  double relief = 0;
  bool satin = false;
  bool accent = false;
  bool fx = false;
  double metal = 0;
  double rough = 0.6;
  bool get emissive => er + eg + eb > 0.05;
}

class _Node {
  _Node(this.name);
  final String name;
  int mesh = -1;
  int parent = -1;
  List<int> children = const [];
  final Float64List t = Float64List(3);
  final Float64List r = Float64List.fromList([0, 0, 0, 1]);
  final Float64List s = Float64List.fromList([1, 1, 1]);
  Float64List? matrix;
  int group = 0; // 0 always, 1 hidden, 2 boost, 3 fire, 4 detail (LOD)
}

class _Channel {
  _Channel(this.node, this.path, this.times, this.values);
  final int node;
  final int path; // 0 T, 1 R, 2 S
  final Float32List times;
  final Float32List values;
}

class _Clip {
  _Clip(this.channels)
    : duration = channels.fold(
        0.0,
        (m, c) => math.max(m, c.times.isEmpty ? 0.0 : c.times.last.toDouble()),
      );
  final List<_Channel> channels;
  final double duration;
}

class _Inst {
  _Inst(
    this.node,
    this.mat,
    this.vStart,
    this.vCount,
    this.tStart,
    this.tCount,
  );
  final int node;
  final int mat;
  final int vStart;
  final int vCount;
  final int tStart;
  final int tCount;
}

/// A loaded, renderable ship model. One instance can draw any number of ships
/// per frame (draws are synchronous; buffers are reused).
class ShipModel {
  ShipModel._();

  static ShipModel? _instance;
  static Future<ShipModel>? _loading;

  /// The legacy v2 jet hull, loaded once.
  static ShipModel? get instance => _instance;
  static Future<ShipModel> load() => _loading ??= _load(
    'assets/3d_models/premium_cyber_fighter_jet_v3.glb',
  ).then((m) => _instance = m);

  static final Map<String, ShipModel> _byAsset = {};
  static final Map<String, Future<ShipModel>> _loadingByAsset = {};

  /// A model already loaded from [asset] (null until [loadAsset] completes).
  static ShipModel? cached(String asset) => _byAsset[asset];

  /// Loads (once) and caches the model at [asset].
  static Future<ShipModel> loadAsset(String asset) =>
      _loadingByAsset[asset] ??= _load(asset).then((m) => _byAsset[asset] = m);

  /// Bench switch for the linearised projection fast path.
  static bool useAffine = true;
  static const double affineMinDepth = 1000;

  static const double _texK =
      2.8; // atlas brightening; vertex colours divide it back out

  final List<_Mat> _mats = [];
  final List<_Node> _nodes = [];
  final List<int> _order = []; // parents before children
  final List<_Inst> _insts = [];
  final Map<String, _Clip> _clips = {};
  late ui.Image atlas;
  late Float32List _pos; // model-space xyz (per node-local)
  late Float32List _nrm;
  late Float32List _uv; // atlas pixels
  late Uint16List _tri;
  late Float32List _out; // screen xy
  late Int32List _col;
  late Float32List _dz;
  late Float32List _wn; // world normals
  late Float32List _wp; // world positions
  late Float32List _triD;
  late Int32List _triList;
  late Uint16List _idx;
  final Int32List _bucket = Int32List(257);
  late final ui.Paint _paint = ui.Paint()
    ..filterQuality = ui.FilterQuality.medium
    ..shader = ui.ImageShader(
      atlas,
      ui.TileMode.clamp,
      ui.TileMode.clamp,
      Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
    );
  late final ui.Paint _glowPaint = ui.Paint()
    ..blendMode = ui.BlendMode.plus
    ..shader = _paint.shader;

  // Per-frame node state.
  late List<Float64List> _lt, _lr, _ls; // animated local TRS
  late List<Float64List> _world; // 3x4 column-major affine, model space

  /// Length of the hull along its nose axis, in model units.
  double length = 11.8;

  /// Baked parts (power-ups): bounding-sphere centre and radius, model units.
  List<double> centre = const [0, 0, 0];
  double radius = 6;

  /// The legacy jet's rear exhausts (x, y, z) in model space.
  static const List<double> jetExhausts = [1.28, 0.34, -5.1, -1.28, 0.34, -5.1];

  /// Model-space engine glow positions (x, y, z triples): the hull's
  /// thruster/exhaust sockets at rest, or [jetExhausts] for the legacy jet.
  List<double> exhausts = jetExhausts;

  /// Rest-pose model-space position of every `Socket_*` node.
  final Map<String, List<double>> sockets = {};

  /// Per-vertex colour (baked v3 hulls); null = white.
  Float32List? _vcol;
  _Clip? _cruise;

  // ------------------------------------------------------------------ load

  static Future<ShipModel> _load(String asset) async {
    final data = await rootBundle.load(asset);
    return parse(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  }

  static Future<ShipModel> parse(Uint8List bytes) async {
    final bd = ByteData.sublistView(bytes);
    final jsonLen = bd.getUint32(12, Endian.little);
    final j =
        jsonDecode(utf8.decode(bytes.sublist(20, 20 + jsonLen)))
            as Map<String, dynamic>;
    final extras = j['extras'];
    final painted = extras is Map ? extras['painted'] as Map<String, dynamic>? : null;
    final m = painted == null ? ShipModel._() : PaintedHull._(painted);
    final bin = 20 + jsonLen + 8;
    final views = (j['bufferViews'] as List).cast<Map<String, dynamic>>();
    final accs = (j['accessors'] as List).cast<Map<String, dynamic>>();

    int compCount(String type) => switch (type) {
      'SCALAR' => 1,
      'VEC2' => 2,
      'VEC3' => 3,
      'VEC4' => 4,
      'MAT4' => 16,
      _ => 1,
    };

    Float32List readF(int ai) {
      final a = accs[ai];
      final v = views[a['bufferView'] as int];
      final n = compCount(a['type'] as String);
      final count = a['count'] as int;
      final stride = (v['byteStride'] as int?) ?? n * 4;
      final base =
          bin +
          ((v['byteOffset'] as int?) ?? 0) +
          ((a['byteOffset'] as int?) ?? 0);
      final out = Float32List(count * n);
      for (var i = 0; i < count; i++) {
        for (var c = 0; c < n; c++) {
          out[i * n + c] = bd.getFloat32(
            base + i * stride + c * 4,
            Endian.little,
          );
        }
      }
      return out;
    }

    List<int> readI(int ai) {
      final a = accs[ai];
      final v = views[a['bufferView'] as int];
      final count = a['count'] as int;
      final base =
          bin +
          ((v['byteOffset'] as int?) ?? 0) +
          ((a['byteOffset'] as int?) ?? 0);
      final ct = a['componentType'] as int;
      return List<int>.generate(
        count,
        (i) => switch (ct) {
          5121 => bd.getUint8(base + i),
          5123 => bd.getUint16(base + i * 2, Endian.little),
          _ => bd.getUint32(base + i * 4, Endian.little),
        },
      );
    }

    // Materials.
    for (final mj in (j['materials'] as List).cast<Map<String, dynamic>>()) {
      final mat = _Mat(mj['name'] as String? ?? '');
      final pbr =
          (mj['pbrMetallicRoughness'] as Map<String, dynamic>?) ?? const {};
      final bc =
          (pbr['baseColorFactor'] as List?)?.cast<num>() ?? const [1, 1, 1, 1];
      mat
        ..r = bc[0].toDouble()
        ..g = bc[1].toDouble()
        ..b = bc[2].toDouble()
        ..a = bc[3].toDouble()
        ..textured = pbr.containsKey('baseColorTexture')
        ..metal = (pbr['metallicFactor'] as num?)?.toDouble() ?? 1
        ..rough = (pbr['roughnessFactor'] as num?)?.toDouble() ?? 1
        ..blend = mj['alphaMode'] == 'BLEND'
        ..doubleSided = mj['doubleSided'] == true;
      final e = (mj['emissiveFactor'] as List?)?.cast<num>();
      if (e != null) {
        mat
          ..er = e[0].toDouble()
          ..eg = e[1].toDouble()
          ..eb = e[2].toDouble();
      }
      final n = mat.name;
      if (mj['extras'] case {'relief': num relief}) {
        mat.relief=relief.toDouble();
        mat.satin=true;
      }
      // Team-colour parts: the jet's neon/visor, and the v3 hulls' cyan
      // emissive strips (gold/amber/orange trims keep their designed colour).
      mat.accent =
          n.contains('Neon') ||
          n.contains('Visor') ||
          n.contains('CyanViolet') ||
          (n.startsWith('Emissive_') &&
              (n.contains('Cyan') || n.contains('Sonar') || n.contains('Electric')));
      mat.fx = n.startsWith('VFX_');
      m._mats.add(mat);
    }

    // A painted hull brings its sheet; the others get theirs brightened, with
    // a white patch below for untextured materials.
    const texS = _texS;
    ui.Image? tex;
    final images =
        (j['images'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final textures =
        (j['textures'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    if (textures.isNotEmpty) {
      final img = images[textures.first['source'] as int];
      final v = views[img['bufferView'] as int];
      final off = bin + ((v['byteOffset'] as int?) ?? 0);
      final size = painted == null ? texS.toInt() : null;
      final codec = await ui.instantiateImageCodec(
        bytes.sublist(off, off + (v['byteLength'] as int)),
        targetWidth: size,
        targetHeight: size,
      );
      tex = (await codec.getNextFrame()).image;
    }
    m.atlas = painted == null ? _brightened(tex) : tex!;
    const whiteU = texS / 2, whiteV = texS + 6;

    // Nodes.
    final nj = (j['nodes'] as List).cast<Map<String, dynamic>>();
    for (final n in nj) {
      final node = _Node(n['name'] as String? ?? '');
      node.mesh = (n['mesh'] as int?) ?? -1;
      node.children = ((n['children'] as List?) ?? const []).cast<int>();
      final t = (n['translation'] as List?)?.cast<num>();
      final r = (n['rotation'] as List?)?.cast<num>();
      final s = (n['scale'] as List?)?.cast<num>();
      final mx = (n['matrix'] as List?)?.cast<num>();
      if (t != null) {
        for (var k = 0; k < 3; k++) {
          node.t[k] = t[k].toDouble();
        }
      }
      if (r != null) {
        for (var k = 0; k < 4; k++) {
          node.r[k] = r[k].toDouble();
        }
      }
      if (s != null) {
        for (var k = 0; k < 3; k++) {
          node.s[k] = s[k].toDouble();
        }
      }
      if (mx != null) {
        node.matrix = Float64List.fromList(
          [
            mx[0],
            mx[1],
            mx[2],
            mx[4],
            mx[5],
            mx[6],
            mx[8],
            mx[9],
            mx[10],
            mx[12],
            mx[13],
            mx[14],
          ].map((e) => e.toDouble()).toList(),
        );
      }
      final name = node.name;
      if (name.startsWith('LandingGear') ||
          name.startsWith('Wheel') ||
          name.startsWith('Rim_') ||
          name.startsWith('Tire') ||
          name.startsWith('GearStrut')) {
        node.group = 1;
      } else if (name.startsWith('VFX_Boost')) {
        node.group = 2;
      } else if (name.startsWith('VFX_Fire')) {
        node.group = 3;
      } else if (name.startsWith('Pilot_Face') ||
          name.startsWith('Pilot_SuitLights') ||
          name.startsWith('Cockpit_HoloHUD') ||
          name.startsWith('Cockpit_Controls') ||
          name.startsWith('Mechanical') ||
          name.startsWith('Gatling_Barrels') ||
          name.startsWith('Light_Strobe') ||
          name.startsWith('Turbine_Front')) {
        node.group = 4;
      }
      m._nodes.add(node);
    }
    for (var i = 0; i < m._nodes.length; i++) {
      for (final ch in m._nodes[i].children) {
        m._nodes[ch].parent = i;
      }
    }
    // Hidden groups propagate to children (landing gear wheels etc.).
    void visit(int i, int inherited) {
      final n = m._nodes[i];
      if (inherited == 1) n.group = 1;
      m._order.add(i);
      for (final ch in n.children) {
        visit(ch, n.group == 1 ? 1 : 0);
      }
    }

    final scenes = (j['scenes'] as List?)?.cast<Map<String, dynamic>>();
    final roots = scenes != null && scenes.isNotEmpty
        ? (scenes[(j['scene'] as int?) ?? 0]['nodes'] as List).cast<int>()
        : [
            for (var i = 0; i < m._nodes.length; i++)
              if (m._nodes[i].parent < 0) i,
          ];
    for (final r in roots) {
      visit(r, 0);
    }

    // Geometry, concatenated per node instance.
    final meshes = (j['meshes'] as List).cast<Map<String, dynamic>>();
    final pos = <double>[], nrm = <double>[], uv = <double>[], vcol = <double>[];
    var anyColour = false;
    final tri = <int>[];
    for (final ni in m._order) {
      final node = m._nodes[ni];
      if (node.mesh < 0) continue;
      for (final p
          in (meshes[node.mesh]['primitives'] as List)
              .cast<Map<String, dynamic>>()) {
        final attrs = (p['attributes'] as Map).cast<String, int>();
        final pv = readF(attrs['POSITION']!);
        final count = pv.length ~/ 3;
        final nv = attrs['NORMAL'] != null
            ? readF(attrs['NORMAL']!)
            : Float32List(count * 3);
        final tv = attrs['TEXCOORD_0'] != null
            ? readF(attrs['TEXCOORD_0']!)
            : Float32List(count * 2);
        final matI = (p['material'] as int?) ?? 0;
        final mat = m._mats[matI];
        final vStart = pos.length ~/ 3;
        pos.addAll(pv);
        nrm.addAll(nv);
        final ci = attrs['COLOR_0'];
        if (ci != null) {
          anyColour = true;
          final cv = readF(ci);
          final cn = cv.length ~/ count;
          for (var i = 0; i < count; i++) {
            vcol
              ..add(cv[i * cn])
              ..add(cv[i * cn + 1])
              ..add(cv[i * cn + 2]);
          }
        } else {
          for (var i = 0; i < count * 3; i++) {
            vcol.add(1);
          }
        }
        for (var i = 0; i < count; i++) {
          if (painted != null) {
            uv
              ..add(tv[i * 2] * m.atlas.width)
              ..add(tv[i * 2 + 1] * m.atlas.height);
          } else if (mat.textured) {
            uv
              ..add(tv[i * 2].clamp(0.0, 1.0) * (texS - 1))
              ..add(tv[i * 2 + 1].clamp(0.0, 1.0) * (texS - 1));
          } else {
            uv
              ..add(whiteU)
              ..add(whiteV);
          }
        }
        final ind = p['indices'] != null
            ? readI(p['indices'] as int)
            : List<int>.generate(count, (i) => i);
        final tStart = tri.length ~/ 3;
        for (final k in ind) {
          tri.add(vStart + k);
        }
        m._insts.add(_Inst(ni, matI, vStart, count, tStart, ind.length ~/ 3));
        if (m is PaintedHull) {
          m._addPatch(p['extras'] as Map<String, dynamic>, ni, tStart, ind.length ~/ 3);
        }
      }
    }
    final vN = pos.length ~/ 3;
    assert(vN < 65535, 'ship model too large for 16-bit indices');
    final tN = tri.length ~/ 3;
    m
      .._pos = Float32List.fromList(pos)
      .._nrm = Float32List.fromList(nrm)
      .._uv = Float32List.fromList(uv)
      .._vcol = anyColour ? Float32List.fromList(vcol) : null
      .._tri = Uint16List.fromList(tri)
      .._out = Float32List(vN * 2)
      .._col = Int32List(vN)
      .._dz = Float32List(vN)
      .._wn = Float32List(vN * 3)
      .._wp = Float32List(vN * 3)
      .._triD = Float32List(tN)
      .._triList = Int32List(tN * 2)
      .._idx = Uint16List(tN * 3);

    // Animations.
    for (final aj
        in ((j['animations'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()) {
      final samplers = (aj['samplers'] as List).cast<Map<String, dynamic>>();
      final chans = <_Channel>[];
      for (final cj in (aj['channels'] as List).cast<Map<String, dynamic>>()) {
        final target = (cj['target'] as Map).cast<String, dynamic>();
        final path = switch (target['path']) {
          'translation' => 0,
          'rotation' => 1,
          'scale' => 2,
          _ => -1,
        };
        if (path < 0 || target['node'] == null) continue;
        final s = samplers[cj['sampler'] as int];
        chans.add(
          _Channel(
            target['node'] as int,
            path,
            readF(s['input'] as int),
            readF(s['output'] as int),
          ),
        );
      }
      m._clips[aj['name'] as String? ?? 'clip${m._clips.length}'] = _Clip(
        chans,
      );
    }

    final nn = m._nodes.length;
    m._lt = List.generate(nn, (i) => Float64List.fromList(m._nodes[i].t));
    m._lr = List.generate(nn, (i) => Float64List.fromList(m._nodes[i].r));
    m._ls = List.generate(nn, (i) => Float64List.fromList(m._nodes[i].s));
    m._world = List.generate(nn, (_) => Float64List(12));

    // Cruise loop: the jet's turbines, or a v3 hull's `Swim_*` clip.
    m._cruise =
        m._clips['Flight_Turbines_And_Boost'] ??
        m._clips.entries.where((e) => e.key.startsWith('Swim_')).firstOrNull?.value;

    // Baked v3 hulls carry their normalised length.
    if (extras is Map && extras['length'] is num) {
      m.length = (extras['length'] as num).toDouble();
    }
    if (extras is Map && extras['radius'] is num) {
      m.radius = (extras['radius'] as num).toDouble();
      m.length = m.radius * 2;
      m.centre = [for (final v in (extras['centre'] as List).cast<num>()) v.toDouble()];
    }

    // Rest-pose sockets (engine glows now; ability emitters in later parts).
    m._restPose();
    final ex = <double>[];
    for (var i = 0; i < nn; i++) {
      final name = m._nodes[i].name;
      if (!name.startsWith('Socket_')) continue;
      final w = m._world[i];
      final p = [w[9], w[10], w[11]];
      m.sockets[name] = p;
      if (name.contains('Thruster') || name.contains('Exhaust')) ex.addAll(p);
    }
    if (ex.isNotEmpty) m.exhausts = ex;
    if (m is PaintedHull) m._finish();
    return m;
  }

  void _restPose() {
    for (final i in _order) {
      final node = _nodes[i];
      final local = node.matrix ?? _trs(_nodes[i].t, _nodes[i].r, _nodes[i].s, _tmpL);
      if (node.parent < 0) {
        _world[i].setAll(0, local);
      } else {
        _mul(_world[node.parent], local, _world[i]);
      }
    }
  }

  // ------------------------------------------------------------- animate

  void _sample(_Clip clip, double t) {
    if (clip.duration <= 0) return;
    t = t % clip.duration;
    for (final ch in clip.channels) {
      final ts = ch.times;
      final n = ch.path == 1 ? 4 : 3;
      var k = 0;
      while (k < ts.length - 2 && ts[k + 1] < t) {
        k++;
      }
      final t0 = ts[k], t1 = ts[math.min(k + 1, ts.length - 1)];
      final f = t1 > t0 ? ((t - t0) / (t1 - t0)).clamp(0.0, 1.0) : 0.0;
      final k1 = math.min(k + 1, ts.length - 1);
      final dst = switch (ch.path) {
        0 => _lt[ch.node],
        1 => _lr[ch.node],
        _ => _ls[ch.node],
      };
      final v = ch.values;
      if (n == 4) {
        // nlerp along the shortest arc.
        var d = 0.0;
        for (var c = 0; c < 4; c++) {
          d += v[k * 4 + c] * v[k1 * 4 + c];
        }
        final sg = d < 0 ? -1.0 : 1.0;
        var len = 0.0;
        for (var c = 0; c < 4; c++) {
          final q = v[k * 4 + c] * (1 - f) + v[k1 * 4 + c] * sg * f;
          dst[c] = q;
          len += q * q;
        }
        len = math.sqrt(len);
        if (len > 0) {
          for (var c = 0; c < 4; c++) {
            dst[c] /= len;
          }
        }
      } else {
        for (var c = 0; c < 3; c++) {
          dst[c] = v[k * 3 + c] * (1 - f) + v[k1 * 3 + c] * f;
        }
      }
    }
  }

  void _evaluate(ShipPose pose) {
    for (var i = 0; i < _nodes.length; i++) {
      _lt[i].setAll(0, _nodes[i].t);
      _lr[i].setAll(0, _nodes[i].r);
      _ls[i].setAll(0, _nodes[i].s);
    }
    final flight = _cruise;
    if (flight != null) {
      _sample(flight, pose.time * (pose.boosting ? 2.2 : 1.0));
    }
    final fire = _clips['Combat_Blazing_GatlingFire'];
    if (fire != null && pose.firing) _sample(fire, pose.time * 1.4);

    for (final i in _order) {
      final node = _nodes[i];
      final w = _world[i];
      final local = node.matrix ?? _trs(_lt[i], _lr[i], _ls[i], _tmpL);
      if (node.parent < 0) {
        w.setAll(0, local);
      } else {
        _mul(_world[node.parent], local, w);
      }
    }
  }

  final Float64List _tmpL = Float64List(12);

  static Float64List _trs(
    Float64List t,
    Float64List q,
    Float64List s,
    Float64List o,
  ) {
    final x = q[0], y = q[1], z = q[2], w = q[3];
    o[0] = (1 - 2 * (y * y + z * z)) * s[0];
    o[1] = (2 * (x * y + z * w)) * s[0];
    o[2] = (2 * (x * z - y * w)) * s[0];
    o[3] = (2 * (x * y - z * w)) * s[1];
    o[4] = (1 - 2 * (x * x + z * z)) * s[1];
    o[5] = (2 * (y * z + x * w)) * s[1];
    o[6] = (2 * (x * z + y * w)) * s[2];
    o[7] = (2 * (y * z - x * w)) * s[2];
    o[8] = (1 - 2 * (x * x + y * y)) * s[2];
    o[9] = t[0];
    o[10] = t[1];
    o[11] = t[2];
    return o;
  }

  /// o = a * b (3x4 column-major affines). `o` must not alias `a` or `b`.
  static void _mul(Float64List a, Float64List b, Float64List o) {
    for (var c = 0; c < 4; c++) {
      final b0 = b[c * 3], b1 = b[c * 3 + 1], b2 = b[c * 3 + 2];
      for (var r = 0; r < 3; r++) {
        o[c * 3 + r] =
            a[r] * b0 + a[3 + r] * b1 + a[6 + r] * b2 + (c == 3 ? a[9 + r] : 0);
      }
    }
  }

  // ---------------------------------------------------------------- draw

  final Float64List _poseM = Float64List(12);
  final Float64List _m = Float64List(12);
  final Float64List _aff = Float64List(12); // track -> camera rows (X, Y, Z)
  final Float64List _cm = Float64List(12); // model -> camera rows

  /// o = A (rows: 3x4) * B (3x4 column-major affine) as rows.
  static void _mulAff(Float64List a, Float64List b, Float64List o) {
    for (var r = 0; r < 3; r++) {
      final a0 = a[r * 4], a1 = a[r * 4 + 1], a2 = a[r * 4 + 2], a3 = a[r * 4 + 3];
      for (var c = 0; c < 3; c++) {
        o[r * 4 + c] = a0 * b[c * 3] + a1 * b[c * 3 + 1] + a2 * b[c * 3 + 2];
      }
      o[r * 4 + 3] = a0 * b[9] + a1 * b[10] + a2 * b[11] + a3;
    }
  }

  static const double _texS = 256;

  static ui.Image _brightened(ui.Image? tex) {
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    if (tex != null) {
      c.drawImageRect(
        tex,
        ui.Rect.fromLTWH(0, 0, tex.width.toDouble(), tex.height.toDouble()),
        const ui.Rect.fromLTWH(0, 0, _texS, _texS + 2),
        ui.Paint()
          ..filterQuality = ui.FilterQuality.medium
          ..colorFilter = const ui.ColorFilter.matrix([
            _texK, 0, 0, 0, 0, //
            0, _texK, 0, 0, 0, //
            0, 0, _texK, 0, 0, //
            0, 0, 0, 1, 0, //
          ]),
      );
    }
    c.drawRect(
      const ui.Rect.fromLTWH(0, _texS + 2, _texS, 8),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    tex?.dispose();
    return rec.endRecording().toImageSync(_texS.toInt(), _texS.toInt() + 10);
  }

  /// Writes where the pose puts the model into [_poseM].
  Float64List _place(ShipPose pose) {
    // Pose matrix: world = T * Yaw * Pitch * Roll * Scale * Axis(model→world).
    // World components are (x, depth, h); model is (X right, Y up, Z nose).
    final cy = math.cos(pose.yaw), sy = math.sin(pose.yaw);
    final cp = math.cos(pose.pitch), sp = math.sin(pose.pitch);
    final cr = math.cos(pose.roll), sr = math.sin(pose.roll);
    // Basis vectors after roll → pitch → yaw, for model X, Y(up), Z(nose).
    // Start: X→(1,0,0) Y→(0,0,1) Z→(0,1,0) in (x, depth, h).
    // Roll about depth: x' = x cr + h sr ; h' = h cr − x sr.
    var xx = cr, xy = 0.0, xh = -sr; // model X
    var ux = sr, uy = 0.0, uh = cr; // model Y (up)
    var zx = 0.0, zy = 1.0, zh = 0.0; // model Z (nose)
    // Pitch about x: depth' = d cp − h sp ; h' = h cp + d sp.
    (xy, xh) = (xy * cp - xh * sp, xh * cp + xy * sp);
    (uy, uh) = (uy * cp - uh * sp, uh * cp + uy * sp);
    (zy, zh) = (zy * cp - zh * sp, zh * cp + zy * sp);
    // Yaw about h: x' = x cy + d sy ; d' = d cy − x sy.
    (xx, xy) = (xx * cy + xy * sy, xy * cy - xx * sy);
    (ux, uy) = (ux * cy + uy * sy, uy * cy - ux * sy);
    (zx, zy) = (zx * cy + zy * sy, zy * cy - zx * sy);
    final k = pose.scale;
    final kz = k * pose.stretchZ;
    return _poseM
      ..[0] = xx * k
      ..[1] = xy * k
      ..[2] = xh * k
      ..[3] = ux * k
      ..[4] = uy * k
      ..[5] = uh * k
      ..[6] = zx * kz
      ..[7] = zy * kz
      ..[8] = zh * kz
      ..[9] = pose.x
      ..[10] = pose.y
      ..[11] = pose.h;
  }

  /// Draws one ship. Returns false if it was too close to the camera to draw.
  bool draw(ui.Canvas canvas, TrackProjector cam, ShipPose pose, ShipLook look) {
    // Rough near/size checks on the ship centre.
    if (!cam.project(pose.x, pose.y, pose.h)) return false;
    final reach = length * 0.55 * pose.scale;
    if (cam.dz - reach < cam.near) return false;
    final pxLen = length * pose.scale * cam.ps;
    final detail = pxLen > 90;

    _evaluate(pose);

    final pm = _place(pose);

    // Lighting setup (world space).
    const lx = -0.36, ly = -0.42, lh = 0.83; // key: above, behind-left
    const l2x = 0.25, l2y = 0.92, l2h = 0.30; // warm Lantern fill from ahead
    final ar = ((look.accent >> 16) & 255) / 255,
        ag = ((look.accent >> 8) & 255) / 255,
        ab = (look.accent & 255) / 255;
    final hr = ((look.hull >> 16) & 255) / 255,
        hg = ((look.hull >> 8) & 255) / 255,
        hb = (look.hull & 255) / 255;
    final fr = ((look.fog >> 16) & 255) / 255,
        fgc = ((look.fog >> 8) & 255) / 255,
        fb = (look.fog & 255) / 255;
    final fogT = look.fogT.clamp(0.0, 1.0);
    final flash = look.flash.clamp(0.0, 1.0);

    final vcol = _vcol;
    // Linearised projection for objects far enough that the course's curve
    // across them stays under a pixel (test/cam_affine_test.dart).
    final aff = useAffine && cam.dz >= affineMinDepth && cam.localAffine(pose.x, pose.y, _aff, h0: pose.h);
    final fo = cam.focal, ccx = cam.cx + cam.shakeX, chz = cam.horizon + cam.shakeY;
    final near = cam.near;
    var triCount = 0;
    var dMin = double.infinity, dMax = -double.infinity;

    for (final inst in _insts) {
      final node = _nodes[inst.node];
      final g = node.group;
      if (g == 1) continue;
      if (g == 2 && !pose.boosting) continue;
      if (g == 3 && !pose.firing) continue;
      if (g == 4 && !detail) continue;
      final mat = _mats[inst.mat];
      if (look.pass == 1 && mat.fx) continue;
      if (look.pass == 2 && !mat.fx) continue;
      _mul(pm, _world[inst.node], _m);
      final m = _m;
      if (aff) _mulAff(_aff, m, _cm);
      final q = _cm;
      // Normal matrix ≈ rotation part (normalised per vertex).
      var br = mat.r, bg = mat.g, bb = mat.b;
      if (mat.textured) {
        br *= hr;
        bg *= hg;
        bb *= hb;
      }
      var er = mat.er, eg = mat.eg, eb = mat.eb;
      if (mat.accent && look.teamAccent) {
        br = ar;
        bg = ag;
        bb = ab;
        if (mat.emissive) {
          er = ar;
          eg = ag;
          eb = ab;
        }
      }
      final emissive = mat.emissive;
      final shin = 6 + (1 - mat.rough) * 60;
      final specK = mat.blend ? 0.9 : 0.25 + mat.metal * 0.75;
      final inv = mat.textured ? 1 / _texK : 1.0;
      final alpha = (mat.blend ? mat.a : 1.0) * look.alpha;
      final a8 = (alpha.clamp(0.0, 1.0) * 255).round();
      final glow = look.pass == 2;

      for (var v = inst.vStart, e = inst.vStart + inst.vCount; v < e; v++) {
        final px = _pos[v * 3], py = _pos[v * 3 + 1], pz = _pos[v * 3 + 2];
        final wx = m[0] * px + m[3] * py + m[6] * pz + m[9];
        final wy = m[1] * px + m[4] * py + m[7] * pz + m[10];
        final wh = m[2] * px + m[5] * py + m[8] * pz + m[11];
        if (aff) {
          final cz = q[8] * px + q[9] * py + q[10] * pz + q[11];
          if (cz < near) return false;
          final ps = fo / cz;
          _out[v * 2] = ccx + (q[0] * px + q[1] * py + q[2] * pz + q[3]) * ps;
          _out[v * 2 + 1] = chz + (q[4] * px + q[5] * py + q[6] * pz + q[7]) * ps;
          _dz[v] = cz;
        } else {
          if (!cam.project(wx, wy, wh)) return false;
          _out[v * 2] = cam.px;
          _out[v * 2 + 1] = cam.py;
          _dz[v] = cam.dz;
        }
        _wp[v * 3] = wx;
        _wp[v * 3 + 1] = wy;
        _wp[v * 3 + 2] = wh;

        final qx = _nrm[v * 3], qy = _nrm[v * 3 + 1], qz = _nrm[v * 3 + 2];
        var nx = m[0] * qx + m[3] * qy + m[6] * qz;
        var ny = m[1] * qx + m[4] * qy + m[7] * qz;
        var nh = m[2] * qx + m[5] * qy + m[8] * qz;
        final nl = math.sqrt(nx * nx + ny * ny + nh * nh);
        if (nl > 1e-9) {
          nx /= nl;
          ny /= nl;
          nh /= nl;
        }
        _wn[v * 3] = nx;
        _wn[v * 3 + 1] = ny;
        _wn[v * 3 + 2] = nh;

        // Baked hull paint (accent parts take the team colour as-is).
        var vbr = br, vbg = bg, vbb = bb;
        if (vcol != null && !(mat.accent && look.teamAccent)) {
          vbr *= vcol[v * 3];
          vbg *= vcol[v * 3 + 1];
          vbb *= vcol[v * 3 + 2];
        }

        double r, gg, b;
        if (glow) {
          // Unlit additive shell: emissive + a little baked texture
          // variation, premultiplied by the layer alpha and fogged out.
          // Fresnel: shells glow at their silhouette and stay see-through
          // face-on (stacked layers would otherwise blow out to white).
          var vx = cam.camX - wx, vy = cam.camY - wy, vh = cam.camH - wh;
          final vl = math.sqrt(vx * vx + vy * vy + vh * vh);
          final ndv = ((nx * vx + ny * vy + nh * vh) / vl).abs();
          final f = 1 - ndv;
          final k = alpha.clamp(0.0, 1.0) * (1 - fogT) * look.glowGain * (0.12 + 0.88 * f * f);
          final pr = (er + vbr * 0.35) * k;
          final pg = (eg + vbg * 0.35) * k;
          final pb = (eb + vbb * 0.35) * k;
          _col[v] = 0xFF000000 |
              ((pr.clamp(0.0, 1.0) * 255).round() << 16) |
              ((pg.clamp(0.0, 1.0) * 255).round() << 8) |
              (pb.clamp(0.0, 1.0) * 255).round();
          continue;
        } else if (look.silhouette) {
          r = 0.03;
          gg = 0.06;
          b = 0.09;
        } else {
          // View vector.
          var vx = cam.camX - wx, vy = cam.camY - wy, vh = cam.camH - wh;
          final vl = math.sqrt(vx * vx + vy * vy + vh * vh);
          vx /= vl;
          vy /= vl;
          vh /= vl;
          final ndv = nx * vx + ny * vy + nh * vh;
          final diff = math.max(0.0, nx * lx + ny * ly + nh * lh);
          final diff2 = math.max(0.0, nx * l2x + ny * l2y + nh * l2h);
          final amb = 0.44 + 0.18 * nh;
          // Blinn specular on the key light.
          var hx = lx + vx, hy = ly + vy, hh = lh + vh;
          final hl = math.sqrt(hx * hx + hy * hy + hh * hh);
          hx /= hl;
          hy /= hl;
          hh /= hl;
          final ndh = math.max(0.0, nx * hx + ny * hy + nh * hh);
          // Schlick's rational approximation of ndh^shin (no pow per vertex).
          final spec = ndh / (shin - shin * ndh + ndh) * specK;
          final rv = 1 - math.min(1.0, ndv.abs());
          final rim = rv * rv * rv * 0.75;
          // Environment reflection: metal picks up the bright water above
          // and the darker seabed below (reflection vector's height).
          final rh = 2 * ndv * nh - vh;
          final env = mat.metal * (0.16 + 0.30 * (0.5 + 0.5 * rh));
          // Metals reflect tinted by their own colour (F0 = albedo), so dark
          // carbon/obsidian stays dark and gold reads gold; dielectrics keep
          // white highlights. White-ish hulls (the legacy jet) are unchanged.
          final mt = mat.metal * 0.75;
          final tr = 1 - mt + mt * math.min(1.25, vbr * 1.35);
          final tg = 1 - mt + mt * math.min(1.25, vbg * 1.35);
          final tb = 1 - mt + mt * math.min(1.25, vbb * 1.35);
          r = vbr * (amb * 0.66 + diff * 1.15 + diff2 * 0.34) + (spec * 1.25 + env * 0.55) * tr + rim * ar;
          gg = vbg * (amb * 0.84 + diff * 1.12 + diff2 * 0.27) + (spec * 1.25 + env * 0.85) * tg + rim * ag;
          b = vbb * (amb * 0.96 + diff * 1.08 + diff2 * 0.14) + (spec * 1.25 + env * 1.0) * tb + rim * ab;
          if (mat.satin && !emissive) {
            // Compress bright surface reflections to retain panel separation.
            r=r/(.91+.40*r);
            gg=gg/(.91+.40*gg);
            b=b/(.91+.40*b);
          }
          if (emissive) {
            r = r * 0.3 + er;
            gg = gg * 0.3 + eg;
            b = b * 0.3 + eb;
          }
          r = r * (1 - fogT) + fr * fogT;
          gg = gg * (1 - fogT) + fgc * fogT;
          b = b * (1 - fogT) + fb * fogT;
          if (flash > 0) {
            r += (1 - r) * flash;
            gg += (1 - gg) * flash;
            b += (1 - b) * flash;
          }
        }
        final ri = ((r * inv).clamp(0.0, 1.0) * 255).round();
        final gi = ((gg * inv).clamp(0.0, 1.0) * 255).round();
        final bi = ((b * inv).clamp(0.0, 1.0) * 255).round();
        _col[v] = (a8 << 24) | (ri << 16) | (gi << 8) | bi;
      }

      // Triangles: cull back faces of closed opaque parts, then queue for sorting.
      final cull = !mat.blend && !mat.doubleSided;
      for (var t = inst.tStart, e = inst.tStart + inst.tCount; t < e; t++) {
        final i0 = _tri[t * 3], i1 = _tri[t * 3 + 1], i2 = _tri[t * 3 + 2];
        if (cull) {
          final fx = _wn[i0 * 3] + _wn[i1 * 3] + _wn[i2 * 3];
          final fy = _wn[i0 * 3 + 1] + _wn[i1 * 3 + 1] + _wn[i2 * 3 + 1];
          final fh = _wn[i0 * 3 + 2] + _wn[i1 * 3 + 2] + _wn[i2 * 3 + 2];
          final dx = _wp[i0 * 3] - cam.camX,
              dy = _wp[i0 * 3 + 1] - cam.camY,
              dh = _wp[i0 * 3 + 2] - cam.camH;
          if (fx * dx + fy * dy + fh * dh > 0) continue;
        }
        final d = _dz[i0] + _dz[i1] + _dz[i2] - 3*mat.relief*pose.scale;
        _triD[triCount] = d;
        _triList[triCount] = t;
        triCount++;
        if (d < dMin) dMin = d;
        if (d > dMax) dMax = d;
      }
    }
    if (triCount == 0) return true;

    // Bucket sort far → near.
    _bucket.fillRange(0, 257, 0);
    final range = math.max(1e-6, dMax - dMin);
    final keys = _triList; // second half holds bucket ids
    for (var i = 0; i < triCount; i++) {
      final bkt = ((dMax - _triD[i]) / range * 255).floor().clamp(0, 255);
      keys[triCount + i] = bkt;
      _bucket[bkt + 1]++;
    }
    for (var i = 1; i < 257; i++) {
      _bucket[i] += _bucket[i - 1];
    }
    for (var i = 0; i < triCount; i++) {
      final bkt = keys[triCount + i];
      final slot = _bucket[bkt]++;
      final t = keys[i];
      _idx[slot * 3] = _tri[t * 3];
      _idx[slot * 3 + 1] = _tri[t * 3 + 1];
      _idx[slot * 3 + 2] = _tri[t * 3 + 2];
    }

    final verts = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _out,
      textureCoordinates: _uv,
      colors: _col,
      indices: Uint16List.sublistView(_idx, 0, triCount * 3),
    );
    canvas.drawVertices(verts, ui.BlendMode.modulate, look.pass == 2 ? _glowPaint : _paint);
    verts.dispose();
    return true;
  }

  /// Projects a model-space point with the last drawn pose (for glows/tags).
  bool projectModel(
    TrackProjector cam,
    double mx,
    double my,
    double mz,
    List<double> out,
  ) {
    final m = _poseM;
    final wx = m[0] * mx + m[3] * my + m[6] * mz + m[9];
    final wy = m[1] * mx + m[4] * my + m[7] * mz + m[10];
    final wh = m[2] * mx + m[5] * my + m[8] * mz + m[11];
    if (!cam.project(wx, wy, wh)) return false;
    out[0] = cam.px;
    out[1] = cam.py;
    out[2] = cam.ps;
    return true;
  }
}
