part of 'descent_game.dart';

/// Centreline of the ocean course in world space (X, Z plane) plus floor
/// elevation and road bank. Track coordinates (x lateral, s along, h
/// altitude) map onto it.
///
/// Open water roads swing in gentle S-bends; road structures (helixes...)
/// contribute their own designer road, so the course corkscrews exactly
/// where the structure's road does. One lap is built; later laps continue
/// it seamlessly through the lap's rigid end transform (the world never
/// needs to close into a loop - only the camera's neighbourhood is drawn).
class CourseCurve {
  CourseCurve(this.course) {
    final len = course.length;
    n = (len / step).ceil() + 3;
    _x = Float64List(n);
    _z = Float64List(n);
    _th = Float64List(n);
    _e = Float64List(n);
    _b = Float64List(n);
    _tx = Float64List(n);
    _tz = Float64List(n);
    _cb = Float64List(n);
    _sb = Float64List(n);
    var x = 0.0, z = 0.0, th = 0.0;
    CoursePiece? inPiece;
    var ex = 0.0, ez = 0.0, eth = 0.0;
    for (var i = 0; i < n; i++) {
      final s = i * step;
      final w = course.wrap(s);
      final p = course.pieceAt(w);
      if (p != null && p.rigid) {
        final v = w - p.s0;
        if (!identical(p, inPiece)) {
          // Entering: the structure is anchored exactly at its entry s0 -
          // the road runs on from the previous sample to it (anchoring at
          // the sample itself put the structure up to a step back and
          // squashed the road there).
          inPiece = p;
          final run = i > 0 ? math.max(0.0, step - v) : 0.0;
          ex = x + math.sin(th) * run;
          ez = z + math.cos(th) * run;
          eth = th;
        }
        final px = p.pathX(v), pz = p.pathZ(v);
        final c = math.cos(eth), sn = math.sin(eth);
        x = ex + px * c + pz * sn;
        z = ez - px * sn + pz * c;
        th = eth + p.pathHeading(v);
        _b[i] = p.pathBank(v);
      } else {
        inPiece = null;
        if (i > 0) {
          th += _curvature(w) * _straight(w) * step;
          x += math.sin(th) * step;
          z += math.cos(th) * step;
        }
        _b[i] = _rampBank(w);
      }
      _x[i] = x;
      _z[i] = z;
      _th[i] = th;
      _tx[i] = math.sin(th);
      _tz[i] = math.cos(th);
      _cb[i] = math.cos(_b[i]);
      _sb[i] = math.sin(_b[i]);
      _e[i] = course.elevation(w);
    }
    // Lap end frame relative to the start (start frame is the origin).
    _lapX = _sample(_x, len);
    _lapZ = _sample(_z, len);
    _lapTh = _sample(_th, len);
  }

  final OceanCourse course;
  static const double step = 8;
  late final int n;
  late final Float64List _x, _z, _th, _e, _b, _tx, _tz, _cb, _sb;
  late final double _lapX, _lapZ, _lapTh;

  // Lap transforms: origin and heading offset of lap k's start.
  final Map<int, (double, double, double)> _laps = {};
  // ... and the heading offset's cosine / sine.
  final Map<int, (double, double)> _lapRot = {};

  // Last lookup.
  double wx = 0, wz = 0, tx = 0, tz = 0, e = 0;

  /// Road bank at the last lookup (radians, + = right side up) and its
  /// cosine / sine.
  double b = 0, cb = 1, sb = 0;

  /// Water roads: long, gentle S-bends.
  static double _curvature(double s) =>
      0.00021 * math.sin(s / 6100 * math.pi * 2 + 0.7) + 0.00011 * math.sin(s / 2300 * math.pi * 2 + 2.1);

  /// Roads run straight into and out of a road structure's mouth (the
  /// opening is cut along its entry / exit lines).
  double _straight(double s) {
    var k = 1.0;
    for (final p in course.pieces) {
      if (!p.rigid) continue;
      final d = math.min((p.s0 - s).abs(), (s - p.s1).abs());
      k = math.min(k, ((d - 1300) / 1200).clamp(0.0, 1.0));
    }
    return k;
  }

  /// Roads roll into a road structure's bank and back out of it.
  double _rampBank(double s) {
    const ramp = 700.0;
    for (final p in course.pieces) {
      if (!p.rigid) continue;
      final before = p.s0 - s;
      if (before > 0 && before < ramp) return p.pathBank(0) * _smooth(1 - before / ramp);
      final after = s - p.s1;
      if (after >= 0 && after < ramp) return p.pathBank(p.length) * _smooth(1 - after / ramp);
    }
    return 0;
  }

  static double _smooth(double t) => t * t * (3 - 2 * t);

  double _sample(Float64List a, double s) {
    final f = s / step;
    final i = math.min(f.floor(), n - 2);
    final t = f - i;
    return a[i] + (a[i + 1] - a[i]) * t;
  }

  (double, double, double) _lap(int k) => _laps[k] ??= () {
        if (k == 0) return (0.0, 0.0, 0.0);
        if (k > 0) {
          final (ox, oz, oth) = _lap(k - 1);
          final c = math.cos(oth), s = math.sin(oth);
          return (ox + _lapX * c + _lapZ * s, oz - _lapX * s + _lapZ * c, oth + _lapTh);
        }
        // k < 0: the inverse step.
        final (ox, oz, oth) = _lap(k + 1);
        final th = oth - _lapTh;
        final c = math.cos(th), s = math.sin(th);
        return (ox - (_lapX * c + _lapZ * s), oz - (-_lapX * s + _lapZ * c), th);
      }();

  void at(double s) {
    final len = course.length;
    final k = (s / len).floor();
    final ls = s - k * len;
    final f = ls / step;
    final i = math.min(f.floor(), n - 2);
    final t = f - i;
    var x = _x[i] + (_x[i + 1] - _x[i]) * t;
    var z = _z[i] + (_z[i + 1] - _z[i]) * t;
    var ttx = _tx[i] + (_tx[i + 1] - _tx[i]) * t;
    var ttz = _tz[i] + (_tz[i + 1] - _tz[i]) * t;
    e = _e[i] + (_e[i + 1] - _e[i]) * t;
    b = _b[i] + (_b[i + 1] - _b[i]) * t;
    cb = _cb[i] + (_cb[i + 1] - _cb[i]) * t;
    sb = _sb[i] + (_sb[i + 1] - _sb[i]) * t;
    if (k != 0) {
      final (ox, oz, _) = _lap(k);
      final (c, sn) = _lapRot[k] ??= (math.cos(_lap(k).$3), math.sin(_lap(k).$3));
      final nx = ox + x * c + z * sn;
      z = oz - x * sn + z * c;
      x = nx;
      final ntx = ttx * c + ttz * sn;
      ttz = -ttx * sn + ttz * c;
      ttx = ntx;
    }
    wx = x;
    wz = z;
    tx = ttx;
    tz = ttz;
  }

  /// World pose of a structure anchored at course distance [s0] (its road
  /// entry): origin (x, y, z) and heading.
  (double, double, double, double) anchor(double s0) {
    at(s0);
    return (wx, e, wz, math.atan2(tx, tz));
  }

  double heading(double s) {
    at(s);
    return math.atan2(tx, tz);
  }

  double elevation(double s) {
    at(s);
    return e;
  }
}

/// One renderable slice of a designer set piece (pre-baked colours).
class _MeshChunk {
  _MeshChunk(this.v0, this.v1, this.u, this.v, this.w, this.rgb, this.emissive, this.uv, this.tri);
  final double v0;
  final double v1;
  final Float32List u, v, w;
  final Int32List rgb; // 0xRRGGBB baked light
  final Uint8List emissive;
  final Float32List uv; // detail texture px
  final Uint16List tri; // local indices
}

/// Baked geometry of one structure (indexed like the course data; where it
/// sits depends on the ocean being raced - see OceanCourse.pieces).
class _MeshPiece {
  _MeshPiece(this.chunks);
  final List<_MeshChunk> chunks;
}

/// The baked ocean set pieces (assets/ocean/course.bin.gz).
class CourseMeshes {
  CourseMeshes._(this.pieces);
  // ignore: library_private_types_in_public_api
  final List<_MeshPiece> pieces;

  static Future<CourseMeshes> load(OceanCourse course) async {
    final data = await rootBundle.load('assets/ocean/course.bin.gz');
    final raw = GZipCodec().decode(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    final bytes = Uint8List.fromList(raw);
    final bd = ByteData.sublistView(bytes);
    var o = 4; // 'HOC1'
    final np = bd.getUint32(o, Endian.little);
    o += 4;
    final out = <_MeshPiece>[];
    for (var p = 0; p < np; p++) {
      o += 4; // length (course data is authoritative)
      final nv = bd.getUint32(o, Endian.little);
      final nt = bd.getUint32(o + 4, Endian.little);
      final nc = bd.getUint32(o + 8, Endian.little);
      o += 12;
      final pu = Float32List(nv), pv = Float32List(nv), pw = Float32List(nv);
      for (var i = 0; i < nv; i++) {
        pu[i] = bd.getInt16(o, Endian.little) / 4;
        pv[i] = bd.getInt16(o + 2, Endian.little) / 4;
        pw[i] = bd.getInt16(o + 4, Endian.little) / 4;
        o += 6;
      }
      final rgb = Int32List(nv);
      final flags = Uint8List(nv);
      for (var i = 0; i < nv; i++) {
        rgb[i] = (bytes[o] << 16) | (bytes[o + 1] << 8) | bytes[o + 2];
        flags[i] = bytes[o + 3];
        o += 4;
      }
      final tri = Uint16List(nt * 3);
      for (var i = 0; i < nt * 3; i++) {
        tri[i] = bd.getUint16(o, Endian.little);
        o += 2;
      }
      final chunks = <_MeshChunk>[];
      final remap = Int32List(nv)..fillRange(0, nv, -1);
      for (var c = 0; c < nc; c++) {
        final v0 = bd.getFloat32(o, Endian.little);
        final v1 = bd.getFloat32(o + 4, Endian.little);
        final ts = bd.getUint32(o + 8, Endian.little);
        final tc = bd.getUint32(o + 12, Endian.little);
        o += 16;
        final used = <int>[];
        final lt = Uint16List(tc * 3);
        for (var k = 0; k < tc * 3; k++) {
          final g = tri[ts * 3 + k];
          if (remap[g] < 0) {
            remap[g] = used.length;
            used.add(g);
          }
          lt[k] = remap[g];
        }
        final m = used.length;
        final cu = Float32List(m), cv = Float32List(m), cw = Float32List(m);
        final crgb = Int32List(m);
        final ce = Uint8List(m);
        final cuv = Float32List(m * 2);
        const k = 256 / 170; // detail texture px per world unit
        for (var i = 0; i < m; i++) {
          final g = used[i];
          cu[i] = pu[g];
          cv[i] = pv[g];
          cw[i] = pw[g];
          crgb[i] = rgb[g];
          ce[i] = (flags[g] >> 2) & 1;
          switch (flags[g] & 3) {
            case 0: // faces sideways
              cuv[i * 2] = pv[g] * k;
              cuv[i * 2 + 1] = pw[g] * k;
            case 1: // faces up
              cuv[i * 2] = pu[g] * k;
              cuv[i * 2 + 1] = pv[g] * k;
            default: // faces along the course
              cuv[i * 2] = pu[g] * k;
              cuv[i * 2 + 1] = pw[g] * k;
          }
        }
        for (final g in used) {
          remap[g] = -1;
        }
        chunks.add(_MeshChunk(v0, v1, cu, cv, cw, crgb, ce, cuv, lt));
      }
      out.add(_MeshPiece(chunks));
    }
    return CourseMeshes._(out);
  }
}

/// Per-frame scratch for drawing chunks (sized for the largest chunk).
class _ChunkScratch {
  Float32List pos = Float32List(0);
  Int32List col = Int32List(0);
  Float32List dz = Float32List(0);
  Uint8List ok = Uint8List(0);
  // Camera-space X / Y and UVs, for triangles clipped at the near plane.
  Float32List vx = Float32List(0);
  Float32List vy = Float32List(0);
  Float32List uv = Float32List(0);
  Float32List triD = Float32List(0);
  Int32List triI = Int32List(0);
  Int32List bkt = Int32List(0);
  Uint16List idx = Uint16List(0);
  final Int32List counts = Int32List(65);

  void ensure(int verts, int tris) {
    if (pos.length < verts * 2) {
      pos = Float32List(verts * 2);
      col = Int32List(verts);
      dz = Float32List(verts);
      ok = Uint8List(verts);
      vx = Float32List(verts);
      vy = Float32List(verts);
      uv = Float32List(verts * 2);
    }
    if (triD.length < tris) {
      triD = Float32List(tris);
      triI = Int32List(tris);
      bkt = Int32List(tris);
      idx = Uint16List(tris * 3);
    }
  }
}
